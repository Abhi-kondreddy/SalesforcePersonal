/**
 * Covers weekly snapshot totals, scores, chart data, rebuilds, the Sunday hook, backfill, and the controller.
 */
@isTest
private class WeeklySnapshotServiceTest {
    @TestSetup
    static void setupAccess() {
        ToDoTestDataFactory.grantAccess();
        ContentTestDataFactory.grantAccess();
    }

    private static Date lastWeekStart() {
        return WeeklySnapshotService.weekStartFor(Date.today()).addDays(-7);
    }

    private static Datetime at(Date day, Integer hour) {
        return Datetime.newInstance(day, Time.newInstance(hour, 0, 0, 0));
    }

    @isTest
    static void weekStartIsTheSundayOnOrBefore() {
        Date sunday = Date.newInstance(2026, 12, 20);
        System.assertEquals(sunday, WeeklySnapshotService.weekStartFor(sunday));
        System.assertEquals(sunday, WeeklySnapshotService.weekStartFor(Date.newInstance(2026, 12, 26)));
        System.assertEquals(Date.newInstance(2026, 12, 27), WeeklySnapshotService.weekStartFor(Date.newInstance(2026, 12, 28)));
    }

    @isTest
    static void buildsEveryAreaForTheWeek() {
        Date ws = lastWeekStart();
        Date monday = ws.addDays(1);

        Expense_Category__c category = TestDataFactory.createCategories(1, true)[0];
        TestDataFactory.createExpenses(category.Id, 2, 30, monday, true);
        TestDataFactory.createExpenses(category.Id, 1, 100, ws.addDays(3), true);
        TestDataFactory.createExpenses(category.Id, 1, 80, ws.addDays(-1), true);

        ToDoTestDataFactory.createGoal('Maintenance', 2000);
        ToDoTestDataFactory.logFood(monday, 2000, 160);
        ToDoTestDataFactory.logFood(ws.addDays(2), 1000, 40);
        insert new Cardio_Log__c(Log_Date__c = monday, Activity_Type__c = 'Running', Duration_Minutes__c = 40, Calories_Burned__c = 300);
        insert new Exercise_Log__c(Log_Date__c = monday, Focus_Group__c = 'Chest', Duration_Minutes__c = 25, Calories_Burned__c = 100);
        insert new List<Weight_Log__c>{
            new Weight_Log__c(Log_Date__c = monday, Weight__c = 80),
            new Weight_Log__c(Log_Date__c = ws.addDays(5), Weight__c = 79)
        };

        Social_Account__c account = ContentTestDataFactory.createAccount('Manual');
        Posted_Content__c post = new Posted_Content__c(
            Name = 'Week video',
            Title__c = 'Week video',
            Social_Account__c = account.Id,
            External_Post_Id__c = 'WEEKVID',
            Published_At__c = at(ws.addDays(2), 10),
            Availability__c = 'Live',
            Tracking_Status__c = 'Daily',
            Views__c = 500
        );
        Database.insert(post, AccessLevel.SYSTEM_MODE);
        Content_Comment__c comment = ContentTestDataFactory.createComment(post.Id, 'C1', 'Nice', false);
        comment.Published_At__c = at(ws.addDays(3), 9);
        Database.update(comment, AccessLevel.SYSTEM_MODE);
        Content_Idea__c idea = ContentTestDataFactory.createIdea('Week idea', 'Short');
        Test.setCreatedDate(idea.Id, at(monday, 8));

        To_Do__c done = ToDoTestDataFactory.createManual('Done task', 'Personal', 'Errand', false);
        done.Status__c = ToDoConstants.STATUS_COMPLETED;
        done.Completed_Date__c = monday;
        Database.insert(done, AccessLevel.SYSTEM_MODE);
        To_Do__c priority = ToDoTestDataFactory.createPriority('Ongoing', ws);
        insert new List<To_Do_Progress__c>{
            new To_Do_Progress__c(
                To_Do__c = priority.Id,
                Progress_Date__c = monday,
                Progress_Percent__c = 30,
                Time_Spent_Minutes__c = 30,
                Entry_Type__c = ToDoConstants.ENTRY_USER,
                Unique_Key__c = ToDoConstants.progressKey(priority.Id, monday),
                Details__c = 'Worked on it'
            ),
            new To_Do_Progress__c(
                To_Do__c = priority.Id,
                Progress_Date__c = ws.addDays(2),
                Status__c = ToDoConstants.STATUS_MISSED,
                Entry_Type__c = ToDoConstants.ENTRY_ABANDONED,
                Unique_Key__c = ToDoConstants.progressKey(priority.Id, ws.addDays(2)),
                Details__c = ToDoConstants.ABANDONED_DETAILS
            )
        };

        Test.startTest();
        Weekly_Snapshot__c snapshot = WeeklySnapshotService.build(monday);
        Test.stopTest();

        Weekly_Snapshot__c saved = [
            SELECT Name, Week_Start__c, Week_End__c, Total_Spent__c, Expense_Count__c, Largest_Expense__c,
                Weekly_Budget__c, Spend_Change_Percent__c, Top_Category__c, Expense_Score__c,
                Avg_Calories__c, Cardio_Minutes__c, Workout_Minutes__c, Workout_Sessions__c, Calories_Burned__c,
                Start_Weight__c, End_Weight__c, Weight_Change__c, Fitness_Days_On_Target__c, Fitness_Score__c,
                Videos_Posted__c, Posting_Goal__c, Comments_Received__c, Ideas_Created__c, Content_Score__c,
                ToDos_Completed__c, ToDos_Abandoned__c, Progress_Entries__c, Time_Spent_Minutes__c, ToDo_Score__c,
                Overall_Score__c, Chart_Data__c, Last_Calculated__c
            FROM Weekly_Snapshot__c
            WHERE Id = :snapshot.Id
        ];
        System.assertEquals(ws, saved.Week_Start__c);
        System.assertEquals(ws.addDays(6), saved.Week_End__c);
        System.assert(saved.Name.startsWith('Week of '));
        System.assertNotEquals(null, saved.Last_Calculated__c);

        System.assertEquals(160, saved.Total_Spent__c);
        System.assertEquals(3, saved.Expense_Count__c);
        System.assertEquals(100, saved.Largest_Expense__c);
        System.assertEquals(116.67, saved.Weekly_Budget__c);
        System.assertEquals(100, saved.Spend_Change_Percent__c, 'Spend doubled from 80 to 160');
        System.assertEquals(category.Name, saved.Top_Category__c);
        System.assertEquals(63, saved.Expense_Score__c, 'About 137% of budget scores 63');

        System.assertEquals(1500, saved.Avg_Calories__c);
        System.assertEquals(40, saved.Cardio_Minutes__c);
        System.assertEquals(25, saved.Workout_Minutes__c);
        System.assertEquals(2, saved.Workout_Sessions__c);
        System.assertEquals(400, saved.Calories_Burned__c);
        System.assertEquals(80, saved.Start_Weight__c);
        System.assertEquals(79, saved.End_Weight__c);
        System.assertEquals(-1, saved.Weight_Change__c);
        System.assertEquals(1, saved.Fitness_Days_On_Target__c);
        System.assertEquals(14, saved.Fitness_Score__c);

        System.assertEquals(1, saved.Videos_Posted__c);
        System.assertEquals(2, saved.Posting_Goal__c);
        System.assertEquals(1, saved.Comments_Received__c);
        System.assertEquals(1, saved.Ideas_Created__c);
        System.assertEquals(50, saved.Content_Score__c);

        System.assertEquals(1, saved.ToDos_Completed__c);
        System.assertEquals(1, saved.ToDos_Abandoned__c);
        System.assertEquals(1, saved.Progress_Entries__c);
        System.assertEquals(30, saved.Time_Spent_Minutes__c);
        System.assertEquals(50, saved.ToDo_Score__c);

        System.assertEquals(44, saved.Overall_Score__c, 'Average of 63, 14, 50, and 50');

        Map<String, Object> chart = (Map<String, Object>) JSON.deserializeUntyped(saved.Chart_Data__c);
        System.assertEquals(7, ((List<Object>) chart.get('days')).size());
        Map<String, Object> expenses = (Map<String, Object>) chart.get('expenses');
        System.assertEquals(60, (Decimal) ((List<Object>) expenses.get('daily'))[1]);
        Map<String, Object> fitness = (Map<String, Object>) chart.get('fitness');
        System.assertEquals(true, ((List<Object>) fitness.get('onTarget'))[1]);
        System.assertEquals(80, (Decimal) ((List<Object>) fitness.get('weight'))[1]);
        Map<String, Object> content = (Map<String, Object>) chart.get('content');
        System.assertEquals(1, ((List<Object>) content.get('posts')).size());
        Map<String, Object> todos = (Map<String, Object>) chart.get('todos');
        System.assertEquals(1, (Decimal) ((List<Object>) todos.get('abandoned'))[2]);
    }

