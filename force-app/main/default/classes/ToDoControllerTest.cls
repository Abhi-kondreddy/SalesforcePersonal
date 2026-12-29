/**
 * Covers the home snapshot, master list, graduation, and daily progress logging.
 */
@isTest
private class ToDoControllerTest {
    @TestSetup
    static void setupAccess() {
        ToDoTestDataFactory.grantAccess();
    }

    @isTest
    static void snapshotCreatesFitnessAndTracksPriority() {
        ToDoTestDataFactory.createGoal('Weight Loss', 2000);
        To_Do__c backlog = ToDoTestDataFactory.createManual('Read a chapter', 'Work', 'Learning', true);

        Test.startTest();
        ToDoController.graduateToPriority(backlog.Id);
        ToDoController.HomeSnapshot snapshot = ToDoController.getHomeSnapshot(Date.today());
        Test.stopTest();

        System.assertEquals(4, snapshot.fitnessTotalCount, 'The home page should create the four daily fitness to-dos');
        System.assertEquals(0, snapshot.fitnessCompletedCount, 'Today is not scored until the nightly job');
        System.assertEquals(1, snapshot.priorityCount);
        System.assertEquals(1, snapshot.needsUpdateCount);
        System.assertEquals(true, snapshot.priorityItems[0].needsUpdate);
        System.assertEquals('Cardio', snapshot.fitnessItems[0].subType);
        System.assertEquals(30, snapshot.fitnessItems[0].targetValue);
        System.assertEquals(4, [SELECT COUNT() FROM To_Do__c WHERE Source__c = :ToDoConstants.SOURCE_DAILY_FITNESS AND To_Do_Date__c = :Date.today()]);

        ToDoController.getHomeSnapshot(Date.today());
        System.assertEquals(4, [SELECT COUNT() FROM To_Do__c WHERE Source__c = :ToDoConstants.SOURCE_DAILY_FITNESS AND To_Do_Date__c = :Date.today()],
            'Opening the home page again should not duplicate the daily items');
    }

    @isTest
    static void masterListFiltersAndEdits() {
        ToDoTestDataFactory.createManual('Learn SOQL', 'Work', 'Learning', true);
        To_Do__c travel = ToDoTestDataFactory.createManual('Book flights', 'Travel', 'Booking', false);
        travel.Priority_Start_Date__c = Date.today().addDays(5);
        insert travel;

        List<ToDoController.ToDoCard> workItems = ToDoController.getMasterList('soql', 'Work', null);
        System.assertEquals(1, workItems.size());
        System.assertEquals('Learn SOQL', workItems[0].name);

        ToDoController.ToDoInput editInput = new ToDoController.ToDoInput();
        editInput.recordId = workItems[0].recordId;
        editInput.name = 'Learn SOQL well';
        editInput.type = 'Work';
        editInput.subType = 'Learning';
        editInput.status = ToDoConstants.STATUS_PLANNED;
        editInput.description = 'Indexes';
        ToDoController.updateToDo(editInput);

        To_Do__c updated = [SELECT Name, Status__c, Description__c FROM To_Do__c WHERE Id = :workItems[0].recordId];
        System.assertEquals('Learn SOQL well', updated.Name);
        System.assertEquals(ToDoConstants.STATUS_PLANNED, updated.Status__c);
        System.assertEquals('Indexes', updated.Description__c);
    }

    @isTest
    static void travelRequiresDateUnlessPriority() {
        ToDoController.ToDoInput missingDate = new ToDoController.ToDoInput();
        missingDate.name = 'Pack bag';
        missingDate.type = 'Travel';
        missingDate.subType = 'Packing';
        try {
            ToDoController.createToDo(missingDate);
            System.assert(false, 'A travel to-do without a priority date should be rejected');
        } catch (AuraHandledException ex) {
            System.assert(ex.getMessage().contains('Priority Start Date'), ex.getMessage());
        }

        ToDoController.ToDoInput moveNow = new ToDoController.ToDoInput();
        moveNow.name = 'Pack bag';
        moveNow.type = 'Travel';
        moveNow.subType = 'Packing';
        moveNow.moveToPriority = true;
        Id todoId = ToDoController.createToDo(moveNow);
        To_Do__c created = [SELECT Is_Priority__c, Status__c, Priority_Since__c FROM To_Do__c WHERE Id = :todoId];
        System.assertEquals(true, created.Is_Priority__c);
        System.assertEquals(ToDoConstants.STATUS_PRIORITIZED, created.Status__c);
        System.assertEquals(Date.today(), created.Priority_Since__c);
    }

