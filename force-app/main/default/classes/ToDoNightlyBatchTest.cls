/**
 * Covers the nightly abandon batch, the daily setup job, and scheduling.
 */
@isTest
private class ToDoNightlyBatchTest {
    @TestSetup
    static void setupAccess() {
        ToDoTestDataFactory.grantAccess();
    }

    @isTest
    static void abandonsPriorityItemsWithoutProgress() {
        Date yesterday = Date.today().addDays(-1);
        To_Do__c missing = ToDoTestDataFactory.createPriority('No update', yesterday.addDays(-1));
        To_Do__c logged = ToDoTestDataFactory.createPriority('Updated', yesterday.addDays(-1));
        To_Do__c fresh = ToDoTestDataFactory.createPriority('Started today', Date.today());
        insert new To_Do_Progress__c(
            To_Do__c = logged.Id,
            Progress_Date__c = yesterday,
            Progress_Percent__c = 30,
            Entry_Type__c = ToDoConstants.ENTRY_USER,
            Unique_Key__c = ToDoConstants.progressKey(logged.Id, yesterday),
            Details__c = 'Worked on it'
        );

        FitnessDailyToDoService.ensureDailyItems(Date.today().addDays(-3));
        To_Do__c fitness = [SELECT Id FROM To_Do__c WHERE To_Do_Date__c = :Date.today().addDays(-3) LIMIT 1];
        fitness.Is_Priority__c = true;
        fitness.Priority_Since__c = Date.today().addDays(-3);
        update fitness;

        Test.startTest();
        Database.executeBatch(new ToDoNightlyBatch(), 50);
        Test.stopTest();

        Map<Id, To_Do__c> after = new Map<Id, To_Do__c>([
            SELECT Status__c, Abandoned_Days__c, Last_Progress_Date__c
            FROM To_Do__c
            WHERE Id IN :new Set<Id>{ missing.Id, logged.Id, fresh.Id, fitness.Id }
        ]);
        System.assertEquals(ToDoConstants.STATUS_ABANDONED, after.get(missing.Id).Status__c);
        System.assertEquals(1, after.get(missing.Id).Abandoned_Days__c);
        System.assertEquals(yesterday, after.get(missing.Id).Last_Progress_Date__c);
        System.assertEquals(ToDoConstants.STATUS_IN_PROGRESS, after.get(logged.Id).Status__c, 'A user update should keep the item off the abandoned list');
        System.assertEquals(ToDoConstants.STATUS_PRIORITIZED, after.get(fresh.Id).Status__c);
        System.assert(
            new Set<String>{ ToDoConstants.STATUS_COMPLETED, ToDoConstants.STATUS_MISSED }.contains(after.get(fitness.Id).Status__c),
            'The daily setup scores fitness to-dos from earlier days and keeps them as history'
        );

        To_Do_Progress__c abandoned = [
            SELECT Entry_Type__c, Details__c
            FROM To_Do_Progress__c
            WHERE To_Do__c = :missing.Id AND Progress_Date__c = :yesterday
        ];
        System.assertEquals(ToDoConstants.ENTRY_ABANDONED, abandoned.Entry_Type__c);
        System.assertEquals(ToDoConstants.ABANDONED_DETAILS, abandoned.Details__c);

        To_Do__c current = [SELECT Id, Status__c, Abandoned_Days__c FROM To_Do__c WHERE Id = :missing.Id];
        new ToDoNightlyBatch().execute(null, new List<To_Do__c>{ current });
        System.assertEquals(1, [SELECT Abandoned_Days__c FROM To_Do__c WHERE Id = :missing.Id].Abandoned_Days__c,
            'Running the job again for the same day should not add another abandoned day');
    }

    @isTest
    static void skipsRowsThatAlreadyHaveUserProgressInExecute() {
        Date yesterday = Date.today().addDays(-1);
        To_Do__c logged = ToDoTestDataFactory.createPriority('Already logged', yesterday);
        insert new To_Do_Progress__c(
            To_Do__c = logged.Id,
            Progress_Date__c = yesterday,
            Progress_Percent__c = 15,
            Entry_Type__c = ToDoConstants.ENTRY_USER,
            Unique_Key__c = ToDoConstants.progressKey(logged.Id, yesterday)
        );
        To_Do__c current = [SELECT Id, Status__c, Abandoned_Days__c FROM To_Do__c WHERE Id = :logged.Id];
        new ToDoNightlyBatch(yesterday).execute(null, new List<To_Do__c>{ current });
        System.assertEquals(ToDoConstants.STATUS_IN_PROGRESS, [SELECT Status__c FROM To_Do__c WHERE Id = :logged.Id].Status__c);
        System.assertEquals(1, [SELECT COUNT() FROM To_Do_Progress__c WHERE To_Do__c = :logged.Id]);
    }

