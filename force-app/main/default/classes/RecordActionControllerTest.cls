@isTest
private class RecordActionControllerTest {
    @isTest
    static void todoButtonsMoveThroughTheLifecycle() {
        ToDoTestDataFactory.grantAccess();
        To_Do__c row = ToDoTestDataFactory.createManual('Write blog post', 'Work', 'Project', true);

        Test.startTest();
        RecordActionController.run(row.Id, 'todo.priority', null);
        To_Do__c afterPriority = reload(row.Id);
        System.assertEquals(true, afterPriority.Is_Priority__c);
        System.assertEquals(ToDoConstants.STATUS_PRIORITIZED, afterPriority.Status__c);

        RecordActionController.run(row.Id, 'todo.unpriority', null);
        To_Do__c afterRemove = reload(row.Id);
        System.assertEquals(false, afterRemove.Is_Priority__c);
        System.assertEquals(ToDoConstants.STATUS_PLANNED, afterRemove.Status__c);
        System.assertEquals('This to-do is not on the priority list.', RecordActionController.run(row.Id, 'todo.unpriority', null).message);

        RecordActionController.run(row.Id, 'todo.snooze', null);
        System.assertEquals(Date.today().addDays(1), reload(row.Id).Due_Date__c);

        RecordActionController.run(row.Id, 'todo.start', null);
        System.assertEquals(ToDoConstants.STATUS_IN_PROGRESS, reload(row.Id).Status__c);

        RecordActionController.Result info = RecordActionController.run(row.Id, 'todo.progressInfo', null);
        System.assertEquals('Write blog post', info.name);
        System.assertEquals(null, info.percent);

        RecordActionController.run(row.Id, 'todo.complete', null);
        To_Do__c done = reload(row.Id);
        System.assertEquals(ToDoConstants.STATUS_COMPLETED, done.Status__c);
        System.assertEquals(Date.today(), done.Completed_Date__c);
        System.assertEquals('The to-do is already completed.', RecordActionController.run(row.Id, 'todo.complete', null).message);
        expectError(row.Id, 'todo.snooze', null, 'cannot be snoozed');
        Test.stopTest();
    }

    @isTest
    static void billPaySkipPauseResume() {
        Expense_Category__c category = TestDataFactory.createCategories(1, true)[0];
        Date due = Date.today();
        Recurring_Bill__c bill = new Recurring_Bill__c(
            Name = 'Rent', Amount__c = 500, Expense_Category__c = category.Id, Frequency__c = 'Monthly',
            Next_Due_Date__c = due, Active__c = true, Auto_Log__c = false
        );
        insert bill;

        Test.startTest();
        String paid = RecordActionController.run(bill.Id, 'bill.paid', null).message;
        System.assert(paid.startsWith('Paid'), paid);
        System.assertEquals(1, [SELECT COUNT() FROM Expense__c WHERE Recurring_Bill__c = :bill.Id]);
        System.assertEquals(due.addMonths(1), [SELECT Next_Due_Date__c FROM Recurring_Bill__c WHERE Id = :bill.Id].Next_Due_Date__c);

        insert new To_Do__c(Name = 'Pay Rent', Type__c = 'Personal', Status__c = 'New', Source__c = ToDoConstants.SOURCE_BILL,
            Due_Date__c = due.addMonths(1), Recurring_Bill__c = bill.Id);
        RecordActionController.run(bill.Id, 'bill.skip', null);
        System.assertEquals(ToDoConstants.STATUS_CANCELLED, [SELECT Status__c FROM To_Do__c WHERE Recurring_Bill__c = :bill.Id].Status__c);
        System.assertEquals(due.addMonths(2), [SELECT Next_Due_Date__c FROM Recurring_Bill__c WHERE Id = :bill.Id].Next_Due_Date__c);
        System.assertEquals(1, [SELECT COUNT() FROM Expense__c WHERE Recurring_Bill__c = :bill.Id], 'Skipping logs nothing');

        RecordActionController.run(bill.Id, 'bill.pause', null);
        System.assertEquals(false, [SELECT Active__c FROM Recurring_Bill__c WHERE Id = :bill.Id].Active__c);
        expectError(bill.Id, 'bill.paid', null, 'paused');
        RecordActionController.run(bill.Id, 'bill.resume', null);

        Deposited_Account__c account = new Deposited_Account__c(Name = 'HDFC');
        insert account;
        RecordActionController.run(account.Id, 'deposit.deactivate', null);
        System.assertEquals(false, [SELECT Active__c FROM Deposited_Account__c WHERE Id = :account.Id].Active__c);
        RecordActionController.run(account.Id, 'deposit.activate', null);
        System.assertEquals(true, [SELECT Active__c FROM Deposited_Account__c WHERE Id = :account.Id].Active__c);
        Test.stopTest();
        System.assertEquals(true, [SELECT Active__c FROM Recurring_Bill__c WHERE Id = :bill.Id].Active__c);
    }

