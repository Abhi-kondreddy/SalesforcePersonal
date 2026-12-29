/**
 * Expenses are master-detail children of their category, so deleting a category would silently delete its history.
 */
public with sharing class ExpenseCategoryTriggerHandler {
    public static void handleBeforeDelete(List<Expense_Category__c> rows) {
        for (Expense_Category__c row : rows) {
            if (row.Expense_Count__c != null && row.Expense_Count__c > 0) {
                row.addError(
                    'This category has ' + row.Expense_Count__c.intValue() +
                    ' expenses. Deleting it would delete them too, so deactivate it instead.'
                );
            }
        }
    }
}