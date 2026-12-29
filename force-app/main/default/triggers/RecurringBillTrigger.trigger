trigger RecurringBillTrigger on Recurring_Bill__c (before insert, before update, after update) {
    if (Trigger.isBefore) {
        RecurringBillService.beforeSave(Trigger.new, Trigger.oldMap, Date.today());
    } else {
        RecurringBillService.afterUpdate(Trigger.new, Trigger.oldMap);
    }
}