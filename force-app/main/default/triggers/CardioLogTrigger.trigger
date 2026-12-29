trigger CardioLogTrigger on Cardio_Log__c (after insert, after update, after delete, after undelete) {
    FitnessDailyToDoService.syncCardioLogs(
        Trigger.isDelete ? null : Trigger.new,
        (Trigger.isUpdate || Trigger.isDelete) ? Trigger.old : null
    );
}