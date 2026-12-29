/**
 * Covers recurring to-do scheduling, generation, duplicate protection, and the previous-occurrence cleanup.
 */
@isTest
private class RecurringToDoServiceTest {
    @TestSetup
    static void setupAccess() {
        ToDoTestDataFactory.grantAccess();
    }

    private static Recurring_To_Do__c rule(String frequency, Date startDate) {
        return new Recurring_To_Do__c(
            Name = 'Rule',
            Type__c = 'Personal',
            Frequency__c = frequency,
            Repeat_Every__c = 1,
            Start_Date__c = startDate,
            Is_Active__c = true
        );
    }

    @isTest
    static void dailyRespectsInterval() {
        Recurring_To_Do__c r = rule('Daily', Date.newInstance(2026, 1, 1));
        r.Repeat_Every__c = 3;
        System.assert(RecurringToDoService.occursOn(r, Date.newInstance(2026, 1, 1)));
        System.assert(!RecurringToDoService.occursOn(r, Date.newInstance(2026, 1, 2)));
        System.assert(RecurringToDoService.occursOn(r, Date.newInstance(2026, 1, 4)));
        System.assertEquals(Date.newInstance(2026, 1, 7), RecurringToDoService.nextOccurrence(r, Date.newInstance(2026, 1, 5)));
        System.assertEquals('Every 3 days', RecurringToDoService.summarize(r));
    }

    @isTest
    static void weeklyUsesChosenDaysAndInterval() {
        Recurring_To_Do__c r = rule('Weekly', Date.newInstance(2026, 1, 5));
        r.Days_Of_Week__c = 'Monday;Thursday';
        r.Repeat_Every__c = 2;
        System.assertEquals('Monday', RecurringToDoService.weekdayName(Date.newInstance(2026, 1, 5)));
        System.assert(RecurringToDoService.occursOn(r, Date.newInstance(2026, 1, 8)), 'Thursday of the first week');
        System.assert(!RecurringToDoService.occursOn(r, Date.newInstance(2026, 1, 12)), 'Skipped week');
        System.assert(RecurringToDoService.occursOn(r, Date.newInstance(2026, 1, 19)), 'Monday two weeks later');
        System.assertEquals(Date.newInstance(2026, 1, 19), RecurringToDoService.nextOccurrence(r, Date.newInstance(2026, 1, 9)));
        System.assertEquals('Every 2 weeks on Mon, Thu', RecurringToDoService.summarize(r));
    }

    @isTest
    static void monthlyFallsBackToLastDay() {
        Recurring_To_Do__c r = rule('Monthly', Date.newInstance(2026, 1, 31));
        r.Day_Of_Month__c = 31;
        System.assertEquals(Date.newInstance(2026, 2, 28), RecurringToDoService.nextOccurrence(r, Date.newInstance(2026, 2, 1)));
        System.assert(RecurringToDoService.occursOn(r, Date.newInstance(2026, 4, 30)));
        r.Repeat_Every__c = 3;
        System.assertEquals(Date.newInstance(2026, 4, 30), RecurringToDoService.nextOccurrence(r, Date.newInstance(2026, 2, 1)));
        System.assertEquals('Every 3 months on the last day', RecurringToDoService.summarize(r));
    }

    @isTest
    static void endDateStopsTheRule() {
        Recurring_To_Do__c r = rule('Daily', Date.newInstance(2026, 1, 1));
        r.End_Date__c = Date.newInstance(2026, 1, 10);
        System.assertEquals(null, RecurringToDoService.nextOccurrence(r, Date.newInstance(2026, 1, 11)));
    }

    @isTest
    static void savingARuleDueTodayCreatesOneLinkedToDo() {
        Date today = Date.today();
        Recurring_To_Do__c r = rule('Daily', today);
        r.Add_To_Priority__c = true;
        r.Priority_Level__c = 'High';

        Test.startTest();
        insert r;
        RecurringToDoService.generateDue(today);
        update r;
        Test.stopTest();

        List<To_Do__c> rows = [
            SELECT Recurring_To_Do__c, Source__c, Due_Date__c, Is_Priority__c, Status__c, Priority_Level__c
            FROM To_Do__c
            WHERE Recurring_To_Do__c = :r.Id
        ];
        System.assertEquals(1, rows.size(), 'Running again on the same day must not duplicate the to-do');
        System.assertEquals(ToDoConstants.SOURCE_RECURRING, rows[0].Source__c);
        System.assertEquals(today, rows[0].Due_Date__c);
        System.assertEquals(true, rows[0].Is_Priority__c);
        System.assertEquals(ToDoConstants.STATUS_PRIORITIZED, rows[0].Status__c);

        Recurring_To_Do__c saved = [SELECT Last_Generated_Date__c, Next_Occurrence_Date__c, Schedule_Summary__c FROM Recurring_To_Do__c WHERE Id = :r.Id];
        System.assertEquals(today, saved.Last_Generated_Date__c);
        System.assertEquals(today.addDays(1), saved.Next_Occurrence_Date__c);
        System.assertEquals('Daily', saved.Schedule_Summary__c);
    }

    @isTest
    static void nextRunMarksPreviousMissedAndSkipsInactive() {
        Date today = Date.today();
        Recurring_To_Do__c active = rule('Daily', today);
        active.Mark_Previous_Missed__c = true;
        Recurring_To_Do__c paused = rule('Daily', today);
        paused.Is_Active__c = false;
        insert new List<Recurring_To_Do__c>{ active, paused };

        Test.startTest();
        Integer created = RecurringToDoService.generateDue(today.addDays(1));
        Test.stopTest();

        System.assertEquals(1, created);
        System.assertEquals(0, [SELECT COUNT() FROM To_Do__c WHERE Recurring_To_Do__c = :paused.Id]);
        Map<Date, To_Do__c> byDate = new Map<Date, To_Do__c>();
        for (To_Do__c row : [SELECT Due_Date__c, Status__c FROM To_Do__c WHERE Recurring_To_Do__c = :active.Id]) {
            byDate.put(row.Due_Date__c, row);
        }
        System.assertEquals(ToDoConstants.STATUS_MISSED, byDate.get(today).Status__c);
        System.assertEquals(ToDoConstants.STATUS_NEW, byDate.get(today.addDays(1)).Status__c);
    }

    @isTest
    static void weeklyRuleDefaultsToStartWeekday() {
        Date startDate = Date.today().addDays(3);
        Recurring_To_Do__c r = rule('Weekly', startDate);
        insert r;
        Recurring_To_Do__c saved = [SELECT Days_Of_Week__c, Next_Occurrence_Date__c FROM Recurring_To_Do__c WHERE Id = :r.Id];
        System.assertEquals(RecurringToDoService.weekdayName(startDate), saved.Days_Of_Week__c);
        System.assertEquals(startDate, saved.Next_Occurrence_Date__c);
        System.assertEquals(0, [SELECT COUNT() FROM To_Do__c WHERE Recurring_To_Do__c = :r.Id]);
    }
}