trigger ToDoTrigger on To_Do__c(before insert, before update, after insert, after update, after delete, after undelete) {
    if (Trigger.isBefore) {
        ToDoTriggerHandler.handleBefore(Trigger.new, Trigger.oldMap);
    } else {
        ToDoTriggerHandler.handleAfter(Trigger.new, Trigger.oldMap);
    }
}