    @isTest
    static void setupPromotesDueTravelAndLeavesFutureTravel() {
        Trip__c trip = TripTestDataFactory.createTrip('Lisbon', Date.today().addDays(10), Date.today().addDays(14), 1000, true);
        To_Do__c due = new To_Do__c(
            Name = 'Book hotel',
            Type__c = 'Travel',
            Sub_Type__c = 'Booking',
            Status__c = ToDoConstants.STATUS_NEW,
            Source__c = ToDoConstants.SOURCE_MANUAL,
            Priority_Start_Date__c = Date.today(),
            Trip__c = trip.Id
        );
        To_Do__c later = new To_Do__c(
            Name = 'Check in',
            Type__c = 'Travel',
            Sub_Type__c = 'Planning',
            Status__c = ToDoConstants.STATUS_NEW,
            Source__c = ToDoConstants.SOURCE_MANUAL,
            Priority_Start_Date__c = Date.today().addDays(4),
            Trip__c = trip.Id
        );
        insert new List<To_Do__c>{ due, later };

        Test.startTest();
        System.enqueueJob(new ToDoDailySetupQueueable());
        Test.stopTest();

        Map<Id, To_Do__c> after = new Map<Id, To_Do__c>([
            SELECT Is_Priority__c, Status__c, Source__c, Priority_Since__c
            FROM To_Do__c
            WHERE Id IN :new Set<Id>{ due.Id, later.Id }
        ]);
        System.assertEquals(true, after.get(due.Id).Is_Priority__c);
        System.assertEquals(ToDoConstants.STATUS_PRIORITIZED, after.get(due.Id).Status__c);
        System.assertEquals(ToDoConstants.SOURCE_TRAVEL_AUTO, after.get(due.Id).Source__c);
        System.assertEquals(Date.today(), after.get(due.Id).Priority_Since__c);
        System.assertEquals(false, after.get(later.Id).Is_Priority__c);
        System.assertEquals(4, [SELECT COUNT() FROM To_Do__c WHERE Source__c = :ToDoConstants.SOURCE_DAILY_FITNESS],
            'Setup should delete earlier days and create today');
        System.assertEquals(4, [SELECT COUNT() FROM To_Do__c WHERE Source__c = :ToDoConstants.SOURCE_DAILY_FITNESS AND To_Do_Date__c = :Date.today()]);
    }

    @isTest
    static void schedulableExecuteRunsBatch() {
        Test.startTest();
        new ToDoNightlySchedulable().execute(null);
        Test.stopTest();
        System.assertEquals(4, [SELECT COUNT() FROM To_Do__c WHERE Source__c = :ToDoConstants.SOURCE_DAILY_FITNESS AND To_Do_Date__c = :Date.today()]);
    }

    @isTest
    static void canScheduleNightly() {
        Id jobId = ToDoNightlySchedulable.scheduleNightly('ToDo Nightly Test ' + Crypto.getRandomInteger());
        System.assertNotEquals(null, jobId);
        CronTrigger job = [SELECT CronExpression FROM CronTrigger WHERE Id = :jobId];
        System.assertEquals(ToDoNightlySchedulable.NIGHTLY_CRON, job.CronExpression);
    }

    @isTest
    static void defaultScheduleUsesTheStandardJobName() {
        Boolean alreadyScheduled = ![SELECT Id FROM CronTrigger WHERE CronJobDetail.Name = :ToDoNightlySchedulable.DEFAULT_JOB_NAME].isEmpty();
        try {
            Id jobId = ToDoNightlySchedulable.scheduleNightly();
            System.assert(!alreadyScheduled, 'Scheduling should fail when the job already exists');
            System.assertEquals(ToDoNightlySchedulable.DEFAULT_JOB_NAME, [SELECT CronJobDetail.Name FROM CronTrigger WHERE Id = :jobId].CronJobDetail.Name);
        } catch (AsyncException ex) {
            System.assert(alreadyScheduled, 'Only an existing job should block scheduling: ' + ex.getMessage());
        }
    }
}