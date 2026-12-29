trigger AccountSnapshotTrigger on Account_Snapshot__c(before insert, before update, after insert, after update, after delete) {
    if (Trigger.isBefore) {
        AccountSnapshotTriggerHandler.handleBefore(Trigger.new);
    } else if (Trigger.isDelete) {
        AccountSnapshotTriggerHandler.refreshNextDeltas(Trigger.old);
    } else {
        AccountSnapshotTriggerHandler.handleAfter(Trigger.new);
    }
}