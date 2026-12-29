/**
 * Test data for the Money app tests.
 */
@isTest
public class TestDataFactory {
    /**
     * Creates Expense_Category__c records with deterministic defaults.
     *
     * @param count Number of category records to create.
     * @param doInsert Whether to insert records into the database.
     * @return List of created Expense_Category__c records.
     */
    public static List<Expense_Category__c> createCategories(Integer count, Boolean doInsert) {
        List<Expense_Category__c> categories = new List<Expense_Category__c>();
        for (Integer i = 0; i < count; i++) {
            categories.add(
                new Expense_Category__c(
                    Name = 'Test Category ' + i,
                    Category_Type__c = 'Need',
                    Monthly_Budget__c = 500,
                    Is_Active__c = true,
                    Sort_Order__c = (i + 1) * 10,
                    Color_Hex__c = '#2E844A'
                )
            );
        }
        if (doInsert) {
            insert categories;
        }
        return categories;
    }

    /**
     * Creates Expense__c records linked to a specified parent category.
     *
     * @param categoryId Parent Expense_Category__c record ID.
     * @param count Number of expense records to create.
     * @param amount Amount assigned to each expense.
     * @param expenseDate Date assigned to each expense.
     * @param doInsert Whether to insert records into the database.
     * @return List of created Expense__c records.
     */
    public static List<Expense__c> createExpenses(
        Id categoryId,
        Integer count,
        Decimal amount,
        Date expenseDate,
        Boolean doInsert
    ) {
        List<Expense__c> expenses = new List<Expense__c>();
        for (Integer i = 0; i < count; i++) {
            expenses.add(
                new Expense__c(
                    Expense_Category__c = categoryId,
                    Amount__c = amount,
                    Expense_Date__c = expenseDate,
                    Merchant__c = 'Test Merchant ' + i,
                    Payment_Method__c = 'UPI',
                    Notes__c = 'Synthetic test note ' + i
                )
            );
        }
        if (doInsert) {
            insert expenses;
        }
        return expenses;
    }
}