    @isTest
    static void todoCancelAndRecurringRule() {
        ToDoTestDataFactory.grantAccess();
        Recurring_To_Do__c rule = new Recurring_To_Do__c(Name = 'Water plants', Type__c = 'Personal', Frequency__c = 'Daily', Start_Date__c = Date.today(), Is_Active__c = true);
        Database.insert(rule, AccessLevel.SYSTEM_MODE);
        To_Do__c generated = [SELECT Id FROM To_Do__c WHERE Recurring_To_Do__c = :rule.Id WITH SYSTEM_MODE LIMIT 1];

        Test.startTest();
        System.assertEquals(rule.Id, RecordActionController.run(generated.Id, 'todo.openRule', null).openRecordId);
        RecordActionController.run(rule.Id, 'recurring.generate', null);
        System.assertEquals(2, [SELECT COUNT() FROM To_Do__c WHERE Recurring_To_Do__c = :rule.Id WITH SYSTEM_MODE]);

        RecordActionController.run(rule.Id, 'recurring.pause', null);
        System.assertEquals(false, [SELECT Is_Active__c FROM Recurring_To_Do__c WHERE Id = :rule.Id WITH SYSTEM_MODE].Is_Active__c);
        expectError(rule.Id, 'recurring.generate', null, 'paused');
        RecordActionController.run(rule.Id, 'recurring.resume', null);
        System.assertEquals(true, [SELECT Is_Active__c FROM Recurring_To_Do__c WHERE Id = :rule.Id WITH SYSTEM_MODE].Is_Active__c);

        RecordActionController.run(generated.Id, 'todo.cancel', null);
        System.assertEquals(ToDoConstants.STATUS_CANCELLED, reload(generated.Id).Status__c);
        expectError(generated.Id, 'todo.start', null, 'Cancelled');

        To_Do__c manual = ToDoTestDataFactory.createManual('Not recurring', 'Personal', null, true);
        expectError(manual.Id, 'todo.openRule', null, 'not created by a recurring rule');
        Test.stopTest();
    }

