@isTest
private class ExpenseCategoryTriggerHandlerTest {
    @isTest
    static void blocksDeletingCategoryWithExpenses() {
        List<Expense_Category__c> categories = TestDataFactory.createCategories(2, true);
        insert new Expense__c(Expense_Category__c = categories[0].Id, Amount__c = 250, Expense_Date__c = Date.today());

        Test.startTest();
        Database.DeleteResult used = Database.delete(categories[0], false);
        Database.DeleteResult empty = Database.delete(categories[1], false);
        Test.stopTest();

        System.assert(!used.isSuccess(), 'A category with expenses must not be deleted');
        System.assert(used.getErrors()[0].getMessage().contains('deactivate it instead'), used.getErrors()[0].getMessage());
        System.assert(empty.isSuccess(), 'An empty category can be deleted');
        System.assertEquals(1, [SELECT COUNT() FROM Expense__c]);
    }
}