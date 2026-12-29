/**
 * Covers the Main app rules for auto-abandon, completed dates, early recurring generation, bills on the home page,
 * and bill figures on past weekly snapshots.
 */
@isTest
private class MainFixesTest {
    @TestSetup
    static void setupAccess() {
        ToDoTestDataFactory.grantAccess();
    }

    private static Recurring_Bill__c bill(String name, Date due) {
        Expense_Category__c category = TestDataFactory.createCategories(1, true)[0];
        Recurring_Bill__c row = new Recurring_Bill__c(Name = name, Amount__c = 500, Expense_Category__c = category.Id,
            Frequency__c = 'Monthly', Next_Due_Date__c = due, Active__c = true, Remind_Days_Before__c = 3);
        insert row;
        return row;
    }

    @isTest
    static void onHoldAndBillPrioritiesAreNotAbandonedOrNudged() {
        Date yesterday = Date.today().addDays(-1);
        To_Do__c normal = ToDoTestDataFactory.createPriority('Normal', yesterday.addDays(-1));
        To_Do__c onHold = ToDoTestDataFactory.createPriority('On hold', yesterday.addDays(-1));
        update new To_Do__c(Id = onHold.Id, Status__c = ToDoConstants.STATUS_ON_HOLD);
        Recurring_Bill__c rent = bill('Rent', Date.today().addDays(1));
        RecurringBillService.processDue(Date.today());
        To_Do__c pay = [SELECT Id FROM To_Do__c WHERE Recurring_Bill__c = :rent.Id];
        update new To_Do__c(Id = pay.Id, Is_Priority__c = true, Priority_Since__c = yesterday.addDays(-1), Status__c = ToDoConstants.STATUS_PRIORITIZED);

        Test.startTest();
        Database.executeBatch(new ToDoNightlyBatch(yesterday), 200);
        Test.stopTest();

        System.assertEquals(ToDoConstants.STATUS_ABANDONED, [SELECT Status__c FROM To_Do__c WHERE Id = :normal.Id].Status__c);
        System.assertEquals(ToDoConstants.STATUS_ON_HOLD, [SELECT Status__c FROM To_Do__c WHERE Id = :onHold.Id].Status__c);
        System.assertEquals(ToDoConstants.STATUS_PRIORITIZED, [SELECT Status__c FROM To_Do__c WHERE Id = :pay.Id].Status__c);

        ToDoController.HomeSnapshot home = ToDoController.getHomeSnapshot(Date.today());
        System.assertEquals(1, home.billItems.size(), 'The pay to-do shows on the home page');
        System.assertEquals(rent.Id, home.billItems[0].billId);
        System.assertEquals(500, home.billItems[0].billAmount);
        for (ToDoController.ToDoCard card : home.priorityItems) {
            System.assertEquals(card.recordId == normal.Id, card.needsUpdate == true, card.name);
        }
    }

    @isTest
    static void completedDateFollowsStatusOnStandardEdits() {
        To_Do__c todo = ToDoTestDataFactory.createManual('Edit me', 'Personal', null, true);

        Test.startTest();
        update new To_Do__c(Id = todo.Id, Status__c = ToDoConstants.STATUS_COMPLETED);
        Date completed = [SELECT Completed_Date__c FROM To_Do__c WHERE Id = :todo.Id].Completed_Date__c;
        update new To_Do__c(Id = todo.Id, Status__c = ToDoConstants.STATUS_IN_PROGRESS);
        Test.stopTest();

        System.assertEquals(Date.today(), completed);
        System.assertEquals(null, [SELECT Completed_Date__c FROM To_Do__c WHERE Id = :todo.Id].Completed_Date__c, 'Reopening clears the date');
    }

    @isTest
    static void generateNextNowKeepsTodaysToDo() {
        Recurring_To_Do__c rule = new Recurring_To_Do__c(Name = 'Water plants', Type__c = 'Personal', Frequency__c = 'Daily',
            Repeat_Every__c = 1, Start_Date__c = Date.today(), Is_Active__c = true, Mark_Previous_Missed__c = true);
        insert rule;
        RecurringToDoService.generateDue(Date.today());
        To_Do__c todays = [SELECT Id FROM To_Do__c WHERE Recurring_To_Do__c = :rule.Id];

        Test.startTest();
        RecordActionController.run(rule.Id, 'recurring.generate', null);
        Test.stopTest();

        System.assertEquals(2, [SELECT COUNT() FROM To_Do__c WHERE Recurring_To_Do__c = :rule.Id]);
        System.assertNotEquals(ToDoConstants.STATUS_MISSED, [SELECT Status__c FROM To_Do__c WHERE Id = :todays.Id].Status__c);
    }

    @isTest
    static void openBillButtonOpensTheBill() {
        Recurring_Bill__c rent = bill('Rent', Date.today());
        RecurringBillService.processDue(Date.today());
        To_Do__c pay = [SELECT Id FROM To_Do__c WHERE Recurring_Bill__c = :rent.Id];

        RecordActionController.Result opened = RecordActionController.run(pay.Id, 'todo.openBill', null);
        RecordActionController.Result paid = RecordActionController.run(pay.Id, 'todo.complete', null);

        System.assertEquals(rent.Id, opened.openRecordId);
        System.assert(paid.message.startsWith('Paid.'), paid.message);
        System.assertEquals(1, [SELECT COUNT() FROM Expense__c WHERE Recurring_Bill__c = :rent.Id]);
    }

    @isTest
    static void pastSnapshotUsesBillStateAtWeekEnd() {
        Date ws = WeeklySnapshotService.weekStartFor(Date.today()).addDays(-14);
        Date we = ws.addDays(6);
        Recurring_Bill__c rent = bill('Rent', we);
        RecurringBillService.markPaid(rent.Id, we.addDays(2));

        Test.startTest();
        Weekly_Snapshot__c snapshot = WeeklySnapshotService.build(ws);
        Test.stopTest();

        Weekly_Snapshot__c saved = [SELECT Bills_Overdue__c, Bills_Due_Next_Week__c FROM Weekly_Snapshot__c WHERE Id = :snapshot.Id];
        System.assertEquals(1, saved.Bills_Overdue__c, 'Due on Saturday and paid only after the week ended');
        System.assertEquals(0, saved.Bills_Due_Next_Week__c);
    }
}