    @isTest
    static void contentIdeaAndPostButtons() {
        ContentTestDataFactory.grantAccess();
        Social_Account__c account = ContentTestDataFactory.createAccount('Manual');
        Posted_Content__c post = ContentTestDataFactory.createPost(account.Id, 'VIDX', 2, 'Live');
        Content_Idea__c idea = ContentTestDataFactory.createIdea('Bali vlog', 'Long Video');

        Test.startTest();
        RecordActionController.run(idea.Id, 'idea.next', null);
        System.assertNotEquals('Idea', [SELECT Stage__c FROM Content_Idea__c WHERE Id = :idea.Id WITH SYSTEM_MODE].Stage__c);
        RecordActionController.run(idea.Id, 'idea.priority', null);
        System.assertEquals(true, [SELECT Is_Priority__c FROM Content_Idea__c WHERE Id = :idea.Id WITH SYSTEM_MODE].Is_Priority__c);
        RecordActionController.run(idea.Id, 'idea.unpriority', null);
        System.assertEquals(false, [SELECT Is_Priority__c FROM Content_Idea__c WHERE Id = :idea.Id WITH SYSTEM_MODE].Is_Priority__c);

        List<RecordActionController.Option> posts = RecordActionController.getOptions(idea.Id, 'idea.linkPost');
        System.assertEquals(1, posts.size());
        System.assertEquals(post.Id, posts[0].value);
        RecordActionController.run(idea.Id, 'idea.linkPost', posts[0].value);
        System.assertEquals(idea.Id, [SELECT Content_Idea__c FROM Posted_Content__c WHERE Id = :post.Id WITH SYSTEM_MODE].Content_Idea__c);
        System.assert(!RecordActionController.getOptions(post.Id, 'post.linkIdea').isEmpty());
        RecordActionController.run(post.Id, 'post.linkIdea', idea.Id);

        System.assertEquals(post.Post_Url__c, RecordActionController.run(post.Id, 'post.open', null).openUrl);
        RecordActionController.run(post.Id, 'post.stopTracking', null);
        Posted_Content__c stopped = [SELECT Tracking_Status__c, Tracking_Manual__c FROM Posted_Content__c WHERE Id = :post.Id WITH SYSTEM_MODE];
        System.assertEquals('Stopped', stopped.Tracking_Status__c);
        System.assertEquals(true, stopped.Tracking_Manual__c);
        RecordActionController.run(post.Id, 'post.resumeTracking', null);
        System.assertEquals('Daily', [SELECT Tracking_Status__c FROM Posted_Content__c WHERE Id = :post.Id WITH SYSTEM_MODE].Tracking_Status__c);

        RecordActionController.run(account.Id, 'account.deactivate', null);
        System.assertEquals(false, [SELECT Is_Active__c FROM Social_Account__c WHERE Id = :account.Id WITH SYSTEM_MODE].Is_Active__c);
        RecordActionController.run(account.Id, 'account.activate', null);
        expectError(account.Id, 'account.sync', null, null);

        RecordActionController.run(idea.Id, 'idea.drop', null);
        System.assertEquals(RecordActionController.STAGE_DROPPED, [SELECT Stage__c FROM Content_Idea__c WHERE Id = :idea.Id WITH SYSTEM_MODE].Stage__c);
        expectError(idea.Id, 'idea.next', null, 'already');
        expectError(idea.Id, 'idea.linkPost', null, 'Choose a posted video');
        Test.stopTest();
    }

    @isTest
    static void tripBookingPlaceAndMediaButtons() {
        Trip__c trip = TripTestDataFactory.createTrip('Goa', Date.today().addDays(5), Date.today().addDays(8), 20000, true);
        Packing_List__c toiletries = TripTestDataFactory.createPackingList('Basic Toiletries', 'Toiletries', new List<String>{ 'Sunscreen', 'Toothpaste' });
        insert new Packing_List__c(Name = 'Empty list');
        Booking__c booking = TripTestDataFactory.createBooking(trip.Id, 'Flight', 'Flight', 5000, true);
        Place_To_Visit__c place = TripTestDataFactory.createPlace(trip.Id, 'Fort Aguada', true);
        Place_To_Visit__c skipped = TripTestDataFactory.createPlace(trip.Id, 'Casino', true);
        Media__c media = TripTestDataFactory.createMedia(trip.Id, 'Sunset', 'Planned', true);

        Test.startTest();
        RecordActionController.run(trip.Id, 'trip.start', null);
        System.assertEquals('In Progress', [SELECT Status__c FROM Trip__c WHERE Id = :trip.Id].Status__c);
        RecordActionController.run(trip.Id, 'trip.complete', null);
        System.assertEquals('Completed', [SELECT Status__c FROM Trip__c WHERE Id = :trip.Id].Status__c);

        List<RecordActionController.Option> lists = RecordActionController.getOptions(trip.Id, 'trip.addPackingList');
        System.assertEquals(1, lists.size(), 'Lists without items are not offered');
        System.assertEquals('Basic Toiletries (2 items)', lists[0].label);
        System.assertEquals(toiletries.Id, lists[0].value);
        System.assertEquals('Added 2 packing items.', RecordActionController.run(trip.Id, 'trip.addPackingList', lists[0].value).message);
        System.assertEquals(
            'Everything on that list is already on this trip.',
            RecordActionController.run(trip.Id, 'trip.addPackingList', lists[0].value).message
        );

        RecordActionController.run(booking.Id, 'booking.paid', null);
        System.assertEquals('Paid', [SELECT Payment_Status__c FROM Booking__c WHERE Id = :booking.Id].Payment_Status__c);

        RecordActionController.run(place.Id, 'place.visited', '5');
        Place_To_Visit__c visited = [SELECT Status__c, Rating__c FROM Place_To_Visit__c WHERE Id = :place.Id];
        System.assertEquals('Visited', visited.Status__c);
        System.assertEquals(5, visited.Rating__c);
        RecordActionController.run(skipped.Id, 'place.skip', null);
        System.assertEquals('Skipped', [SELECT Status__c FROM Place_To_Visit__c WHERE Id = :skipped.Id].Status__c);

        RecordActionController.run(media.Id, 'media.captured', null);
        System.assertEquals('Captured', [SELECT Status__c FROM Media__c WHERE Id = :media.Id].Status__c);
        RecordActionController.run(media.Id, 'media.edited', null);
        RecordActionController.run(media.Id, 'media.posted', null);
        System.assertEquals('Posted', [SELECT Status__c FROM Media__c WHERE Id = :media.Id].Status__c);
        Test.stopTest();
    }

