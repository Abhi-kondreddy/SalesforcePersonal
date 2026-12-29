trigger TripExpenseTrigger on Trip_Expense__c(
    before insert,
    before update,
    after insert,
    after update,
    after delete,
    after undelete
) {
    if (Trigger.isBefore && (Trigger.isInsert || Trigger.isUpdate)) {
        TripExpenseTriggerHandler.handleBeforeSave(Trigger.new);
    } else if (Trigger.isAfter && Trigger.isInsert) {
        TripExpenseTriggerHandler.handleAfterInsert(Trigger.new);
    } else if (Trigger.isAfter && Trigger.isUpdate) {
        TripExpenseTriggerHandler.handleAfterUpdate(Trigger.new, Trigger.oldMap);
    } else if (Trigger.isAfter && Trigger.isDelete) {
        TripExpenseTriggerHandler.handleAfterDelete(Trigger.old);
    } else if (Trigger.isAfter && Trigger.isUndelete) {
        TripExpenseTriggerHandler.handleAfterUndelete(Trigger.new);
    }
}