/**
 * Trigger handler for Expense__c DML events.
 * Routes affected Expense_Category__c IDs to ExpenseCategoryRollupService.
 */
public with sharing class ExpenseTriggerHandler {
    /**
     * Handles before delete events by stopping direct deletes of expenses mirrored from trips.
     *
     * @param oldExpenses Expense__c records about to be deleted.
     */
    public static void handleBeforeDelete(List<Expense__c> oldExpenses) {
        TripExpenseSyncService.guardMirrorDelete(oldExpenses);
    }

    /**
     * Handles after insert events by recalculating monthly totals for affected categories.
     *
     * @param newExpenses Newly inserted Expense__c records.
     */
    public static void handleAfterInsert(List<Expense__c> newExpenses) {
        Set<Id> categoryIds = collectCategoryIds(newExpenses);
        ExpenseCategoryRollupService.recalculateCurrentMonthSpend(categoryIds);
    }

    /**
     * Handles after update events when amount, date, or category changes.
     *
     * @param newExpenses Updated Expense__c records.
     * @param oldExpensesById Prior state of Expense__c records keyed by ID.
     */
    public static void handleAfterUpdate(
        List<Expense__c> newExpenses,
        Map<Id, Expense__c> oldExpensesById
    ) {
        if (newExpenses == null || oldExpensesById == null) {
            return;
        }
        Set<Id> affectedCategoryIds = new Set<Id>();
        for (Expense__c expense : newExpenses) {
            Expense__c oldExpense = oldExpensesById.get(expense.Id);
            if (oldExpense == null) {
                continue;
            }
            Boolean amountChanged = expense.Amount__c != oldExpense.Amount__c;
            Boolean dateChanged = expense.Expense_Date__c != oldExpense.Expense_Date__c;
            Boolean categoryChanged = expense.Expense_Category__c != oldExpense.Expense_Category__c;

            if (amountChanged || dateChanged || categoryChanged) {
                if (expense.Expense_Category__c != null) {
                    affectedCategoryIds.add(expense.Expense_Category__c);
                }
                if (oldExpense.Expense_Category__c != null) {
                    affectedCategoryIds.add(oldExpense.Expense_Category__c);
                }
            }
        }
        ExpenseCategoryRollupService.recalculateCurrentMonthSpend(affectedCategoryIds);
    }

    /**
     * Handles after delete events by recalculating monthly totals for affected categories and undoing
     * deleted recurring bill payments.
     *
     * @param oldExpenses Deleted Expense__c records.
     */
    public static void handleAfterDelete(List<Expense__c> oldExpenses) {
        Set<Id> categoryIds = collectCategoryIds(oldExpenses);
        ExpenseCategoryRollupService.recalculateCurrentMonthSpend(categoryIds);
        RecurringBillService.reversePayments(oldExpenses);
    }

    /**
     * Handles after undelete events by recalculating monthly totals and re-applying restored bill payments.
     *
     * @param restoredExpenses Undeleted Expense__c records.
     */
    public static void handleAfterUndelete(List<Expense__c> restoredExpenses) {
        Set<Id> categoryIds = collectCategoryIds(restoredExpenses);
        ExpenseCategoryRollupService.recalculateCurrentMonthSpend(categoryIds);
        RecurringBillService.reapplyPayments(restoredExpenses);
    }

    /**
     * Handles before insert events. Only the bill service may link a new expense to a bill, so a cloned bill
     * payment does not count as a payment.
     *
     * @param newExpenses Expenses being inserted.
     */
    public static void handleBeforeInsert(List<Expense__c> newExpenses) {
        RecurringBillService.stripCopiedBillLinks(newExpenses);
    }

    private static Set<Id> collectCategoryIds(List<Expense__c> expenses) {
        Set<Id> categoryIds = new Set<Id>();
        if (expenses == null) {
            return categoryIds;
        }
        for (Expense__c expense : expenses) {
            if (expense.Expense_Category__c != null) {
                categoryIds.add(expense.Expense_Category__c);
            }
        }
        return categoryIds;
    }
}