    @isTest
    static void categoryGoalAndSnapshotButtons() {
        Expense_Category__c category = TestDataFactory.createCategories(1, true)[0];
        Fitness_Goal__c current = FitnessTestDataFactory.createGoal(80, 72, true);
        Fitness_Goal__c next = FitnessTestDataFactory.createGoal(78, 75, false);
        next.Active__c = false;
        insert next;
        Weekly_Snapshot__c week = WeeklySnapshotService.build(Date.today().addDays(-7));

        Test.startTest();
        RecordActionController.run(category.Id, 'category.deactivate', null);
        System.assertEquals(false, [SELECT Is_Active__c FROM Expense_Category__c WHERE Id = :category.Id].Is_Active__c);
        RecordActionController.run(category.Id, 'category.activate', null);
        System.assertEquals(true, [SELECT Is_Active__c FROM Expense_Category__c WHERE Id = :category.Id].Is_Active__c);

        RecordActionController.Result switched = RecordActionController.run(next.Id, 'goal.activate', null);
        System.assert(switched.message.contains('previous goal'));
        System.assertEquals(false, [SELECT Active__c FROM Fitness_Goal__c WHERE Id = :current.Id].Active__c);
        System.assertEquals(true, [SELECT Active__c FROM Fitness_Goal__c WHERE Id = :next.Id].Active__c);

        RecordActionController.run(week.Id, 'snapshot.recalculate', null);
        System.assertNotEquals(null, [SELECT Last_Calculated__c FROM Weekly_Snapshot__c WHERE Id = :week.Id].Last_Calculated__c);
        Test.stopTest();
    }

    @isTest
    static void rejectsUnknownInput() {
        Expense_Category__c category = TestDataFactory.createCategories(1, true)[0];
        expectError(null, 'todo.priority', null, 'Open a record');
        expectError(category.Id, 'nope', null, 'not set up');
        try {
            RecordActionController.getOptions(category.Id, 'nope');
            System.assert(false, 'Expected an error');
        } catch (AuraHandledException ex) {
            System.assert(ex.getMessage().contains('Unknown picker'), ex.getMessage());
        }
    }

    private static To_Do__c reload(Id todoId) {
        return [SELECT Status__c, Is_Priority__c, Due_Date__c, Completed_Date__c FROM To_Do__c WHERE Id = :todoId WITH SYSTEM_MODE];
    }

    private static void expectError(Id recordId, String action, String value, String fragment) {
        try {
            RecordActionController.run(recordId, action, value);
            System.assert(false, 'Expected ' + action + ' to fail');
        } catch (AuraHandledException ex) {
            if (fragment != null) {
                System.assert(ex.getMessage().contains(fragment), ex.getMessage());
            }
        }
    }
}