    @isTest
    static void emptyWeekHasNoScoresAndRebuildsInPlace() {
        Date ws = lastWeekStart();
        WeeklySnapshotService.build(ws);
        WeeklySnapshotService.build(ws.addDays(4));

        List<Weekly_Snapshot__c> rows = [
            SELECT Total_Spent__c, Overall_Score__c, Expense_Score__c, Fitness_Score__c, Content_Score__c, ToDo_Score__c
            FROM Weekly_Snapshot__c
        ];
        System.assertEquals(1, rows.size(), 'Rebuilding the same week must update, not duplicate');
        System.assertEquals(0, rows[0].Total_Spent__c);
        System.assertEquals(null, rows[0].Overall_Score__c);
        System.assertEquals(null, rows[0].Fitness_Score__c);
        System.assertEquals(null, rows[0].Content_Score__c);
        System.assertEquals(null, rows[0].ToDo_Score__c);
    }

    @isTest
    static void travelCountsTripSpendAndNextTrip() {
        Date ws = lastWeekStart();
        Trip__c current = TripTestDataFactory.createTrip('Goa', ws.addDays(1), ws.addDays(3), 1000, true);
        TripTestDataFactory.createTrip('Manali', ws.addDays(10), ws.addDays(12), 2000, true);
        Trip_Expense__c spend = TripTestDataFactory.createTripExpense(current.Id, 75, 'Food', false);
        spend.Expense_Date__c = ws.addDays(2);
        insert spend;

        Test.startTest();
        Weekly_Snapshot__c snapshot = WeeklySnapshotService.build(ws);
        Test.stopTest();

        Weekly_Snapshot__c saved = [SELECT Trip_Spend__c, Trips_Active__c, Next_Trip__c FROM Weekly_Snapshot__c WHERE Id = :snapshot.Id];
        System.assertEquals(75, saved.Trip_Spend__c);
        System.assertEquals(1, saved.Trips_Active__c);
        System.assertEquals('Manali in 4 days', saved.Next_Trip__c);
    }

