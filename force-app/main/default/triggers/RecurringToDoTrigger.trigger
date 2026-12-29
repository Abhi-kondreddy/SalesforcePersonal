trigger RecurringToDoTrigger on Recurring_To_Do__c(before insert, before update, after insert, after update) {
    if (Trigger.isBefore) {
        RecurringToDoService.prepare(Trigger.new, Date.today());
    } else {
        RecurringToDoService.generateForRules(Trigger.newMap.keySet(), Date.today());
    }
}