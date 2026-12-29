/**
 * Unit tests for ExpenseCategoryRollupService, ExpenseTrigger, ExpenseTriggerHandler,
 * and MonthlyExpenseResetSchedulable.
 */
@isTest
private class ExpenseCategoryRollupServiceTest {
    private static final Integer BULK_RECORD_COUNT = 251;
    private static final Decimal UNIT_AMOUNT = 10.00;

    @TestSetup
    static void setupTestData() {
        TestDataFactory.createCategories(2, true);
    }

    @isTest
    static void shouldAccumulateCurrentMonthSpend_WhenExpensesInserted() {
        // Given
        Expense_Category__c category = queryCategoryByName('Test Category 0');
        Date todayDate = Date.today();
        Date previousMonthDate = todayDate.toStartOfMonth().addDays(-1);
        List<Expense__c> expenses = new List<Expense__c>();
        expenses.addAll(TestDataFactory.createExpenses(category.Id, 2, 45.50, todayDate, false));
        expenses.addAll(TestDataFactory.createExpenses(category.Id, 1, 100.00, previousMonthDate, false));

        // When
        Test.startTest();
        insert expenses;
        Test.stopTest();

        // Then
        Expense_Category__c updated = queryCategoryById(category.Id);
        Assert.areEqual(91.00, updated.Current_Month_Spent__c, 'Only current month expenses should roll into Current_Month_Spent__c');
        Assert.areEqual(191.00, updated.Total_All_Time_Spent__c, 'All-time roll-up summary should include every expense');
        Assert.areEqual(3, updated.Expense_Count__c, 'Expense count roll-up should reflect all three records');
        Assert.areEqual('On Track', updated.Budget_Status__c, 'Budget status should be On Track below 80%');
    }

    @isTest
    static void shouldRecalculateBothCategories_WhenExpenseReparented() {
        // Given
        Expense_Category__c sourceCategory = queryCategoryByName('Test Category 0');
        Expense_Category__c targetCategory = queryCategoryByName('Test Category 1');
        Expense__c expense = TestDataFactory.createExpenses(sourceCategory.Id, 1, 120.00, Date.today(), true)[0];

        // When
        Test.startTest();
        expense.Expense_Category__c = targetCategory.Id;
        update expense;
        Test.stopTest();

        // Then
        Expense_Category__c updatedSource = queryCategoryById(sourceCategory.Id);
        Expense_Category__c updatedTarget = queryCategoryById(targetCategory.Id);
        Assert.areEqual(0, updatedSource.Current_Month_Spent__c, 'Source category spend should reset to 0 after reparenting');
        Assert.areEqual(120.00, updatedTarget.Current_Month_Spent__c, 'Target category spend should reflect the moved expense');
    }

    @isTest
    static void shouldRecalculateSpend_WhenExpenseAmountAndDateUpdated() {
        // Given
        Expense_Category__c category = queryCategoryByName('Test Category 0');
        Expense__c expense = TestDataFactory.createExpenses(category.Id, 1, 75.00, Date.today(), true)[0];

        // When
        Test.startTest();
        expense.Amount__c = 450.00;
        update expense;
        Test.stopTest();

        // Then
        Expense_Category__c updated = queryCategoryById(category.Id);
        Assert.areEqual(450.00, updated.Current_Month_Spent__c, 'Current month spend should reflect updated amount');
        Assert.areEqual('Near Limit', updated.Budget_Status__c, 'Spending 90% of 500 budget should report Near Limit');
    }

    @isTest
    static void shouldZeroOutSpend_WhenExpenseDateMovedOutOfCurrentMonth() {
        // Given
        Expense_Category__c category = queryCategoryByName('Test Category 0');
        Expense__c expense = TestDataFactory.createExpenses(category.Id, 1, 80.00, Date.today(), true)[0];

        // When
        Test.startTest();
        expense.Expense_Date__c = Date.today().toStartOfMonth().addDays(-2);
        update expense;
        Test.stopTest();

        // Then
        Expense_Category__c updated = queryCategoryById(category.Id);
        Assert.areEqual(0, updated.Current_Month_Spent__c, 'Moving expense to previous month should exclude it from current month total');
    }

    @isTest
    static void shouldRecalculateSpend_WhenExpenseDeletedAndUndeleted() {
        // Given
        Expense_Category__c category = queryCategoryByName('Test Category 0');
        Expense__c expense = TestDataFactory.createExpenses(category.Id, 1, 600.00, Date.today(), true)[0];

        // When
        Test.startTest();
        delete expense;
        Expense_Category__c afterDelete = queryCategoryById(category.Id);
        undelete expense;
        Expense_Category__c afterUndelete = queryCategoryById(category.Id);
        Test.stopTest();

        // Then
        Assert.areEqual(0, afterDelete.Current_Month_Spent__c, 'Deleting the only expense should set monthly spend to 0');
        Assert.areEqual(600.00, afterUndelete.Current_Month_Spent__c, 'Undeleting the expense should restore monthly spend');
        Assert.areEqual('Over Budget', afterUndelete.Budget_Status__c, 'Spending over 500 budget should report Over Budget');
    }

