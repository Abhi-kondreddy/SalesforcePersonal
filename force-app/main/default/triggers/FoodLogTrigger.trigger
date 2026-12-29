trigger FoodLogTrigger on Food_Log__c (before insert, before update, after insert, after update, after delete, after undelete) {
    if (Trigger.isBefore) {
        FitnessLogRules.beforeSaveFood(Trigger.new, Trigger.oldMap);
        return;
    }
    FitnessDailyToDoService.syncFoodLogs(
        Trigger.isDelete ? null : Trigger.new,
        (Trigger.isUpdate || Trigger.isDelete) ? Trigger.old : null
    );
}