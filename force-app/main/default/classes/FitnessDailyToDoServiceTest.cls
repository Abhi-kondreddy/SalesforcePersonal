/**
 * Covers daily fitness creation, log sync, and completed versus missed scoring.
 */
@isTest
private class FitnessDailyToDoServiceTest {
    @TestSetup
    static void setupAccess() {
        ToDoTestDataFactory.grantAccess();
    }

    @isTest
    static void weightLossScoresLoggedDay() {
        ToDoTestDataFactory.createGoal('Weight Loss', 2000);
        Date yesterday = Date.today().addDays(-1);
        ToDoTestDataFactory.logFood(yesterday, 1800, 92);
        insert new Cardio_Log__c(Log_Date__c = yesterday, Activity_Type__c = 'Running', Duration_Minutes__c = 10);
        insert new Exercise_Log__c(Log_Date__c = yesterday, Focus_Group__c = 'Full Body', Duration_Minutes__c = 20);

        Map<String, To_Do__c> bySubtype = bySubtype(yesterday);
        System.assertEquals(ToDoConstants.STATUS_COMPLETED, bySubtype.get('Calories').Status__c);
        System.assertEquals(ToDoConstants.STATUS_MISSED, bySubtype.get('Protein').Status__c);
        System.assertEquals(ToDoConstants.STATUS_MISSED, bySubtype.get('Cardio').Status__c);
        System.assertEquals(ToDoConstants.STATUS_COMPLETED, bySubtype.get('Exercise').Status__c);
        System.assertEquals(20, bySubtype.get('Exercise').Actual_Value__c);
    }

    @isTest
    static void bulkLogsAcrossManyPastDaysStayWithinLimits() {
        ToDoTestDataFactory.createGoal('Weight Loss', 2000);
        List<Cardio_Log__c> logs = new List<Cardio_Log__c>();
        for (Integer offset = 1; offset <= 150; offset++) {
            logs.add(new Cardio_Log__c(Log_Date__c = Date.today().addDays(-offset), Activity_Type__c = 'Running', Duration_Minutes__c = 45));
        }

        Test.startTest();
        insert logs;
        Test.stopTest();

        System.assertEquals(
            150,
            [SELECT COUNT() FROM To_Do__c WHERE Source__c = :ToDoConstants.SOURCE_DAILY_FITNESS AND Sub_Type__c = 'Cardio' AND Status__c = :ToDoConstants.STATUS_COMPLETED],
            'Every past day with enough cardio should be scored Completed in one transaction'
        );
    }

    @isTest
    static void calorieDirectionFollowsGoalType() {
        ToDoTestDataFactory.createGoal('Weight Gain', 2000);
        Date yesterday = Date.today().addDays(-1);
        ToDoTestDataFactory.logFood(yesterday, 1700, 150);
        To_Do__c shortDay = fitness(yesterday, 'Calories');
        System.assertEquals(ToDoConstants.STATUS_MISSED, shortDay.Status__c);

        Food_Log__c extra = [SELECT Id FROM Food_Log__c WHERE Log_Date__c = :yesterday LIMIT 1];
        extra.Calories__c = 1900;
        extra.Protein_g__c = 150;
        update extra;
        To_Do__c met = fitness(yesterday, 'Calories');
        System.assertEquals(ToDoConstants.STATUS_COMPLETED, met.Status__c, 'Weight gain is met once calories reach the low end of the target');
    }

    @isTest
    static void maintenanceUsesABandAroundTarget() {
        ToDoTestDataFactory.createGoal('Maintenance', 2000);
        Date yesterday = Date.today().addDays(-1);
        ToDoTestDataFactory.logFood(yesterday, 2300, 150);
        To_Do__c over = fitness(yesterday, 'Calories');
        System.assertEquals(ToDoConstants.STATUS_MISSED, over.Status__c);
    }

    @isTest
    static void missingTargetAndMissingLogsAreExplained() {
        Fitness_Goal__c goal = ToDoTestDataFactory.createGoal('Weight Loss', 2000);
        goal.Daily_Cardio_Minutes_Target__c = null;
        update goal;
        Date yesterday = Date.today().addDays(-1);

        Test.startTest();
        FitnessDailyToDoService.evaluateDay(yesterday);
        Test.stopTest();

        To_Do__c cardio = fitness(yesterday, 'Cardio');
        To_Do__c protein = fitness(yesterday, 'Protein');
        System.assertEquals(ToDoConstants.STATUS_MISSED, cardio.Status__c);
        System.assertEquals(ToDoConstants.STATUS_MISSED, protein.Status__c);
    }

