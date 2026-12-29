/**
 * Alerts the owner when a Content Studio sync run fails.
 */
public with sharing class SocialSyncRunTriggerHandler {
    /**
     * @param runs Updated runs.
     * @param oldById Prior state keyed by Id.
     */
    public static void handleAfterUpdate(List<Social_Sync_Run__c> runs, Map<Id, Social_Sync_Run__c> oldById) {
        List<Social_Sync_Run__c> failed = new List<Social_Sync_Run__c>();
        for (Social_Sync_Run__c run : runs) {
            Social_Sync_Run__c old = oldById.get(run.Id);
            if (run.Status__c == SocialSyncRunService.STATUS_FAILED && old != null && old.Status__c != run.Status__c) {
                failed.add(run);
            }
        }
        if (failed.isEmpty()) {
            return;
        }
        Map<Id, Social_Sync_Run__c> loaded = SocialSyncRunService.load(new Map<Id, Social_Sync_Run__c>(failed).keySet());
        for (Social_Sync_Run__c run : failed) {
            Social_Sync_Run__c full = loaded.get(run.Id);
            String account = full != null && full.Social_Account__r != null ? full.Social_Account__r.Name : 'Content Studio';
            String reason = String.isBlank(run.Error_Message__c) ? 'No error details were recorded.' : run.Error_Message__c;
            SocialNotificationService.notifyOwner('Sync failed for ' + account, reason, run.Id);
        }
    }
}