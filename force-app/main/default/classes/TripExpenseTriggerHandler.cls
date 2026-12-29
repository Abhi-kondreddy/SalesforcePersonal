/**
 * Trigger handler for Trip_Expense__c. Defaults the monthly category, then keeps the mirrored Expense__c in step.
 */
public with sharing class TripExpenseTriggerHandler {
    /**
     * Sets the Travel category when a trip expense is saved without one.
     *
     * @param records Trip expenses being inserted or updated.
     */
    public static void handleBeforeSave(List<Trip_Expense__c> records) {
        TripExpenseSyncService.applyDefaultCategory(records);
        TripSpendTypeService.applyExpenses(records);
    }

    /**
     * Creates the mirrored monthly expense after insert.
     *
     * @param records Newly inserted trip expenses.
     */
    public static void handleAfterInsert(List<Trip_Expense__c> records) {
        TripExpenseSyncService.syncAfterInsert(records);
    }

    /**
     * Updates the mirrored monthly expense when amount, date, category, or description changes.
     *
     * @param records Updated trip expenses.
     * @param oldRecords Prior values keyed by Id.
     */
    public static void handleAfterUpdate(List<Trip_Expense__c> records, Map<Id, Trip_Expense__c> oldRecords) {
        TripExpenseSyncService.syncAfterUpdate(records, oldRecords);
    }

    /**
     * Deletes mirrored monthly expenses after the source trip expense is deleted.
     *
     * @param records Deleted trip expenses.
     */
    public static void handleAfterDelete(List<Trip_Expense__c> records) {
        TripExpenseSyncService.syncAfterDelete(records);
    }

    /**
     * Restores mirrored monthly expenses when the source trip expense is undeleted.
     *
     * @param records Restored trip expenses.
     */
    public static void handleAfterUndelete(List<Trip_Expense__c> records) {
        TripExpenseSyncService.syncAfterUndelete(records);
    }
}