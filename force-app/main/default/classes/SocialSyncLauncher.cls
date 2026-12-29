/**
 * Starts the sync chain: channel scan, then the metrics batch, then the comments batch.
 */
public without sharing class SocialSyncLauncher {
    public static final String TRIGGER_NIGHTLY = 'Nightly';
    public static final String TRIGGER_MANUAL = 'Manual';

    /**
     * Nightly entry point. Creates missing accounts from metadata and skips accounts that already have a run going.
     *
     * @return Runs that were started.
     */
    public static List<Social_Sync_Run__c> startNightly() {
        SocialAccountService.ensureAccounts();
        Set<Id> accountIds = new Set<Id>();
        for (Social_Account__c account : SocialAccountService.syncableAccounts()) {
            accountIds.add(account.Id);
        }
        accountIds.removeAll(SocialSyncRunService.accountsWithActiveRuns(accountIds));
        return start(new List<Id>(accountIds), TRIGGER_NIGHTLY);
    }

    /**
     * @param accountIds Accounts to sync. The caller has already checked for active runs.
     * @param triggerName Nightly or Manual.
     * @return Runs that were started.
     */
    public static List<Social_Sync_Run__c> start(List<Id> accountIds, String triggerName) {
        if (accountIds == null || accountIds.isEmpty()) {
            return new List<Social_Sync_Run__c>();
        }
        List<Social_Sync_Run__c> runs = SocialSyncRunService.createRuns(accountIds, triggerName);
        List<Id> runIds = new List<Id>();
        for (Social_Sync_Run__c run : runs) {
            runIds.add(run.Id);
        }
        SocialSyncChain.enqueue(new SocialChannelScanQueueable(runIds));
        return runs;
    }
}