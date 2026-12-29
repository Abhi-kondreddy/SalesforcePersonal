/**
 * Keeps a to-do in step with its progress entries.
 * A user update moves the item to In Progress, or to Completed at 100 percent or when Mark Complete is checked.
 * An auto-abandoned entry only refreshes the last progress date. The nightly batch sets the Abandoned status.
 */
public with sharing class ToDoProgressTriggerHandler {
    /**
     * @param entries Progress rows inserted or updated in this transaction.
     */
    public static void handleAfterUpsert(List<To_Do_Progress__c> entries) {
        Map<Id, List<To_Do_Progress__c>> entriesByTodo = new Map<Id, List<To_Do_Progress__c>>();
        for (To_Do_Progress__c entry : entries) {
            if (entry.To_Do__c == null) {
                continue;
            }
            if (!entriesByTodo.containsKey(entry.To_Do__c)) {
                entriesByTodo.put(entry.To_Do__c, new List<To_Do_Progress__c>());
            }
            entriesByTodo.get(entry.To_Do__c).add(entry);
        }
        if (entriesByTodo.isEmpty()) {
            return;
        }

        List<To_Do__c> updates = new List<To_Do__c>();
        for (To_Do__c parent : [
            SELECT Id, Status__c, Last_Progress_Date__c
            FROM To_Do__c
            WHERE Id IN :entriesByTodo.keySet()
            WITH SYSTEM_MODE
        ]) {
            if (parent.Status__c == ToDoConstants.STATUS_CANCELLED) {
                continue;
            }
            Boolean userUpdate = false;
            Boolean markComplete = false;
            String latestStatus;
            Date latestDate = parent.Last_Progress_Date__c;
            for (To_Do_Progress__c entry : entriesByTodo.get(parent.Id)) {
                if (entry.Progress_Date__c != null && (latestDate == null || entry.Progress_Date__c > latestDate)) {
                    latestDate = entry.Progress_Date__c;
                }
                if (entry.Entry_Type__c != ToDoConstants.ENTRY_USER) {
                    continue;
                }
                userUpdate = true;
                if (String.isNotBlank(entry.Status__c)) {
                    latestStatus = entry.Status__c;
                }
                if (
                    entry.Mark_Complete__c == true ||
                    entry.Status__c == ToDoConstants.STATUS_COMPLETED ||
                    (entry.Progress_Percent__c != null && entry.Progress_Percent__c >= 100)
                ) {
                    markComplete = true;
                }
            }

            To_Do__c updateRow = new To_Do__c(Id = parent.Id, Last_Progress_Date__c = latestDate);
            if (parent.Status__c == ToDoConstants.STATUS_COMPLETED) {
                if (latestDate != parent.Last_Progress_Date__c) {
                    updates.add(updateRow);
                }
                continue;
            }
            if (markComplete) {
                updateRow.Status__c = ToDoConstants.STATUS_COMPLETED;
                updateRow.Completed_Date__c = latestDate == null ? Date.today() : latestDate;
            } else if (userUpdate) {
                if (latestStatus == ToDoConstants.STATUS_ON_HOLD || latestStatus == ToDoConstants.STATUS_MISSED) {
                    updateRow.Status__c = latestStatus;
                } else {
                    updateRow.Status__c = ToDoConstants.STATUS_IN_PROGRESS;
                }
            }
            updates.add(updateRow);
        }
        if (!updates.isEmpty()) {
            Database.update(updates, AccessLevel.SYSTEM_MODE);
        }
        ContentIdeaRollupService.recalculateForToDos(entriesByTodo.keySet());
    }
}