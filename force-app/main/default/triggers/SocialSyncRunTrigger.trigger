trigger SocialSyncRunTrigger on Social_Sync_Run__c (after update) {
    SocialSyncRunTriggerHandler.handleAfterUpdate(Trigger.new, Trigger.oldMap);
}