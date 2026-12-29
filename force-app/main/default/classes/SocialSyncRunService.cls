/**
 * Creates and updates Social_Sync_Run__c rows so nightly and manual runs report progress the same way.
 */
public without sharing class SocialSyncRunService {
    public static final String STATUS_QUEUED = 'Queued';
    public static final String STATUS_SCANNING = 'Scanning';
    public static final String STATUS_METRICS = 'Metrics';
    public static final String STATUS_COMMENTS = 'Comments';
    public static final String STATUS_COMPLETED = 'Completed';
    public static final String STATUS_FAILED = 'Failed';
    public static final Set<String> ACTIVE_STATUSES = new Set<String>{ STATUS_QUEUED, STATUS_SCANNING, STATUS_METRICS, STATUS_COMMENTS };
    public static final Integer STALE_HOURS = 3;

    private static final List<String> COUNTERS = new List<String>{
        'Pages_Scanned__c', 'Videos_Found__c', 'Videos_Created__c', 'Videos_Updated__c', 'Videos_Marked_Absent__c',
        'Videos_Restored__c', 'Snapshots_Written__c', 'Comments_Synced__c', 'New_Unread_Comments__c'
    };

    /**
     * @param accountIds Accounts to sync.
     * @param triggerName Nightly or Manual.
     * @return New queued runs, in the same order as the account ids.
     */
    public static List<Social_Sync_Run__c> createRuns(List<Id> accountIds, String triggerName) {
        List<Social_Sync_Run__c> runs = new List<Social_Sync_Run__c>();
        for (Id accountId : accountIds) {
            Social_Sync_Run__c run = new Social_Sync_Run__c(
                Social_Account__c = accountId,
                Trigger__c = triggerName,
                Status__c = STATUS_QUEUED,
                Started_At__c = System.now(),
                Current_Step__c = 'Waiting to start'
            );
            for (String counter : COUNTERS) {
                run.put(counter, 0);
            }
            runs.add(run);
        }
        Database.insert(runs, AccessLevel.SYSTEM_MODE);
        return runs;
    }

    /**
     * Marks runs that have been in progress for too long as failed, so a crashed job cannot block new runs.
     *
     * @param accountIds Accounts to check.
     * @return Accounts that still have a run in progress.
     */
    public static Set<Id> accountsWithActiveRuns(Set<Id> accountIds) {
        Set<Id> busy = new Set<Id>();
        List<Social_Sync_Run__c> stale = new List<Social_Sync_Run__c>();
        Datetime cutoff = System.now().addHours(-STALE_HOURS);
        for (Social_Sync_Run__c run : [
            SELECT Id, Social_Account__c, Social_Account__r.Name, Started_At__c
            FROM Social_Sync_Run__c
            WHERE Social_Account__c IN :accountIds AND Status__c IN :ACTIVE_STATUSES
            WITH SYSTEM_MODE
        ]) {
            if (run.Started_At__c != null && run.Started_At__c < cutoff) {
                stale.add(new Social_Sync_Run__c(
                    Id = run.Id,
                    Social_Account__c = run.Social_Account__c,
                    Status__c = STATUS_FAILED,
                    Finished_At__c = System.now(),
                    Error_Message__c = 'The run did not finish within ' + STALE_HOURS + ' hours.'
                ));
            } else {
                busy.add(run.Social_Account__c);
            }
        }
        if (!stale.isEmpty()) {
            Database.update(stale, AccessLevel.SYSTEM_MODE);
            failAccounts(stale);
        }
        return busy;
    }

    /**
     * Marks the accounts of failed runs as Failed and tells the owner.
     *
     * @param failed Runs that failed, with Social_Account__c and Error_Message__c set.
     */
    public static void failAccounts(List<Social_Sync_Run__c> failed) {
        Map<Id, Social_Account__c> updates = new Map<Id, Social_Account__c>();
        for (Social_Sync_Run__c run : failed) {
            updates.put(run.Social_Account__c, new Social_Account__c(
                Id = run.Social_Account__c,
                Last_Sync_Status__c = 'Failed',
                Last_Sync_Error__c = run.Error_Message__c == null ? null : run.Error_Message__c.left(32000),
                Last_Synced__c = System.now()
            ));
        }
        Database.update(updates.values(), AccessLevel.SYSTEM_MODE);
        for (Social_Account__c account : [SELECT Id, Name FROM Social_Account__c WHERE Id IN :updates.keySet() WITH SYSTEM_MODE]) {
            SocialNotificationService.notifyOwner(
                account.Name + ' sync failed',
                updates.get(account.Id).Last_Sync_Error__c,
                account.Id
            );
        }
    }

    /**
     * @param jobId Batch job to check. Null is treated as no errors.
     * @return A description of the failed chunks, or null when every chunk succeeded.
     */
    public static String jobErrors(Id jobId) {
        if (jobId == null) {
            return null;
        }
        List<AsyncApexJob> jobs = [
            SELECT NumberOfErrors, TotalJobItems, ExtendedStatus FROM AsyncApexJob WHERE Id = :jobId WITH SYSTEM_MODE
        ];
        if (jobs.isEmpty() || jobs[0].NumberOfErrors == null || jobs[0].NumberOfErrors == 0) {
            return null;
        }
        return jobs[0].NumberOfErrors + ' of ' + jobs[0].TotalJobItems + ' chunks failed'
            + (String.isBlank(jobs[0].ExtendedStatus) ? '.' : ': ' + jobs[0].ExtendedStatus);
    }

    /**
     * Adds a warning to every run that is still going, so it finishes as Partial.
     *
     * @param runIds Runs to warn.
     * @param message Warning text.
     */
    public static void warnAll(List<Id> runIds, String message) {
        List<Social_Sync_Run__c> runs = new List<Social_Sync_Run__c>();
        for (Social_Sync_Run__c run : load(runIds).values()) {
            if (run.Status__c != STATUS_FAILED) {
                warn(run, message);
                runs.add(run);
            }
        }
        save(runs);
    }

    /**
     * @param runIds Runs to read.
     * @return Runs with their account fields, keyed by run Id.
     */
    public static Map<Id, Social_Sync_Run__c> load(List<Id> runIds) {
        return load(runIds == null ? new Set<Id>() : new Set<Id>(runIds));
    }

    public static Map<Id, Social_Sync_Run__c> load(Set<Id> ids) {
        return new Map<Id, Social_Sync_Run__c>([
            SELECT
                Id, Status__c, Trigger__c, Started_At__c, Finished_At__c, Current_Step__c, Error_Message__c, Batch_Job_Id__c,
                Pages_Scanned__c, Videos_Found__c, Videos_Created__c, Videos_Updated__c, Videos_Marked_Absent__c,
                Videos_Restored__c, Snapshots_Written__c, Comments_Synced__c, New_Unread_Comments__c,
                Social_Account__c, Social_Account__r.Name, Social_Account__r.Platform_Config__c,
                Social_Account__r.External_Id__c, Social_Account__r.Uploads_Playlist_Id__c, Social_Account__r.Handle__c,
                Social_Account__r.Profile_Url__c
            FROM Social_Sync_Run__c
            WHERE Id IN :ids
            WITH SYSTEM_MODE
        ]);
    }

    /**
     * @param run Run to change in memory.
     * @param counter Counter field API name.
     * @param amount Amount to add.
     */
    public static void add(Social_Sync_Run__c run, String counter, Decimal amount) {
        Decimal current = (Decimal) run.get(counter);
        run.put(counter, (current == null ? 0 : current) + (amount == null ? 0 : amount));
    }

    /**
     * @param run Run to fail.
     * @param message Error text.
     */
    public static void fail(Social_Sync_Run__c run, String message) {
        run.Status__c = STATUS_FAILED;
        run.Finished_At__c = System.now();
        run.Error_Message__c = message == null ? null : message.left(32000);
        run.Current_Step__c = 'Failed';
    }

    /**
     * @param run Run with a non-fatal problem. The run keeps going and finishes as Partial on the account.
     * @param message Error text to append.
     */
    public static void warn(Social_Sync_Run__c run, String message) {
        String existing = run.Error_Message__c == null ? '' : run.Error_Message__c + '\n';
        run.Error_Message__c = (existing + message).left(32000);
    }

    /**
     * @param runs Runs to save. Only status, step, error, and counter fields are written.
     */
    public static void save(List<Social_Sync_Run__c> runs) {
        if (runs == null || runs.isEmpty()) {
            return;
        }
        List<Social_Sync_Run__c> updates = new List<Social_Sync_Run__c>();
        for (Social_Sync_Run__c run : runs) {
            Social_Sync_Run__c row = new Social_Sync_Run__c(
                Id = run.Id,
                Status__c = run.Status__c,
                Current_Step__c = run.Current_Step__c == null ? null : run.Current_Step__c.left(255),
                Error_Message__c = run.Error_Message__c,
                Finished_At__c = run.Finished_At__c,
                Batch_Job_Id__c = run.Batch_Job_Id__c
            );
            for (String counter : COUNTERS) {
                row.put(counter, run.get(counter));
            }
            updates.add(row);
        }
        Database.update(updates, AccessLevel.SYSTEM_MODE);
    }
}