/**
 * Covers income, savings rate, and recurring bills.
 */
@isTest
private class MoneyFeaturesTest {
    private static List<Expense_Category__c> categories() {
        List<Expense_Category__c> categories = TestDataFactory.createCategories(2, false);
        categories[0].Category_Type__c = 'Need';
        categories[0].Monthly_Budget__c = null;
        categories[1].Category_Type__c = 'Savings';
        categories[1].Monthly_Budget__c = null;
        insert categories;
        return categories;
    }

    private static Recurring_Bill__c bill(String name, Id categoryId, Date due, Boolean autoLog) {
        return new Recurring_Bill__c(
            Name = name,
            Amount__c = 500,
            Expense_Category__c = categoryId,
            Frequency__c = 'Monthly',
            Next_Due_Date__c = due,
            Auto_Log__c = autoLog,
            Active__c = true,
            Remind_Days_Before__c = 3
        );
    }

    @isTest
    static void savingsRateCountsSavingsCategoriesAsSaved() {
        List<Expense_Category__c> cats = categories();
        Date today = Date.today();
        insert new Income__c(Name = 'Salary', Amount__c = 10000, Income_Date__c = today, Income_Type__c = 'Salary');
        insert new List<Expense__c>{
            new Expense__c(Expense_Category__c = cats[0].Id, Amount__c = 3000, Expense_Date__c = today),
            new Expense__c(Expense_Category__c = cats[1].Id, Amount__c = 2000, Expense_Date__c = today)
        };

        Test.startTest();
        MoneyMath.Savings savings = MoneyMath.savingsFor(today.toStartOfMonth(), today.toStartOfMonth().addMonths(1));
        ExpenseTrackerController.ExpenseAnalysisDTO analysis = ExpenseTrackerController.getExpenseAnalysis(null);
        MoneyController.OverviewDTO overview = MoneyController.getOverview();
        Test.stopTest();

        System.assertEquals(10000, savings.income);
        System.assertEquals(3000, savings.spent, 'Savings-type spend is not counted as spent');
        System.assertEquals(7000, savings.saved);
        System.assertEquals(70.0, savings.rate);
        System.assertEquals(10000, analysis.totalIncome);
        System.assertEquals(70.0, analysis.savingsRate);
        System.assertEquals(null, analysis.previousSavingsRate);
        System.assertEquals(10000, analysis.monthlyTrend[11].incomeAmount);
        System.assertEquals(70.0, overview.savingsRate);
        System.assertEquals(1, overview.recentIncome.size());
        System.assertEquals('No account set', overview.incomeByAccount[0].account, 'Income without an account is grouped');
    }

    @isTest
    static void incomeIsTotalledByDepositedAccount() {
        Date today = Date.today();
        Deposited_Account__c hdfc = new Deposited_Account__c(Name = 'HDFC Salary', Account_Type__c = 'Salary', Last_4_Digits__c = '4821');
        Deposited_Account__c zerodha = new Deposited_Account__c(Name = 'Zerodha', Account_Type__c = 'Investment');
        insert new List<Deposited_Account__c>{ hdfc, zerodha };
        insert new List<Income__c>{
            new Income__c(Name = 'Salary', Amount__c = 90000, Income_Date__c = today, Deposited_Account__c = hdfc.Id),
            new Income__c(Name = 'Dividend', Amount__c = 1500, Income_Date__c = today, Deposited_Account__c = zerodha.Id),
            new Income__c(Name = 'Bonus', Amount__c = 10000, Income_Date__c = today, Deposited_Account__c = hdfc.Id)
        };

        Test.startTest();
        MoneyController.OverviewDTO overview = MoneyController.getOverview();
        Test.stopTest();

        System.assertEquals(2, overview.incomeByAccount.size());
        System.assertEquals('HDFC Salary', overview.incomeByAccount[0].account, 'Largest account first');
        System.assertEquals(100000, overview.incomeByAccount[0].amount);
        System.assertEquals(1500, overview.incomeByAccount[1].amount);
        try {
            insert new Deposited_Account__c(Name = 'Bad', Last_4_Digits__c = '12a4');
            System.assert(false, 'Expected the last-4 rule to fire');
        } catch (DmlException ex) {
            System.assert(ex.getMessage().contains('Enter exactly 4 digits'), ex.getMessage());
        }
    }

