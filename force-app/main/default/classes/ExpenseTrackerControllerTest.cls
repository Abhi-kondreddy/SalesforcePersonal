/**
 * Unit tests for ExpenseTrackerController, ExpenseCategorySelector, and ExpenseSelector.
 */
@isTest
private class ExpenseTrackerControllerTest {
    @TestSetup
    static void setupTestData() {
        List<Expense_Category__c> categories = TestDataFactory.createCategories(2, true);
        TestDataFactory.createExpenses(categories[0].Id, 2, 25.00, Date.today(), true);
        TestDataFactory.createExpenses(categories[1].Id, 1, 50.00, Date.today().addDays(-1), true);
    }

    @isTest
    static void shouldReturnTrackerSnapshot_WhenActiveDataExists() {
        // When
        Test.startTest();
        ExpenseTrackerController.TrackerSnapshotDTO snapshot = ExpenseTrackerController.getTrackerSnapshot();
        Test.stopTest();

        // Then
        Assert.areEqual(2, snapshot.categories.size(), 'Snapshot should include both active categories');
        Assert.areEqual(3, snapshot.recentExpenses.size(), 'Snapshot should include all three recent expenses');
        Assert.areEqual(50.00, snapshot.todayTotal, 'Today total should sum only expenses dated today');
        Assert.areEqual(1000.00, snapshot.totalMonthlyBudget, 'Total monthly budget should sum budgets across active categories');
        Assert.isTrue(snapshot.paymentMethods.contains('UPI'), 'Payment methods list should include active picklist values');
    }

    @isTest
    static void shouldReturnCategorySummary_WhenValidCategoryIdProvided() {
        // Given
        Expense_Category__c category = [SELECT Id FROM Expense_Category__c WHERE Name = 'Test Category 0' LIMIT 1];

        // When
        Test.startTest();
        ExpenseTrackerController.CategorySummaryDTO summary = ExpenseTrackerController.getCategorySummary(category.Id);
        Test.stopTest();

        // Then
        Assert.areEqual(category.Id, summary.category.Id, 'Returned category should match requested ID');
        Assert.areEqual(2, summary.recentExpenses.size(), 'Recent expenses should include only child expenses of this category');
        Assert.areEqual(50.00, summary.category.Current_Month_Spent__c, 'Category monthly spend should match logged expenses');
    }

    @isTest
    static void shouldThrowException_WhenGetCategorySummaryReceivesNullId() {
        // When / Then
        Test.startTest();
        try {
            ExpenseTrackerController.getCategorySummary(null);
            Assert.fail('Expected AuraHandledException for null categoryId');
        } catch (AuraHandledException ex) {
            Assert.isTrue(ex.getMessage().contains('Category ID is required'), 'Error should specify missing category ID');
        }
        Test.stopTest();
    }

    @isTest
    static void shouldLogExpenseAndUpdateCategory_WhenValidInputsProvided() {
        // Given
        Expense_Category__c category = [SELECT Id FROM Expense_Category__c WHERE Name = 'Test Category 0' LIMIT 1];

        // When
        Test.startTest();
        Id newExpenseId = ExpenseTrackerController.logExpense(
            category.Id,
            35.75,
            Date.today(),
            'Blue Bottle Coffee',
            'Credit Card',
            'Latte and pastry',
            null
        );
        Test.stopTest();

        // Then
        Expense__c created = [
            SELECT Id, Amount__c, Merchant__c, Payment_Method__c, Notes__c, Expense_Category__c
            FROM Expense__c
            WHERE Id = :newExpenseId
        ];
        Expense_Category__c updatedCategory = [
            SELECT Current_Month_Spent__c
            FROM Expense_Category__c
            WHERE Id = :category.Id
        ];
        Assert.areEqual(35.75, created.Amount__c, 'Amount should persist accurately');
        Assert.areEqual('Blue Bottle Coffee', created.Merchant__c, 'Merchant should persist accurately');
        Assert.areEqual('Credit Card', created.Payment_Method__c, 'Payment method should persist accurately');
        Assert.areEqual(85.75, updatedCategory.Current_Month_Spent__c, 'Trigger should roll new expense into category spend');
    }

    @isTest
    static void shouldThrowException_WhenLogExpenseMissingCategory() {
        // When / Then
        Test.startTest();
        try {
            ExpenseTrackerController.logExpense(null, 20.00, Date.today(), 'Store', 'Cash', null, null);
            Assert.fail('Expected AuraHandledException when category is null');
        } catch (AuraHandledException ex) {
            Assert.isTrue(ex.getMessage().contains('select an expense category'), 'Error should prompt to select a category');
        }
        Test.stopTest();
    }

