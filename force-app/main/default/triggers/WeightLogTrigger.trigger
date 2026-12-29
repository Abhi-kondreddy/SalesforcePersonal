trigger WeightLogTrigger on Weight_Log__c (before insert, after insert, after update, after delete, after undelete) {
    if (Trigger.isBefore) {
        FitnessLogRules.beforeInsertWeight(Trigger.new);
    } else if (Trigger.isInsert) {
        WeightLogTriggerHandler.handleAfterInsert(Trigger.new);
    } else if (Trigger.isUpdate) {
        WeightLogTriggerHandler.handleAfterUpdate(Trigger.new, Trigger.oldMap);
    } else if (Trigger.isDelete) {
        WeightLogTriggerHandler.handleAfterDelete(Trigger.old);
    } else if (Trigger.isUndelete) {
        WeightLogTriggerHandler.handleAfterUndelete(Trigger.new);
    }
}