trigger ContentShotTrigger on Content_Shot__c(before insert, before update) {
    ContentShotTriggerHandler.applyCompletion(Trigger.new);
}