    @isTest
    static void markPaidLogsExpenseAndMovesDueDate() {
        List<Expense_Category__c> cats = categories();
        Date today = Date.today();
        Deposited_Account__c hdfc = new Deposited_Account__c(Name = 'HDFC Savings');
        insert hdfc;
        Recurring_Bill__c rent = bill('Rent', cats[0].Id, today, false);
        rent.Paid_From_Account__c = hdfc.Id;
        insert rent;

        MoneyController.OverviewDTO before = MoneyController.getOverview();
        System.assertEquals('Due today', before.bills[0].dueLabel);
        System.assertEquals(500, before.billsDueNext30);

        Test.startTest();
        Id expenseId = MoneyController.markBillPaid(rent.Id);
        Test.stopTest();

        Expense__c expense = [
            SELECT Amount__c, Expense_Date__c, Merchant__c, Expense_Category__c, Recurring_Bill__c, Paid_From_Account__c
            FROM Expense__c WHERE Id = :expenseId
        ];
        System.assertEquals(rent.Id, expense.Recurring_Bill__c, 'Payment links back to its bill');
        System.assertEquals(hdfc.Id, expense.Paid_From_Account__c, 'Paid-from account is copied from the bill');
        System.assertEquals(500, expense.Amount__c);
        System.assertEquals(today, expense.Expense_Date__c);
        System.assertEquals('Rent', expense.Merchant__c);
        Recurring_Bill__c after = [SELECT Next_Due_Date__c, Last_Paid_Date__c FROM Recurring_Bill__c WHERE Id = :rent.Id];
        System.assertEquals(today.addMonths(1), after.Next_Due_Date__c);
        System.assertEquals(today, after.Last_Paid_Date__c);
    }

    @isTest
    static void manualBillGetsOnePayTodoThatMarkPaidCompletes() {
        List<Expense_Category__c> cats = categories();
        Date today = Date.today();
        Recurring_Bill__c rent = bill('Rent', cats[0].Id, today.addDays(3), false);
        Recurring_Bill__c later = bill('Later', cats[0].Id, today.addDays(10), false);
        Recurring_Bill__c auto = bill('Netflix', cats[0].Id, today.addDays(1), true);
        insert new List<Recurring_Bill__c>{ rent, later, auto };

        Test.startTest();
        RecurringBillService.processDue(today);
        RecurringBillService.processDue(today.addDays(1));
        Test.stopTest();

        List<To_Do__c> todos = [SELECT Name, Due_Date__c, Source__c, Status__c, Recurring_Bill__c FROM To_Do__c];
        System.assertEquals(1, todos.size(), 'Only the manual bill inside its reminder window gets a to-do, once');
        System.assertEquals('Pay Rent', todos[0].Name);
        System.assertEquals(rent.Next_Due_Date__c, todos[0].Due_Date__c);
        System.assertEquals(ToDoConstants.SOURCE_BILL, todos[0].Source__c);

        RecurringBillService.markPaid(rent.Id, today);
        To_Do__c closed = [SELECT Status__c, Completed_Date__c FROM To_Do__c WHERE Id = :todos[0].Id];
        System.assertEquals(ToDoConstants.STATUS_COMPLETED, closed.Status__c);
        System.assertEquals(today, closed.Completed_Date__c);
        System.assertEquals(1, [SELECT COUNT() FROM Expense__c WHERE Recurring_Bill__c = :rent.Id], 'Closing the to-do does not pay twice');
    }

    @isTest
    static void deletingLatestPaymentUndoesIt() {
        List<Expense_Category__c> cats = categories();
        Date today = Date.today();
        Recurring_Bill__c rent = bill('Rent', cats[0].Id, today, false);
        insert rent;
        RecurringBillService.processDue(today);
        Id first = RecurringBillService.markPaid(rent.Id, today.addDays(-1));
        Id second = RecurringBillService.markPaid(rent.Id, today);

        Test.startTest();
        delete new Expense__c(Id = first);
        Test.stopTest();
        System.assertEquals(today.addMonths(2), [SELECT Next_Due_Date__c FROM Recurring_Bill__c WHERE Id = :rent.Id].Next_Due_Date__c,
            'Deleting an older payment leaves the bill alone');

        delete new Expense__c(Id = second);
        Recurring_Bill__c after = [SELECT Next_Due_Date__c, Last_Paid_Date__c FROM Recurring_Bill__c WHERE Id = :rent.Id];
        System.assertEquals(today.addMonths(1), after.Next_Due_Date__c, 'Deleting the latest payment moves the due date back');
        System.assertEquals(null, after.Last_Paid_Date__c);

        To_Do__c todo = [SELECT Status__c FROM To_Do__c WHERE Recurring_Bill__c = :rent.Id];
        System.assertEquals(ToDoConstants.STATUS_COMPLETED, todo.Status__c, 'Only the to-do for the restored due date reopens');
    }

