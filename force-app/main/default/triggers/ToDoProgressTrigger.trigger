trigger ToDoProgressTrigger on To_Do_Progress__c (after insert, after update) {
    ToDoProgressTriggerHandler.handleAfterUpsert(Trigger.new);
}