    @isTest
    static void shouldThrowException_WhenLogExpenseHasNonPositiveAmount() {
        // Given
        Expense_Category__c category = [SELECT Id FROM Expense_Category__c WHERE Name = 'Test Category 0' LIMIT 1];

        // When / Then
        Test.startTest();
        try {
            ExpenseTrackerController.logExpense(category.Id, 0, Date.today(), 'Store', 'Cash', null, null);
            Assert.fail('Expected AuraHandledException when amount is zero');
        } catch (AuraHandledException ex) {
            Assert.isTrue(ex.getMessage().contains('greater than zero'), 'Error should require amount greater than zero');
        }
        Test.stopTest();
    }

    @isTest
    static void shouldDeleteExpenseAndRecalculate_WhenValidExpenseIdProvided() {
        // Given
        Expense_Category__c category = [SELECT Id FROM Expense_Category__c WHERE Name = 'Test Category 0' LIMIT 1];
        Expense__c targetExpense = [
            SELECT Id
            FROM Expense__c
            WHERE Expense_Category__c = :category.Id
            LIMIT 1
        ];

        // When
        Test.startTest();
        ExpenseTrackerController.deleteExpense(targetExpense.Id);
        Test.stopTest();

        // Then
        List<Expense__c> remaining = [SELECT Id FROM Expense__c WHERE Id = :targetExpense.Id];
        Expense_Category__c updatedCategory = [
            SELECT Current_Month_Spent__c
            FROM Expense_Category__c
            WHERE Id = :category.Id
        ];
        Assert.areEqual(0, remaining.size(), 'Deleted expense should no longer exist');
        Assert.areEqual(25.00, updatedCategory.Current_Month_Spent__c, 'Category monthly spend should decrease by deleted amount');
    }

    @isTest
    static void shouldReturnAllCategoryExpenses_WhenMonthIsAll() {
        // Given
        Expense_Category__c category = [SELECT Id FROM Expense_Category__c WHERE Name = 'Test Category 0' LIMIT 1];
        Date previousMonthDate = Date.today().toStartOfMonth().addDays(-1);
        TestDataFactory.createExpenses(category.Id, 1, 40.00, previousMonthDate, true);

        // When
        Test.startTest();
        ExpenseTrackerController.CategoryExpensesDTO ledger = ExpenseTrackerController.getCategoryExpenses(
            category.Id,
            'ALL'
        );
        Test.stopTest();

        // Then
        Assert.areEqual(3, ledger.expenseCount, 'All months should include current and previous month expenses');
        Assert.areEqual(90.00, ledger.filteredTotal, 'All-month total should sum every child expense');
        Assert.areEqual(2, ledger.availableMonths.size(), 'Distinct months should include current and previous month');
        Assert.isTrue(ledger.paymentMethods.contains('UPI'), 'Payment methods should be returned with the ledger');
    }

    @isTest
    static void shouldFilterCategoryExpenses_WhenSpecificMonthProvided() {
        // Given
        Expense_Category__c category = [SELECT Id FROM Expense_Category__c WHERE Name = 'Test Category 0' LIMIT 1];
        Date previousMonthDate = Date.today().toStartOfMonth().addDays(-1);
        TestDataFactory.createExpenses(category.Id, 1, 40.00, previousMonthDate, true);
        String currentMonthKey = formatMonthKey(Date.today());
        String previousMonthKey = formatMonthKey(previousMonthDate);

        // When
        Test.startTest();
        ExpenseTrackerController.CategoryExpensesDTO currentLedger = ExpenseTrackerController.getCategoryExpenses(
            category.Id,
            currentMonthKey
        );
        ExpenseTrackerController.CategoryExpensesDTO previousLedger = ExpenseTrackerController.getCategoryExpenses(
            category.Id,
            previousMonthKey
        );
        Test.stopTest();

        // Then
        Assert.areEqual(2, currentLedger.expenseCount, 'Current month should include only the two setup expenses');
        Assert.areEqual(50.00, currentLedger.filteredTotal, 'Current month total should be 50');
        Assert.areEqual(1, previousLedger.expenseCount, 'Previous month should include only the added expense');
        Assert.areEqual(40.00, previousLedger.filteredTotal, 'Previous month total should be 40');
    }

    @isTest
    static void shouldReturnEmptyLedger_WhenMonthHasNoExpenses() {
        // Given
        Expense_Category__c category = [SELECT Id FROM Expense_Category__c WHERE Name = 'Test Category 0' LIMIT 1];

        // When
        Test.startTest();
        ExpenseTrackerController.CategoryExpensesDTO ledger = ExpenseTrackerController.getCategoryExpenses(
            category.Id,
            '1999-01'
        );
        Test.stopTest();

        // Then
        Assert.areEqual(0, ledger.expenseCount, 'A month with no expenses should return an empty ledger');
        Assert.areEqual(0, ledger.filteredTotal, 'Empty ledger total should be zero');
        Assert.areEqual(0, ledger.expenses.size(), 'Expense list should be empty');
        Assert.areEqual(1, ledger.availableMonths.size(), 'Available months should still list months that have expenses');
    }