    @isTest
    static void deletingPaymentReopensPayTodo() {
        List<Expense_Category__c> cats = categories();
        Date today = Date.today();
        Recurring_Bill__c rent = bill('Rent', cats[0].Id, today, false);
        insert rent;
        RecurringBillService.processDue(today);
        Id paid = RecurringBillService.markPaid(rent.Id, today);

        Test.startTest();
        delete new Expense__c(Id = paid);
        Test.stopTest();

        System.assertEquals(today, [SELECT Next_Due_Date__c FROM Recurring_Bill__c WHERE Id = :rent.Id].Next_Due_Date__c);
        To_Do__c todo = [SELECT Status__c, Completed_Date__c FROM To_Do__c WHERE Recurring_Bill__c = :rent.Id];
        System.assertEquals(ToDoConstants.STATUS_NEW, todo.Status__c);
        System.assertEquals(null, todo.Completed_Date__c);
    }

    @isTest
    static void completingPayTodoMarksBillPaid() {
        List<Expense_Category__c> cats = categories();
        Date today = Date.today();
        Recurring_Bill__c rent = bill('Rent', cats[0].Id, today, false);
        insert rent;
        RecurringBillService.processDue(today);
        To_Do__c todo = [SELECT Id FROM To_Do__c WHERE Recurring_Bill__c = :rent.Id];

        Test.startTest();
        update new To_Do__c(Id = todo.Id, Status__c = ToDoConstants.STATUS_COMPLETED, Completed_Date__c = today);
        Test.stopTest();

        System.assertEquals(1, [SELECT COUNT() FROM Expense__c WHERE Recurring_Bill__c = :rent.Id]);
        System.assertEquals(today.addMonths(1), [SELECT Next_Due_Date__c FROM Recurring_Bill__c WHERE Id = :rent.Id].Next_Due_Date__c);

        update new To_Do__c(Id = todo.Id, Status__c = ToDoConstants.STATUS_NEW);
        update new To_Do__c(Id = todo.Id, Status__c = ToDoConstants.STATUS_COMPLETED, Completed_Date__c = today);
        System.assertEquals(1, [SELECT COUNT() FROM Expense__c WHERE Recurring_Bill__c = :rent.Id], 'Reopening an old cycle to-do does not pay again');
    }

    @isTest
    static void processDueLogsAutoBillsAndRemindsManualOnes() {
        List<Expense_Category__c> cats = categories();
        Date today = Date.today();
        Recurring_Bill__c netflix = bill('Netflix', cats[0].Id, today.addMonths(-1), true);
        insert new List<Recurring_Bill__c>{
            netflix,
            bill('Insurance', cats[0].Id, today.addDays(3), false),
            bill('Phone', cats[0].Id, today, false),
            bill('Gym', cats[0].Id, today.addDays(-1), false),
            bill('Water', cats[0].Id, today.addDays(-4), false),
            bill('Quiet', cats[0].Id, today.addDays(-5), false),
            bill('Later', cats[0].Id, today.addDays(10), false)
        };

        Test.startTest();
        RecurringBillService.processDue(today);
        Test.stopTest();

        System.assertEquals(2, [SELECT COUNT() FROM Expense__c WHERE Merchant__c = 'Netflix'], 'Catches up the missed month and today');
        System.assert([SELECT Next_Due_Date__c FROM Recurring_Bill__c WHERE Id = :netflix.Id].Next_Due_Date__c > today);
        Set<String> titles = new Set<String>(TrackerNotificationService.sentTitles);
        System.assert(titles.contains('Insurance is due in 3 days'), titles);
        System.assert(titles.contains('Phone is due today'), titles);
        System.assert(titles.contains('Gym is overdue by 1 day'), titles);
        System.assert(titles.contains('Water is overdue by 4 days'), 'Overdue reminders repeat every 3 days');
        System.assert(titles.contains('Bill logged'), titles);
        System.assertEquals(5, titles.size(), 'Day 5 overdue and a bill ten days out are not reminded');
    }