    @isTest
    static void moneyCountsIncomeBillsAndAccounts() {
        Date ws = lastWeekStart();
        Date we = ws.addDays(6);
        Expense_Category__c category = TestDataFactory.createCategories(1, true)[0];
        Deposited_Account__c hdfc = new Deposited_Account__c(Name = 'HDFC');
        insert hdfc;
        insert new Income__c(Name = 'Salary', Amount__c = 1000, Income_Date__c = ws.addDays(1), Deposited_Account__c = hdfc.Id);
        TestDataFactory.createExpenses(category.Id, 1, 100, ws.addDays(3), true);

        Recurring_Bill__c rent = new Recurring_Bill__c(Name = 'Rent', Amount__c = 300, Expense_Category__c = category.Id, Frequency__c = 'Monthly',
            Next_Due_Date__c = ws.addDays(2), Active__c = true, Paid_From_Account__c = hdfc.Id);
        Recurring_Bill__c phone = new Recurring_Bill__c(Name = 'Phone', Amount__c = 200, Expense_Category__c = category.Id, Frequency__c = 'Monthly',
            Next_Due_Date__c = we.addDays(3), Active__c = true);
        Recurring_Bill__c gym = new Recurring_Bill__c(Name = 'Gym', Amount__c = 50, Expense_Category__c = category.Id, Frequency__c = 'Monthly',
            Next_Due_Date__c = ws, Active__c = true);
        insert new List<Recurring_Bill__c>{ rent, phone, gym };
        RecurringBillService.markPaid(rent.Id, ws.addDays(2));

        Test.startTest();
        Weekly_Snapshot__c snapshot = WeeklySnapshotService.build(ws);
        Test.stopTest();

        Weekly_Snapshot__c saved = [
            SELECT Total_Spent__c, Income_Received__c, Net_Saved__c, Savings_Rate__c, Bills_Paid__c, Bills_Paid_Count__c,
                Bills_Overdue__c, Bills_Due_Next_Week__c, Chart_Data__c
            FROM Weekly_Snapshot__c WHERE Id = :snapshot.Id
        ];
        System.assertEquals(400, saved.Total_Spent__c);
        System.assertEquals(1000, saved.Income_Received__c);
        System.assertEquals(600, saved.Net_Saved__c);
        System.assertEquals(60, saved.Savings_Rate__c);
        System.assertEquals(300, saved.Bills_Paid__c);
        System.assertEquals(1, saved.Bills_Paid_Count__c);
        System.assertEquals(1, saved.Bills_Overdue__c, 'Gym was due at the start of the week and never paid');
        System.assertEquals(200, saved.Bills_Due_Next_Week__c);

        Map<String, Object> money = (Map<String, Object>) ((Map<String, Object>) JSON.deserializeUntyped(saved.Chart_Data__c)).get('money');
        List<Object> spend = (List<Object>) money.get('spendByAccount');
        System.assertEquals('HDFC', ((Map<String, Object>) spend[0]).get('label'));
        System.assertEquals('No account set', ((Map<String, Object>) spend[1]).get('label'));
        System.assertEquals(1, ((List<Object>) money.get('incomeByAccount')).size());
        System.assertEquals('Phone', ((Map<String, Object>) ((List<Object>) money.get('billsDueNext'))[0]).get('name'));
    }