    @isTest
    static void todayFollowsLogsAndDeleteClearsActual() {
        ToDoTestDataFactory.createGoal('Weight Loss', 2000);
        ToDoTestDataFactory.logFood(Date.today(), 500, 40);
        To_Do__c calories = fitness(Date.today(), 'Calories');
        System.assertEquals(500, calories.Actual_Value__c);
        System.assertEquals(ToDoConstants.STATUS_IN_PROGRESS, calories.Status__c);

        delete [SELECT Id FROM Food_Log__c WHERE Log_Date__c = :Date.today()];
        To_Do__c cleared = fitness(Date.today(), 'Calories');
        System.assertEquals(0, cleared.Actual_Value__c);
        System.assertEquals(ToDoConstants.STATUS_NEW, cleared.Status__c);

        Cardio_Log__c cardio = new Cardio_Log__c(Log_Date__c = Date.today(), Activity_Type__c = 'Running', Duration_Minutes__c = 30);
        insert cardio;
        System.assertEquals(ToDoConstants.STATUS_COMPLETED, fitness(Date.today(), 'Cardio').Status__c, 'Hitting today\'s cardio target marks it Completed immediately');

        delete cardio;
        System.assertEquals(ToDoConstants.STATUS_NEW, fitness(Date.today(), 'Cardio').Status__c, 'Deleting the cardio log reverts today\'s to-do back to New');
    }

    @isTest
    static void movingALogRescoresBothDays() {
        ToDoTestDataFactory.createGoal('Weight Loss', 2000);
        Food_Log__c log = new Food_Log__c(
            Log_Date__c = Date.today(),
            Meal_Type__c = 'Dinner',
            Quantity__c = 1,
            Calories__c = 2100,
            Protein_g__c = 160,
            Custom_Food_Name__c = 'Dinner'
        );
        insert log;
        log.Log_Date__c = Date.today().addDays(-1);
        update log;

        System.assertEquals(0, fitness(Date.today(), 'Calories').Actual_Value__c);
        To_Do__c yesterday = fitness(Date.today().addDays(-1), 'Calories');
        System.assertEquals(2100, yesterday.Actual_Value__c);
        System.assertEquals(ToDoConstants.STATUS_COMPLETED, yesterday.Status__c);
    }

    @isTest
    static void rolloverScoresEarlierDaysKeepsHistoryAndCreatesToday() {
        ToDoTestDataFactory.createGoal('Weight Loss', 2000);
        Date expiredDay = Date.today().addDays(-(FitnessDailyToDoService.HISTORY_DAYS + 5));
        FitnessDailyToDoService.ensureDailyItems(expiredDay);
        FitnessDailyToDoService.ensureDailyItems(Date.today().addDays(-2));
        FitnessDailyToDoService.ensureDailyItems(Date.today().addDays(-1));
        System.assertEquals(12, [SELECT COUNT() FROM To_Do__c WHERE Source__c = :ToDoConstants.SOURCE_DAILY_FITNESS]);

        Test.startTest();
        FitnessDailyToDoService.replaceDailyItems(Date.today());
        FitnessDailyToDoService.replaceDailyItems(Date.today());
        Test.stopTest();

        System.assertEquals(12, [SELECT COUNT() FROM To_Do__c WHERE Source__c = :ToDoConstants.SOURCE_DAILY_FITNESS],
            'Recent days stay as history, expired days are removed, today is created once');
        System.assertEquals(0, [SELECT COUNT() FROM To_Do__c WHERE Source__c = :ToDoConstants.SOURCE_DAILY_FITNESS AND To_Do_Date__c = :expiredDay]);
        System.assertEquals(4, [SELECT COUNT() FROM To_Do__c WHERE Source__c = :ToDoConstants.SOURCE_DAILY_FITNESS AND To_Do_Date__c = :Date.today()]);
        for (To_Do__c row : [
            SELECT Status__c FROM To_Do__c
            WHERE Source__c = :ToDoConstants.SOURCE_DAILY_FITNESS AND To_Do_Date__c < :Date.today()
        ]) {
            System.assert(
                row.Status__c == ToDoConstants.STATUS_COMPLETED || row.Status__c == ToDoConstants.STATUS_MISSED,
                'Past days are scored, got ' + row.Status__c
            );
        }
        System.assertEquals(ToDoConstants.STATUS_MISSED, fitness(Date.today().addDays(-1), 'Cardio').Status__c);
    }

    private static To_Do__c fitness(Date activityDate, String subtype) {
        return [
            SELECT Status__c, Actual_Value__c, Target_Value__c
            FROM To_Do__c
            WHERE To_Do_Date__c = :activityDate AND Sub_Type__c = :subtype
            LIMIT 1
        ];
    }

    private static Map<String, To_Do__c> bySubtype(Date activityDate) {
        Map<String, To_Do__c> bySubtype = new Map<String, To_Do__c>();
        for (To_Do__c row : [
            SELECT Sub_Type__c, Status__c, Actual_Value__c
            FROM To_Do__c
            WHERE To_Do_Date__c = :activityDate AND Source__c = :ToDoConstants.SOURCE_DAILY_FITNESS
        ]) {
            bySubtype.put(row.Sub_Type__c, row);
        }
        return bySubtype;
    }
}