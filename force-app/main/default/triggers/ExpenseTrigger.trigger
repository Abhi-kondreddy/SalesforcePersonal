trigger ExpenseTrigger on Expense__c (before insert, before delete, after insert, after update, after delete, after undelete) {
    if (Trigger.isBefore && Trigger.isInsert) {
        ExpenseTriggerHandler.handleBeforeInsert(Trigger.new);
    } else if (Trigger.isBefore && Trigger.isDelete) {
        ExpenseTriggerHandler.handleBeforeDelete(Trigger.old);
    } else if (Trigger.isAfter && Trigger.isInsert) {
        ExpenseTriggerHandler.handleAfterInsert(Trigger.new);
    } else if (Trigger.isAfter && Trigger.isUpdate) {
        ExpenseTriggerHandler.handleAfterUpdate(Trigger.new, Trigger.oldMap);
    } else if (Trigger.isAfter && Trigger.isDelete) {
        ExpenseTriggerHandler.handleAfterDelete(Trigger.old);
    } else if (Trigger.isAfter && Trigger.isUndelete) {
        ExpenseTriggerHandler.handleAfterUndelete(Trigger.new);
    }
}