trigger TripTrigger on Trip__c(before delete, after insert, after update, after undelete) {
    if (Trigger.isBefore && Trigger.isDelete) {
        TripTriggerHandler.handleBeforeDelete(Trigger.oldMap.keySet());
    } else if (Trigger.isAfter && Trigger.isInsert) {
        TripTriggerHandler.handleAfterInsert(Trigger.new);
    } else if (Trigger.isAfter && Trigger.isUpdate) {
        TripTriggerHandler.handleAfterUpdate(Trigger.new, Trigger.oldMap);
    } else if (Trigger.isAfter && Trigger.isUndelete) {
        TripTriggerHandler.handleAfterUndelete(Trigger.newMap.keySet());
    }
}