    @isTest
    static void progressMovesToInProgressAndCanComplete() {
        To_Do__c todo = ToDoTestDataFactory.createPriority('Ship the change', Date.today());
        Id progressId = ToDoController.logProgress(todo.Id, 40, 'Drafted the plan', 25, false, Date.today(), 'In Progress', 'Working through step 1');
        To_Do__c inProgress = [SELECT Status__c, Last_Progress_Date__c FROM To_Do__c WHERE Id = :todo.Id];
        System.assertEquals(ToDoConstants.STATUS_IN_PROGRESS, inProgress.Status__c);
        System.assertEquals(Date.today(), inProgress.Last_Progress_Date__c);

        ToDoController.logProgress(todo.Id, 100, 'Done', 10, false, Date.today(), 'Completed', 'Finished all steps');
        To_Do__c completed = [SELECT Status__c, Completed_Date__c FROM To_Do__c WHERE Id = :todo.Id];
        System.assertEquals(ToDoConstants.STATUS_COMPLETED, completed.Status__c);
        System.assertEquals(Date.today(), completed.Completed_Date__c);
        System.assertEquals(1, [SELECT COUNT() FROM To_Do_Progress__c WHERE To_Do__c = :todo.Id], 'The same day should update one progress row');

        List<To_Do_Progress__c> history = ToDoController.getProgressHistory(todo.Id);
        System.assertEquals(1, history.size());
        System.assertEquals(progressId, history[0].Id);
        System.assertEquals(100, history[0].Progress_Percent__c);
        System.assertEquals('Completed', history[0].Status__c);
        System.assertEquals('Finished all steps', history[0].Reason__c);

        ToDoController.HomeSnapshot snapshot = ToDoController.getHomeSnapshot(Date.today());
        System.assertEquals(0, snapshot.priorityCount, 'Completed items leave the priority list');
    }

    @isTest
    static void markCompleteBelowOneHundredAndReopenLock() {
        To_Do__c todo = ToDoTestDataFactory.createPriority('Close the loop', Date.today());
        ToDoController.logProgress(todo.Id, 25, 'Enough for today', 5, true, Date.today(), 'Completed', 'Done early');
        To_Do__c completed = [SELECT Status__c FROM To_Do__c WHERE Id = :todo.Id];
        System.assertEquals(ToDoConstants.STATUS_COMPLETED, completed.Status__c);

        ToDoController.ToDoInput locked = new ToDoController.ToDoInput();
        locked.recordId = todo.Id;
        locked.name = 'Renamed while closed';
        locked.type = 'Work';
        locked.subType = 'Learning';
        locked.status = ToDoConstants.STATUS_COMPLETED;
        try {
            ToDoController.updateToDo(locked);
            System.assert(false, 'A completed to-do should not be renamed until the status changes');
        } catch (AuraHandledException ex) {
            System.assert(ex.getMessage().contains('completed'), ex.getMessage());
            System.assert(!ex.getMessage().contains('FIELD_CUSTOM_VALIDATION_EXCEPTION'), 'The raw DML prefix should not reach the user: ' + ex.getMessage());
        }

        ToDoController.ToDoInput reopened = new ToDoController.ToDoInput();
        reopened.recordId = todo.Id;
        reopened.name = 'Close the loop';
        reopened.type = 'Work';
        reopened.subType = 'Learning';
        reopened.status = ToDoConstants.STATUS_IN_PROGRESS;
        ToDoController.updateToDo(reopened);
        To_Do__c afterReopen = [SELECT Status__c, Completed_Date__c FROM To_Do__c WHERE Id = :todo.Id];
        System.assertEquals(ToDoConstants.STATUS_IN_PROGRESS, afterReopen.Status__c);
        System.assertEquals(null, afterReopen.Completed_Date__c);
    }