    @isTest
    static void shouldProcessBulkInsert_WhenCrossingBatchBoundary() {
        // Given
        Expense_Category__c category = queryCategoryByName('Test Category 0');
        List<Expense__c> bulkExpenses = TestDataFactory.createExpenses(
            category.Id,
            BULK_RECORD_COUNT,
            UNIT_AMOUNT,
            Date.today(),
            false
        );

        // When
        Test.startTest();
        insert bulkExpenses;
        Test.stopTest();

        // Then
        Expense_Category__c updated = queryCategoryById(category.Id);
        Decimal expectedTotal = BULK_RECORD_COUNT * UNIT_AMOUNT;
        Assert.areEqual(expectedTotal, updated.Current_Month_Spent__c, 'Bulk insert of 251 records should aggregate accurately');
        Assert.areEqual(BULK_RECORD_COUNT, updated.Expense_Count__c, 'Roll-up count should match all 251 inserted expenses');
    }

    @isTest
    static void shouldHandleNullCategorySet_Gracefully() {
        // When
        Test.startTest();
        ExpenseCategoryRollupService.recalculateCurrentMonthSpend(null);
        Test.stopTest();

        // Then
        Expense_Category__c unchanged = queryCategoryByName('Test Category 0');
        Assert.areEqual(0, unchanged.Current_Month_Spent__c, 'Null category ID set should safely no-op');
    }

    @isTest
    static void shouldHandleEmptyCategorySet_Gracefully() {
        // When
        Test.startTest();
        ExpenseCategoryRollupService.recalculateCurrentMonthSpend(new Set<Id>());
        Test.stopTest();

        // Then
        Expense_Category__c unchanged = queryCategoryByName('Test Category 0');
        Assert.areEqual(0, unchanged.Current_Month_Spent__c, 'Empty category ID set should safely no-op');
    }

    @isTest
    static void shouldRecalculateAllCategories_WhenSchedulableExecutes() {
        // Given
        Expense_Category__c category = queryCategoryByName('Test Category 0');
        category.Current_Month_Spent__c = 999.00;
        update category;

        // When
        Test.startTest();
        new MonthlyExpenseResetSchedulable().execute(null);
        Test.stopTest();

        // Then
        Expense_Category__c resetCategory = queryCategoryById(category.Id);
        Assert.areEqual(0, resetCategory.Current_Month_Spent__c, 'Monthly rollover job should reconcile stale spend back to 0');
    }

    @isTest
    static void shouldRegisterCronTrigger_WhenScheduleMonthlyCalled() {
        // When
        Test.startTest();
        Id jobId = MonthlyExpenseResetSchedulable.scheduleMonthly('Expense Rollover Test ' + Crypto.getRandomInteger());
        Test.stopTest();

        // Then
        CronTrigger scheduledJob = [
            SELECT Id, CronExpression, State
            FROM CronTrigger
            WHERE Id = :jobId
        ];
        Assert.areEqual(
            MonthlyExpenseResetSchedulable.MONTHLY_FIRST_DAY_CRON,
            scheduledJob.CronExpression,
            'Cron expression should match the 1st-of-month schedule'
        );
    }

    @isTest
    static void shouldUseStandardJobName_WhenScheduleMonthlyCalledWithoutName() {
        Boolean alreadyScheduled = ![
            SELECT Id
            FROM CronTrigger
            WHERE CronJobDetail.Name = :MonthlyExpenseResetSchedulable.DEFAULT_JOB_NAME
        ].isEmpty();
        try {
            Id jobId = MonthlyExpenseResetSchedulable.scheduleMonthly();
            Assert.isFalse(alreadyScheduled, 'Scheduling should fail when the job already exists');
            Assert.areEqual(
                MonthlyExpenseResetSchedulable.DEFAULT_JOB_NAME,
                [SELECT CronJobDetail.Name FROM CronTrigger WHERE Id = :jobId].CronJobDetail.Name,
                'Default schedule should use the standard job name'
            );
        } catch (AsyncException ex) {
            Assert.isTrue(alreadyScheduled, 'Only an existing job should block scheduling: ' + ex.getMessage());
        }
    }

    private static Expense_Category__c queryCategoryByName(String categoryName) {
        return [
            SELECT Id, Name, Current_Month_Spent__c, Total_All_Time_Spent__c, Expense_Count__c, Budget_Status__c
            FROM Expense_Category__c
            WHERE Name = :categoryName
            LIMIT 1
        ];
    }

    private static Expense_Category__c queryCategoryById(Id categoryId) {
        return [
            SELECT Id, Name, Current_Month_Spent__c, Total_All_Time_Spent__c, Expense_Count__c, Budget_Status__c
            FROM Expense_Category__c
            WHERE Id = :categoryId
            LIMIT 1
        ];
    }
}