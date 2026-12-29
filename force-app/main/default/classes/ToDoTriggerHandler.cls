/**
 * Recalculates content idea task counts when a linked to-do is added, changed, or removed, and marks a
 * recurring bill paid when its "Pay" to-do is completed.
 */
public with sharing class ToDoTriggerHandler {
    /**
     * Keeps Completed Date in step with the status, however the to-do was completed or reopened.
     *
     * @param rows Trigger.new.
     * @param oldMap Trigger.oldMap. Null on insert.
     */
    public static void handleBefore(List<To_Do__c> rows, Map<Id, To_Do__c> oldMap) {
        for (To_Do__c row : rows) {
            To_Do__c previous = oldMap == null ? null : oldMap.get(row.Id);
            Boolean completed = row.Status__c == ToDoConstants.STATUS_COMPLETED;
            if (completed && row.Completed_Date__c == null) {
                row.Completed_Date__c = row.Source__c == ToDoConstants.SOURCE_DAILY_FITNESS && row.To_Do_Date__c != null
                    ? row.To_Do_Date__c
                    : Date.today();
            } else if (!completed && previous != null && previous.Status__c == ToDoConstants.STATUS_COMPLETED) {
                row.Completed_Date__c = null;
            }
        }
    }

    /**
     * @param rows Trigger.new. Null on delete.
     * @param oldMap Trigger.oldMap. Null on insert and undelete.
     */
    public static void handleAfter(List<To_Do__c> rows, Map<Id, To_Do__c> oldMap) {
        Set<Id> ideaIds = new Set<Id>();
        List<To_Do__c> paidBills = new List<To_Do__c>();
        if (rows != null) {
            for (To_Do__c row : rows) {
                To_Do__c previous = oldMap == null ? null : oldMap.get(row.Id);
                if (row.Recurring_Bill__c != null && previous != null
                    && row.Status__c == ToDoConstants.STATUS_COMPLETED && previous.Status__c != ToDoConstants.STATUS_COMPLETED) {
                    paidBills.add(row);
                }
                if (row.Content_Idea__c != null && (previous == null || changed(row, previous))) {
                    ideaIds.add(row.Content_Idea__c);
                }
                if (previous != null && previous.Content_Idea__c != null && previous.Content_Idea__c != row.Content_Idea__c) {
                    ideaIds.add(previous.Content_Idea__c);
                }
            }
        } else if (oldMap != null) {
            for (To_Do__c previous : oldMap.values()) {
                if (previous.Content_Idea__c != null) {
                    ideaIds.add(previous.Content_Idea__c);
                }
            }
        }
        ContentIdeaRollupService.recalculate(ideaIds);
        if (!paidBills.isEmpty()) {
            RecurringBillService.payFromTodos(paidBills);
        }
    }

    private static Boolean changed(To_Do__c row, To_Do__c previous) {
        return row.Status__c != previous.Status__c
            || row.Content_Idea__c != previous.Content_Idea__c
            || row.Content_Stage__c != previous.Content_Stage__c;
    }
}