    @isTest
    static void shouldThrowException_WhenGetCategoryExpensesReceivesNullId() {
        // When / Then
        Test.startTest();
        try {
            ExpenseTrackerController.getCategoryExpenses(null, 'ALL');
            Assert.fail('Expected AuraHandledException for null categoryId');
        } catch (AuraHandledException ex) {
            Assert.isTrue(ex.getMessage().contains('Category ID is required'), 'Error should specify missing category ID');
        }
        Test.stopTest();
    }

    @isTest
    static void shouldThrowException_WhenDeleteExpenseReceivesNullId() {
        // When / Then
        Test.startTest();
        try {
            ExpenseTrackerController.deleteExpense(null);
            Assert.fail('Expected AuraHandledException for null expenseId');
        } catch (AuraHandledException ex) {
            Assert.isTrue(ex.getMessage().contains('Expense ID is required'), 'Error should indicate missing expense ID');
        }
        Test.stopTest();
    }

    @isTest
    static void shouldReturnCurrentMonthAnalysis_WhenMonthIsBlank() {
        // When
        Test.startTest();
        ExpenseTrackerController.ExpenseAnalysisDTO analysis = ExpenseTrackerController.getExpenseAnalysis(null);
        Test.stopTest();

        // Then
        Assert.areEqual(formatMonthKey(Date.today()), analysis.selectedMonth, 'Blank month should default to current month');
        Assert.areEqual(100.00, analysis.totalSpent, 'Current month total should match setup expenses');
        Assert.areEqual(3, analysis.expenseCount, 'Current month should have 3 setup expenses');
        Assert.areEqual(33.33, analysis.averageExpense, 'Average should be 33.33');
        Assert.areEqual(50.00, analysis.largestExpenseAmount, 'Largest expense should be 50.00');
        Assert.areEqual(12, analysis.monthlyTrend.size(), 'Trend should always return 12 months');
        Assert.isTrue(analysis.byCategory.size() > 0, 'Category breakdown should be populated');
        Assert.isTrue(analysis.byDay.size() > 0, 'Daily breakdown should be populated');
        Assert.isTrue(analysis.byPaymentMethod.size() > 0, 'Payment method breakdown should be populated');
        Assert.isTrue(analysis.byCategoryType.size() > 0, 'Category type breakdown should be populated');
        Assert.isTrue(analysis.topMerchants.size() > 0, 'Top merchants should be populated');
        Assert.areEqual(3, analysis.largestExpenses.size(), 'Largest expenses list should include setup records');
    }

    @isTest
    static void shouldReturnPriorMonthAnalysis_AndMonthOverMonthDelta() {
        // Given
        Expense_Category__c category = [SELECT Id FROM Expense_Category__c WHERE Name = 'Test Category 0' LIMIT 1];
        Date previousMonthDate = Date.today().toStartOfMonth().addDays(-1);
        TestDataFactory.createExpenses(category.Id, 1, 200.00, previousMonthDate, true);
        String currentMonthKey = formatMonthKey(Date.today());
        String previousMonthKey = formatMonthKey(previousMonthDate);

        // When
        Test.startTest();
        ExpenseTrackerController.ExpenseAnalysisDTO currentAnalysis = ExpenseTrackerController.getExpenseAnalysis(currentMonthKey);
        ExpenseTrackerController.ExpenseAnalysisDTO priorAnalysis = ExpenseTrackerController.getExpenseAnalysis(previousMonthKey);
        Test.stopTest();

        // Then
        Assert.areEqual(200.00, currentAnalysis.previousMonthSpent, 'Previous month spent should be 200');
        Assert.areEqual(-100.00, currentAnalysis.monthOverMonthDelta, 'Delta should be -100');
        Assert.areEqual(-50.0, currentAnalysis.monthOverMonthPercent, 'Delta percent should be -50.0%');
        Assert.areEqual(200.00, priorAnalysis.totalSpent, 'Prior month total should be 200');
        Assert.areEqual(1, priorAnalysis.expenseCount, 'Prior month count should be 1');
    }

    @isTest
    static void shouldReturnZeroedAnalysis_WhenMonthHasNoExpenses() {
        // When
        Test.startTest();
        ExpenseTrackerController.ExpenseAnalysisDTO analysis = ExpenseTrackerController.getExpenseAnalysis('1999-01');
        Test.stopTest();

        // Then
        Assert.areEqual('1999-01', analysis.selectedMonth, 'Selected month should echo requested month');
        Assert.areEqual(0, analysis.totalSpent, 'Empty month should have zero total');
        Assert.areEqual(0, analysis.expenseCount, 'Empty month should have zero count');
        Assert.areEqual(0, analysis.byCategory.size(), 'Category breakdown should be empty');
        Assert.areEqual(12, analysis.monthlyTrend.size(), 'Trend should still have 12 entries');
    }

    private static String formatMonthKey(Date expenseDate) {
        return String.valueOf(expenseDate.year()) + '-' + String.valueOf(expenseDate.month()).leftPad(2, '0');
    }
}