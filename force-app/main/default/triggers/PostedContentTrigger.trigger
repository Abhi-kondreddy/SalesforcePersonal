trigger PostedContentTrigger on Posted_Content__c(after insert, after update, after delete, after undelete) {
    PostedContentTriggerHandler.recountIdeas(Trigger.new, Trigger.oldMap);
}