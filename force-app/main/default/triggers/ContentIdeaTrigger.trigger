trigger ContentIdeaTrigger on Content_Idea__c(before insert, before update, after insert, after update) {
    if (Trigger.isBefore && Trigger.isInsert) {
        ContentIdeaTriggerHandler.beforeInsert(Trigger.new);
    } else if (Trigger.isBefore && Trigger.isUpdate) {
        ContentIdeaTriggerHandler.beforeUpdate(Trigger.new, Trigger.oldMap);
    } else if (Trigger.isAfter && Trigger.isInsert) {
        ContentIdeaTriggerHandler.afterInsert(Trigger.new);
    } else if (Trigger.isAfter && Trigger.isUpdate) {
        ContentIdeaTriggerHandler.afterUpdate(Trigger.new, Trigger.oldMap);
    }
}