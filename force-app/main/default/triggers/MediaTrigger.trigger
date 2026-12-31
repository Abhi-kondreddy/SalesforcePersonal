trigger MediaTrigger on Media__c(before insert, before update) {
    MediaTriggerHandler.applyCompletion(Trigger.new);
}