    @isTest
    static void sundayHookBuildsLastWeekOnly() {
        Date sunday = WeeklySnapshotService.weekStartFor(Date.today());
        System.assertEquals(false, WeeklySnapshotQueueable.startIfSunday(sunday.addDays(1)));
        System.assertEquals(0, [SELECT COUNT() FROM Weekly_Snapshot__c]);

        System.assertEquals(true, WeeklySnapshotQueueable.startIfSunday(sunday));
        Weekly_Snapshot__c saved = [SELECT Week_Start__c FROM Weekly_Snapshot__c];
        System.assertEquals(sunday.addDays(-7), saved.Week_Start__c);
    }

    @isTest
    static void backfillBuildsPastWeeks() {
        Test.startTest();
        WeeklySnapshotService.backfill(1);
        Test.stopTest();

        Date current = WeeklySnapshotService.weekStartFor(Date.today());
        Weekly_Snapshot__c saved = [SELECT Week_Start__c FROM Weekly_Snapshot__c];
        System.assertEquals(current.addDays(-7), saved.Week_Start__c);
    }

    @isTest
    static void controllerReturnsPreviousWeekAndRecalculates() {
        Date ws = lastWeekStart();
        WeeklySnapshotService.build(ws.addDays(-7));
        Weekly_Snapshot__c snapshot = WeeklySnapshotService.build(ws);
        Expense_Category__c category = TestDataFactory.createCategories(1, true)[0];
        TestDataFactory.createExpenses(category.Id, 1, 42, ws.addDays(1), true);

        Test.startTest();
        WeeklySnapshotController.SnapshotView before = WeeklySnapshotController.getSnapshotView(snapshot.Id);
        WeeklySnapshotController.recalculate(snapshot.Id);
        WeeklySnapshotController.SnapshotView after = WeeklySnapshotController.getSnapshotView(snapshot.Id);
        Test.stopTest();

        System.assertNotEquals(null, before.previous, 'The previous week should be returned for comparison');
        System.assertEquals(ws.addDays(-7), before.previous.Week_Start__c);
        System.assertEquals(0, before.current.Total_Spent__c);
        System.assertEquals(42, after.current.Total_Spent__c);
        System.assertNotEquals(null, after.chartData);

        try {
            WeeklySnapshotController.getSnapshotView(null);
            System.assert(false, 'A missing record should throw');
        } catch (AuraHandledException ex) {
            System.assert(ex.getMessage().contains('Choose a weekly snapshot'));
        }
    }

    @isTest
    static void currentWeekIsScoredLiveWithoutSaving() {
        Weekly_Snapshot__c last = WeeklySnapshotService.build(lastWeekStart());
        update new Weekly_Snapshot__c(Id = last.Id, Next_Week_Focus__c = 'Sleep by 11', Overall_Score__c = 60);
        String currentKey = WeeklySnapshotService.weekKey(WeeklySnapshotService.weekStartFor(Date.today()));

        Test.startTest();
        WeeklySnapshotController.CurrentWeekView view = WeeklySnapshotController.getCurrentWeek(Date.today());
        Weekly_Snapshot__c rebuilt = WeeklySnapshotService.build(lastWeekStart());
        Test.stopTest();

        System.assertEquals(WeeklySnapshotService.weekStartFor(Date.today()), view.current.Week_Start__c);
        System.assert(view.daysLeft >= 0 && view.daysLeft <= 6, view.daysLeft);
        System.assertEquals(last.Id, view.lastWeekId);
        System.assertEquals(60, view.lastWeekScore);
        System.assertEquals('Sleep by 11', view.lastWeekFocus);
        System.assertEquals(true, view.lastWeekReflected);
        System.assertEquals(0, [SELECT COUNT() FROM Weekly_Snapshot__c WHERE Week_Key__c = :currentKey], 'The live score is not saved');
        System.assertEquals(
            'Sleep by 11',
            [SELECT Next_Week_Focus__c FROM Weekly_Snapshot__c WHERE Id = :rebuilt.Id].Next_Week_Focus__c,
            'Recalculating keeps the reflection'
        );
    }
}