    @isTest
    static void overviewLabelsOverdueAndAutoBills() {
        List<Expense_Category__c> cats = categories();
        Date today = Date.today();
        insert new List<Recurring_Bill__c>{
            bill('Late', cats[0].Id, today.addDays(-2), false),
            bill('Auto', cats[0].Id, today.addDays(1), true)
        };

        MoneyController.OverviewDTO overview = MoneyController.getOverview();
        System.assertEquals('Overdue by 2 days', overview.bills[0].dueLabel);
        System.assertEquals('In 1 day · auto', overview.bills[1].dueLabel);
        System.assertEquals(null, overview.savingsRate, 'No income means no savings rate');

        String message;
        try {
            MoneyController.markBillPaid(null);
        } catch (AuraHandledException ex) {
            message = ex.getMessage();
        }
        System.assertEquals('Choose a bill to mark as paid.', message);
    }

    @isTest
    static void nextDueFollowsFrequency() {
        Date due = Date.newInstance(2026, 1, 31);
        System.assertEquals(Date.newInstance(2026, 2, 28), RecurringBillService.nextDueAfter(due, 'Monthly'));
        System.assertEquals(Date.newInstance(2026, 4, 30), RecurringBillService.nextDueAfter(due, 'Quarterly'));
        System.assertEquals(Date.newInstance(2027, 1, 31), RecurringBillService.nextDueAfter(due, 'Yearly'));
    }

    @isTest
    static void monthEndBillKeepsItsDay() {
        List<Expense_Category__c> cats = categories();
        Recurring_Bill__c rent = bill('Rent', cats[0].Id, Date.newInstance(2026, 1, 31), false);
        insert rent;

        Test.startTest();
        RecurringBillService.markPaid(rent.Id, Date.newInstance(2026, 1, 31));
        System.assertEquals(Date.newInstance(2026, 2, 28), [SELECT Next_Due_Date__c FROM Recurring_Bill__c WHERE Id = :rent.Id].Next_Due_Date__c);
        RecurringBillService.markPaid(rent.Id, Date.newInstance(2026, 2, 28));
        Test.stopTest();

        Recurring_Bill__c after = [SELECT Next_Due_Date__c, Due_Day__c FROM Recurring_Bill__c WHERE Id = :rent.Id];
        System.assertEquals(Date.newInstance(2026, 3, 31), after.Next_Due_Date__c, 'Goes back to the 31st after February');
        System.assertEquals(31, after.Due_Day__c);
    }

    @isTest
    static void resumingSkipsPausedMonths() {
        List<Expense_Category__c> cats = categories();
        Date today = Date.today();
        Recurring_Bill__c netflix = bill('Netflix', cats[0].Id, today.addMonths(-3), true);
        netflix.Active__c = false;
        insert netflix;

        Test.startTest();
        update new Recurring_Bill__c(Id = netflix.Id, Active__c = true);
        RecurringBillService.processDue(today);
        Test.stopTest();

        Date due = [SELECT Next_Due_Date__c FROM Recurring_Bill__c WHERE Id = :netflix.Id].Next_Due_Date__c;
        System.assert(due > today && due <= today.addMonths(1), 'Moves to the next upcoming due date: ' + due);
        System.assertEquals(0, [SELECT COUNT() FROM Expense__c WHERE Expense_Date__c < :today], 'Paused months are not logged');
        System.assert([SELECT COUNT() FROM Expense__c] <= 1, 'At most the payment due today is logged');
    }

    @isTest
    static void snoozedPayTodoStillPays() {
        List<Expense_Category__c> cats = categories();
        Date today = Date.today();
        Recurring_Bill__c rent = bill('Rent', cats[0].Id, today.addDays(2), false);
        insert rent;
        RecurringBillService.processDue(today);
        To_Do__c todo = [SELECT Id FROM To_Do__c WHERE Recurring_Bill__c = :rent.Id];
        update new To_Do__c(Id = todo.Id, Due_Date__c = today.addDays(6));

        Test.startTest();
        update new To_Do__c(Id = todo.Id, Status__c = ToDoConstants.STATUS_COMPLETED, Completed_Date__c = today);
        Test.stopTest();

        System.assertEquals(1, [SELECT COUNT() FROM Expense__c WHERE Recurring_Bill__c = :rent.Id]);
        System.assertEquals(today.addDays(2).addMonths(1), [SELECT Next_Due_Date__c FROM Recurring_Bill__c WHERE Id = :rent.Id].Next_Due_Date__c);
    }

