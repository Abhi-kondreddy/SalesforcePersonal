trigger ExpenseCategoryTrigger on Expense_Category__c (before delete) {
    ExpenseCategoryTriggerHandler.handleBeforeDelete(Trigger.old);
}