    @isTest
    static void abandonedItemReturnsToProgressAndCancel() {
        To_Do__c todo = ToDoTestDataFactory.createPriority('Came back', Date.today().addDays(-2));
        todo.Status__c = ToDoConstants.STATUS_ABANDONED;
        todo.Abandoned_Days__c = 1;
        update todo;

        ToDoController.logProgress(todo.Id, 10, 'Picked it back up', null, false, Date.today(), 'In Progress', null);
        To_Do__c resumed = [SELECT Status__c, Abandoned_Days__c FROM To_Do__c WHERE Id = :todo.Id];
        System.assertEquals(ToDoConstants.STATUS_IN_PROGRESS, resumed.Status__c);
        System.assertEquals(1, resumed.Abandoned_Days__c, 'A new update clears the abandoned status and keeps the day count');

        ToDoController.cancelToDo(todo.Id);
        System.assertEquals(ToDoConstants.STATUS_CANCELLED, [SELECT Status__c FROM To_Do__c WHERE Id = :todo.Id].Status__c);

        try {
            ToDoController.logProgress(todo.Id, 10, 'Too late', null, false, Date.today(), 'In Progress', null);
            System.assert(false, 'Cancelled to-dos should not accept progress');
        } catch (AuraHandledException ex) {
            System.assert(ex.getMessage().contains('Cancelled'), ex.getMessage());
        }
    }

    @isTest
    static void dailyMissedAndOnHoldStatusesUpdateParentAndRejectFutureDate() {
        To_Do__c todo = ToDoTestDataFactory.createPriority('Daily tracking', Date.today().addDays(-2));
        ToDoController.logProgress(todo.Id, 0, null, null, false, Date.today().addDays(-1), 'Missed', 'Travel day');
        System.assertEquals(ToDoConstants.STATUS_MISSED, [SELECT Status__c FROM To_Do__c WHERE Id = :todo.Id].Status__c);

        ToDoController.logProgress(todo.Id, 20, null, null, false, Date.today(), 'On Hold', 'Waiting on review');
        System.assertEquals(ToDoConstants.STATUS_ON_HOLD, [SELECT Status__c FROM To_Do__c WHERE Id = :todo.Id].Status__c);

        List<To_Do_Progress__c> history = ToDoController.getProgressHistory(todo.Id);
        System.assertEquals(2, history.size());
        System.assertEquals('On Hold', history[0].Status__c);
        System.assertEquals('Waiting on review', history[0].Reason__c);
        System.assertEquals('Missed', history[1].Status__c);
        System.assertEquals('Travel day', history[1].Reason__c);

        try {
            ToDoController.logProgress(todo.Id, 10, 'Tomorrow', null, false, Date.today().addDays(1), 'In Progress', null);
            System.assert(false, 'Progress for a future date should be rejected');
        } catch (AuraHandledException ex) {
            System.assert(ex.getMessage().contains('future'), ex.getMessage());
        }
    }

    @isTest
    static void rejectsBlankAndOutOfRangeProgress() {
        try {
            ToDoController.createToDo(null);
            System.assert(false, 'A blank to-do should be rejected');
        } catch (AuraHandledException ex) {
            System.assert(ex.getMessage().contains('Title'), ex.getMessage());
        }

        To_Do__c todo = ToDoTestDataFactory.createPriority('Bounds', Date.today());
        try {
            ToDoController.logProgress(todo.Id, 140, 'Too high', -1, false, Date.today(), 'In Progress', null);
            System.assert(false, 'Percent above 100 should be rejected');
        } catch (AuraHandledException ex) {
            System.assert(ex.getMessage().contains('between 0 and 100'), ex.getMessage());
        }
    }
}