    @isTest
    static void changingDueDateOrPausingCancelsPayTodo() {
        List<Expense_Category__c> cats = categories();
        Date today = Date.today();
        Recurring_Bill__c rent = bill('Rent', cats[0].Id, today.addDays(2), false);
        Recurring_Bill__c phone = bill('Phone', cats[0].Id, today.addDays(1), false);
        insert new List<Recurring_Bill__c>{ rent, phone };
        RecurringBillService.processDue(today);

        Test.startTest();
        update new Recurring_Bill__c(Id = rent.Id, Next_Due_Date__c = today.addDays(3));
        update new Recurring_Bill__c(Id = phone.Id, Active__c = false);
        RecurringBillService.processDue(today);
        Test.stopTest();

        List<To_Do__c> rentTodos = [SELECT Status__c, Due_Date__c FROM To_Do__c WHERE Recurring_Bill__c = :rent.Id ORDER BY Due_Date__c];
        System.assertEquals(2, rentTodos.size());
        System.assertEquals(ToDoConstants.STATUS_CANCELLED, rentTodos[0].Status__c, 'The old date to-do is cancelled');
        System.assertEquals(today.addDays(3), rentTodos[1].Due_Date__c, 'A to-do for the new date is created');
        System.assertEquals(ToDoConstants.STATUS_CANCELLED, [SELECT Status__c FROM To_Do__c WHERE Recurring_Bill__c = :phone.Id].Status__c);
    }

    @isTest
    static void undeletingPaymentReappliesItAndClonesDoNotLink() {
        List<Expense_Category__c> cats = categories();
        Date today = Date.today();
        Recurring_Bill__c rent = bill('Rent', cats[0].Id, today, false);
        insert rent;
        RecurringBillService.processDue(today);
        Id paid = RecurringBillService.markPaid(rent.Id, today);
        delete new Expense__c(Id = paid);

        Test.startTest();
        undelete new Expense__c(Id = paid);
        Expense__c copy = new Expense__c(Expense_Category__c = cats[0].Id, Amount__c = 500, Expense_Date__c = today, Recurring_Bill__c = rent.Id);
        insert copy;
        Test.stopTest();

        Recurring_Bill__c after = [SELECT Next_Due_Date__c, Last_Paid_Date__c FROM Recurring_Bill__c WHERE Id = :rent.Id];
        System.assertEquals(today.addMonths(1), after.Next_Due_Date__c, 'Restoring the payment moves the due date forward again');
        System.assertEquals(today, after.Last_Paid_Date__c);
        System.assertEquals(ToDoConstants.STATUS_COMPLETED, [SELECT Status__c FROM To_Do__c WHERE Recurring_Bill__c = :rent.Id].Status__c);
        System.assertEquals(null, [SELECT Recurring_Bill__c FROM Expense__c WHERE Id = :copy.Id].Recurring_Bill__c, 'A copied expense is not a bill payment');
    }

    @isTest
    static void billCreatedInsideReminderWindowIsRemindedAndLongWindowsWork() {
        List<Expense_Category__c> cats = categories();
        Date today = Date.today();
        Recurring_Bill__c insurance = bill('Insurance', cats[0].Id, today.addDays(2), false);
        Recurring_Bill__c tax = bill('Tax', cats[0].Id, today.addDays(40), false);
        tax.Remind_Days_Before__c = 45;
        insert new List<Recurring_Bill__c>{ insurance, tax };

        Test.startTest();
        RecurringBillService.processDue(today);
        Test.stopTest();

        Set<String> titles = new Set<String>(TrackerNotificationService.sentTitles);
        System.assert(titles.contains('Insurance is due in 2 days'), titles);
        System.assert(titles.contains('Tax is due in 40 days'), titles);
        System.assertEquals(2, [SELECT COUNT() FROM To_Do__c]);
    }

    @isTest
    static void budgetUsesOnlyBudgetedCategoriesAndSpentLeavesOutSavings() {
        List<Expense_Category__c> cats = categories();
        cats[0].Monthly_Budget__c = 1000;
        update cats[0];
        Date today = Date.today();
        insert new List<Expense__c>{
            new Expense__c(Expense_Category__c = cats[0].Id, Amount__c = 500, Expense_Date__c = today),
            new Expense__c(Expense_Category__c = cats[1].Id, Amount__c = 2000, Expense_Date__c = today)
        };

        Test.startTest();
        ExpenseTrackerController.ExpenseAnalysisDTO analysis = ExpenseTrackerController.getExpenseAnalysis(null);
        ExpenseTrackerController.TrackerSnapshotDTO snapshot = ExpenseTrackerController.getTrackerSnapshot();
        Test.stopTest();

        System.assertEquals(500, analysis.totalSpent);
        System.assertEquals(50.0, analysis.budgetUsedPercent, 'Unbudgeted savings do not count against the budget');
        System.assertEquals(500, snapshot.monthTotal);
        System.assertEquals(500, snapshot.budgetedMonthTotal);
    }
}