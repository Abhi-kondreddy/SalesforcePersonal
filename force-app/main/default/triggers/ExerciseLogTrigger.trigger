trigger ExerciseLogTrigger on Exercise_Log__c (after insert, after update, after delete, after undelete) {
    FitnessDailyToDoService.syncExerciseLogs(
        Trigger.isDelete ? null : Trigger.new,
        (Trigger.isUpdate || Trigger.isDelete) ? Trigger.old : null
    );
}