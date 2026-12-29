/**
 * Covers budget alerts, the evening priority nudge, the weekly snapshot notice, and sync failure alerts.
 */
@isTest
private class ReminderAlertsTest {
    @TestSetup
    static void setupAccess() {
        ToDoTestDataFactory.grantAccess();
        ContentTestDataFactory.grantAccess();
    }

    @isTest
    static void budgetAlertsFireOncePerThresholdCrossed() {
        Expense_Category__c category = new Expense_Category__c(Name = 'Food', Monthly_Budget__c = 1000);

        ExpenseCategoryRollupService.alertOnBudgetCrossing(category, 700, 850);
        ExpenseCategoryRollupService.alertOnBudgetCrossing(category, 850, 900);
        ExpenseCategoryRollupService.alertOnBudgetCrossing(category, 900, 1050);
        ExpenseCategoryRollupService.alertOnBudgetCrossing(category, 500, 1200);
        ExpenseCategoryRollupService.alertOnBudgetCrossing(category, 1200, 300);

        System.assertEquals(
            new List<String>{ 'Food has used 80% of its budget', 'Food is over budget', 'Food is over budget' },
            TrackerNotificationService.sentTitles
        );
    }

    @isTest
    static void expenseCrossingBudgetSendsAlert() {
        Expense_Category__c category = TestDataFactory.createCategories(1, true)[0];
        category.Monthly_Budget__c = 1000;
        update category;

        Test.startTest();
        insert new Expense__c(Expense_Category__c = category.Id, Amount__c = 900, Expense_Date__c = Date.today());
        Test.stopTest();

        System.assertEquals(1, TrackerNotificationService.sentTitles.size(), TrackerNotificationService.sentTitles);
        System.assert(TrackerNotificationService.sentTitles[0].endsWith('80% of its budget'));
    }

    @isTest
    static void eveningNudgeListsUntouchedPriorities() {
        Date today = Date.today();
        To_Do__c untouched = ToDoTestDataFactory.createPriority('Write the report', today.addDays(-2));
        To_Do__c done = ToDoTestDataFactory.createPriority('Call the bank', today.addDays(-2));
        done.Last_Progress_Date__c = today;
        update done;

        Test.startTest();
        Boolean sent = EveningNudgeSchedulable.sendNudge(today);
        Test.stopTest();

        System.assert(sent);
        System.assertEquals(new List<String>{ '1 priority untouched today' }, TrackerNotificationService.sentTitles);
        System.assertNotEquals(null, untouched.Id);
    }

    @isTest
    static void eveningNudgeStaysQuietWhenNothingIsOpen() {
        System.assertEquals(false, EveningNudgeSchedulable.sendNudge(Date.today()));
        System.assert(TrackerNotificationService.sentTitles.isEmpty());
    }

    @isTest
    static void eveningNudgeCanBeScheduled() {
        Test.startTest();
        Id jobId = EveningNudgeSchedulable.scheduleEvening('Evening Nudge Test ' + Crypto.getRandomInteger());
        Test.stopTest();
        System.assertEquals(
            EveningNudgeSchedulable.EVENING_CRON,
            [SELECT CronExpression FROM CronTrigger WHERE Id = :jobId].CronExpression
        );
    }

    @isTest
    static void weeklySnapshotSendsReadyNotice() {
        Date sunday = WeeklySnapshotService.weekStartFor(Date.today());

        Test.startTest();
        WeeklySnapshotQueueable.startIfSunday(sunday);
        Test.stopTest();

        System.assertEquals(new List<String>{ 'Your weekly snapshot is ready' }, TrackerNotificationService.sentTitles);
    }

    @isTest
    static void failedSyncRunAlertsOnce() {
        Social_Account__c account = ContentTestDataFactory.createAccount('API');
        Social_Sync_Run__c run = ContentTestDataFactory.createRun(account.Id, 'Scanning');
        Integer before = SocialNotificationService.sentCount;

        Test.startTest();
        update new Social_Sync_Run__c(Id = run.Id, Status__c = SocialSyncRunService.STATUS_FAILED, Error_Message__c = 'Quota exceeded');
        update new Social_Sync_Run__c(Id = run.Id, Error_Message__c = 'Quota exceeded again');
        Test.stopTest();

        System.assertEquals(before + 1, SocialNotificationService.sentCount, 'Only the change into Failed alerts');
    }
}