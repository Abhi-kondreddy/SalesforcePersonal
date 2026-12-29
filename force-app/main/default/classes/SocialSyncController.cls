/**
 * Backs the Sync Now panel on the Social Account record page.
 */
public with sharing class SocialSyncController {
    private static final Integer RECENT_RUNS = 10;
    private static final Map<String, Integer> STEP_INDEX = new Map<String, Integer>{
        'Queued' => 0,
        'Scanning' => 1,
        'Metrics' => 2,
        'Comments' => 3,
        'Completed' => 4,
        'Failed' => 4
    };

    /**
     * @param accountId Social account to sync.
     * @return Id of the new run.
     */
    @AuraEnabled
    public static Id startSync(Id accountId) {
        try {
            Social_Account__c account = requireAccount(accountId);
            String reason = blockedReason(account);
            if (reason != null) {
                throw handled(reason);
            }
            if (!SocialSyncRunService.accountsWithActiveRuns(new Set<Id>{ account.Id }).isEmpty()) {
                throw handled('A sync is already running for this account.');
            }
            return SocialSyncLauncher.start(new List<Id>{ account.Id }, SocialSyncLauncher.TRIGGER_MANUAL)[0].Id;
        } catch (AuraHandledException ex) {
            throw ex;
        } catch (Exception ex) {
            throw handled('Unable to start the sync: ' + messageFor(ex));
        }
    }

    /**
     * @param accountId Social account on the page.
     * @return Whether a sync can start, the latest run with progress, and recent history.
     */
    @AuraEnabled
    public static SyncStatus getSyncStatus(Id accountId) {
        try {
            Social_Account__c account = requireAccount(accountId);
            SocialSyncRunService.accountsWithActiveRuns(new Set<Id>{ account.Id });
            SyncStatus status = new SyncStatus();
            status.blockedReason = blockedReason(account);
            status.canSync = status.blockedReason == null;
            status.lastSynced = account.Last_Synced__c;
            status.lastSyncStatus = account.Last_Sync_Status__c;
            status.lastSyncError = account.Last_Sync_Error__c;
            status.lastFullScan = account.Last_Full_Scan__c;
            status.recentRuns = recentRuns(account.Id);
            if (!status.recentRuns.isEmpty()) {
                status.latestRun = status.recentRuns[0];
                status.isRunning = status.latestRun.isActive;
                if (status.isRunning) {
                    status.canSync = false;
                }
            }
            return status;
        } catch (AuraHandledException ex) {
            throw ex;
        } catch (Exception ex) {
            throw handled('Unable to load the sync status: ' + messageFor(ex));
        }
    }

    private static List<RunRow> recentRuns(Id accountId) {
        List<Social_Sync_Run__c> runs = [
            SELECT
                Id, Name, Status__c, Trigger__c, Started_At__c, Finished_At__c, Current_Step__c, Error_Message__c, Batch_Job_Id__c,
                Pages_Scanned__c, Videos_Found__c, Videos_Created__c, Videos_Updated__c, Videos_Marked_Absent__c,
                Videos_Restored__c, Snapshots_Written__c, Comments_Synced__c, New_Unread_Comments__c
            FROM Social_Sync_Run__c
            WHERE Social_Account__c = :accountId
            WITH SYSTEM_MODE
            ORDER BY Started_At__c DESC NULLS LAST, CreatedDate DESC
            LIMIT :RECENT_RUNS
        ];
        Set<Id> jobIds = new Set<Id>();
        for (Social_Sync_Run__c run : runs) {
            if (SocialSyncRunService.ACTIVE_STATUSES.contains(run.Status__c) && String.isNotBlank(run.Batch_Job_Id__c)) {
                jobIds.add(Id.valueOf(run.Batch_Job_Id__c));
            }
        }
        Map<Id, AsyncApexJob> jobs = jobIds.isEmpty()
            ? new Map<Id, AsyncApexJob>()
            : new Map<Id, AsyncApexJob>([
                SELECT Id, Status, JobItemsProcessed, TotalJobItems FROM AsyncApexJob WHERE Id IN :jobIds WITH SYSTEM_MODE
            ]);
        List<RunRow> rows = new List<RunRow>();
        for (Social_Sync_Run__c run : runs) {
            AsyncApexJob job = String.isBlank(run.Batch_Job_Id__c) ? null : jobs.get(Id.valueOf(run.Batch_Job_Id__c));
            rows.add(toRow(run, job));
        }
        return rows;
    }

    @TestVisible
    private static RunRow toRow(Social_Sync_Run__c run, AsyncApexJob job) {
        RunRow row = new RunRow();
        row.recordId = run.Id;
        row.name = run.Name;
        row.status = run.Status__c;
        row.triggerName = run.Trigger__c;
        row.startedAt = run.Started_At__c;
        row.finishedAt = run.Finished_At__c;
        row.currentStep = run.Current_Step__c;
        row.errorMessage = run.Error_Message__c;
        row.isActive = SocialSyncRunService.ACTIVE_STATUSES.contains(run.Status__c);
        row.isFailed = run.Status__c == SocialSyncRunService.STATUS_FAILED;
        row.hasWarnings = !row.isFailed && String.isNotBlank(run.Error_Message__c);
        row.stepIndex = STEP_INDEX.containsKey(run.Status__c) ? STEP_INDEX.get(run.Status__c) : 0;
        row.pagesScanned = toInt(run.Pages_Scanned__c);
        row.videosFound = toInt(run.Videos_Found__c);
        row.videosCreated = toInt(run.Videos_Created__c);
        row.videosUpdated = toInt(run.Videos_Updated__c);
        row.videosMarkedAbsent = toInt(run.Videos_Marked_Absent__c);
        row.videosRestored = toInt(run.Videos_Restored__c);
        row.snapshotsWritten = toInt(run.Snapshots_Written__c);
        row.commentsSynced = toInt(run.Comments_Synced__c);
        row.newUnreadComments = toInt(run.New_Unread_Comments__c);
        if (job != null && job.TotalJobItems != null && job.TotalJobItems > 0) {
            row.batchItemsProcessed = job.JobItemsProcessed;
            row.batchItemsTotal = job.TotalJobItems;
        }
        row.percent = percentFor(row);
        if (run.Started_At__c != null) {
            Datetime endTime = run.Finished_At__c == null ? System.now() : run.Finished_At__c;
            row.durationSeconds = Integer.valueOf((endTime.getTime() - run.Started_At__c.getTime()) / 1000);
        }
        return row;
    }

    private static Integer percentFor(RunRow row) {
        if (!row.isActive) {
            return 100;
        }
        Decimal batchShare = row.batchItemsTotal == null || row.batchItemsTotal == 0
            ? 0
            : Decimal.valueOf(row.batchItemsProcessed) / row.batchItemsTotal;
        switch on row.status {
            when 'Queued' {
                return 2;
            }
            when 'Scanning' {
                return 10 + Math.min(row.pagesScanned * 2, 25);
            }
            when 'Metrics' {
                return 35 + (batchShare * 35).intValue();
            }
            when 'Comments' {
                return 70 + (batchShare * 28).intValue();
            }
            when else {
                return 0;
            }
        }
    }

    private static String blockedReason(Social_Account__c account) {
        if (!account.Is_Active__c) {
            return 'This account is inactive.';
        }
        if (account.Sync_Mode__c != 'API') {
            return 'This account is logged by hand. Set Sync Mode to API to sync it.';
        }
        Social_Platform__mdt config = SocialPlatformConfig.get(account.Platform_Config__c);
        if (!SocialPlatformConfig.canSync(config)) {
            return 'The platform metadata for this account is missing or inactive.';
        }
        return null;
    }

    private static Social_Account__c requireAccount(Id accountId) {
        if (accountId == null) {
            throw handled('Choose a social account.');
        }
        List<Social_Account__c> rows = [
            SELECT Id, Is_Active__c, Sync_Mode__c, Platform_Config__c, Last_Synced__c, Last_Sync_Status__c, Last_Sync_Error__c, Last_Full_Scan__c
            FROM Social_Account__c
            WHERE Id = :accountId
            WITH SYSTEM_MODE
            LIMIT 1
        ];
        if (rows.isEmpty()) {
            throw handled('That social account could not be found.');
        }
        return rows[0];
    }

    private static Integer toInt(Decimal value) {
        return value == null ? 0 : value.intValue();
    }

    private static String messageFor(Exception ex) {
        if (ex instanceof DmlException && ((DmlException) ex).getNumDml() > 0) {
            return ((DmlException) ex).getDmlMessage(0);
        }
        return ex.getMessage();
    }

    private static AuraHandledException handled(String message) {
        AuraHandledException error = new AuraHandledException(message);
        error.setMessage(message);
        return error;
    }

    public class SyncStatus {
        @AuraEnabled public Boolean canSync = false;
        @AuraEnabled public Boolean isRunning = false;
        @AuraEnabled public String blockedReason;
        @AuraEnabled public Datetime lastSynced;
        @AuraEnabled public String lastSyncStatus;
        @AuraEnabled public String lastSyncError;
        @AuraEnabled public Datetime lastFullScan;
        @AuraEnabled public RunRow latestRun;
        @AuraEnabled public List<RunRow> recentRuns = new List<RunRow>();
    }

    public class RunRow {
        @AuraEnabled public Id recordId;
        @AuraEnabled public String name;
        @AuraEnabled public String status;
        @AuraEnabled public String triggerName;
        @AuraEnabled public Datetime startedAt;
        @AuraEnabled public Datetime finishedAt;
        @AuraEnabled public Integer durationSeconds;
        @AuraEnabled public String currentStep;
        @AuraEnabled public String errorMessage;
        @AuraEnabled public Boolean isActive;
        @AuraEnabled public Boolean isFailed;
        @AuraEnabled public Boolean hasWarnings;
        @AuraEnabled public Integer stepIndex;
        @AuraEnabled public Integer percent;
        @AuraEnabled public Integer batchItemsProcessed;
        @AuraEnabled public Integer batchItemsTotal;
        @AuraEnabled public Integer pagesScanned;
        @AuraEnabled public Integer videosFound;
        @AuraEnabled public Integer videosCreated;
        @AuraEnabled public Integer videosUpdated;
        @AuraEnabled public Integer videosMarkedAbsent;
        @AuraEnabled public Integer videosRestored;
        @AuraEnabled public Integer snapshotsWritten;
        @AuraEnabled public Integer commentsSynced;
        @AuraEnabled public Integer newUnreadComments;
    }
}