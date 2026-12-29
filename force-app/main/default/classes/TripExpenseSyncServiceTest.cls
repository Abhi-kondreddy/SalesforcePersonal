/**
 * Tests for mirroring trip expenses into Money.
 */
@isTest
private class TripExpenseSyncServiceTest {
    @isTest
    static void shouldMirrorExpenseAndReuseTravelCategory() {
        Trip__c trip = TripTestDataFactory.createTrip('Kyoto', Date.today(), Date.today().addDays(2), 1000, true);

        Test.startTest();
        Trip_Expense__c first = TripTestDataFactory.createTripExpense(trip.Id, 40, 'Food', true);
        Trip_Expense__c second = TripTestDataFactory.createTripExpense(trip.Id, 15, 'Transport', true);
        Test.stopTest();

        List<Expense_Category__c> travel = [
            SELECT Id
            FROM Expense_Category__c
            WHERE Name = :TripExpenseSyncService.TRAVEL_CATEGORY_NAME
        ];
        Assert.areEqual(1, travel.size(), 'Travel category should be created once');

        Trip_Expense__c reloaded = [
            SELECT Amount__c, Expense_Category__c, Linked_Expense__c
            FROM Trip_Expense__c
            WHERE Id = :first.Id
        ];
        Expense__c mirror = [
            SELECT
                Amount__c,
                Expense_Date__c,
                Expense_Category__c,
                Merchant__c,
                Payment_Method__c,
                Notes__c,
                Trip__c,
                Is_Trip_Expense__c,
                Sync_Bypass__c
            FROM Expense__c
            WHERE Id = :reloaded.Linked_Expense__c
        ];
        Assert.areEqual(travel[0].Id, reloaded.Expense_Category__c, 'Blank category should become Travel');
        Assert.areEqual(40, mirror.Amount__c, 'Mirrored amount should match');
        Assert.areEqual(Date.today(), mirror.Expense_Date__c, 'Mirrored date should match');
        Assert.areEqual('Cafe', mirror.Merchant__c, 'Merchant should be copied');
        Assert.areEqual('UPI', mirror.Payment_Method__c, 'Payment method should be copied');
        Assert.isTrue(mirror.Notes__c.contains('Kyoto'), 'Notes should name the trip');
        Assert.isTrue(mirror.Notes__c.contains('Lunch'), 'Notes should include the trip expense note');
        Assert.areEqual(trip.Id, mirror.Trip__c, 'Mirror should point at the trip');
        Assert.isTrue(mirror.Is_Trip_Expense__c, 'Mirror should be marked as a trip expense');
        Assert.isFalse(mirror.Sync_Bypass__c, 'Sync bypass should be cleared after save');
        Assert.areEqual(2, [SELECT COUNT() FROM Expense__c WHERE Trip__c = :trip.Id], 'Each trip expense gets one mirror');
        Assert.isNotNull(second.Id, 'Second expense should be saved');
    }

    @isTest
    static void shouldKeepProvidedCategoryAndBlockDirectEdits() {
        Expense_Category__c category = TestDataFactory.createCategories(1, true)[0];
        Trip__c trip = TripTestDataFactory.createTrip('Goa', Date.today(), Date.today(), 500, true);
        Trip_Expense__c expense = TripTestDataFactory.createTripExpense(trip.Id, 20, 'Stay', false);
        expense.Expense_Category__c = category.Id;
        insert expense;

        Expense__c mirror = [
            SELECT Id, Expense_Category__c, Amount__c
            FROM Expense__c
            WHERE Trip__c = :trip.Id
            LIMIT 1
        ];
        Assert.areEqual(category.Id, mirror.Expense_Category__c, 'Provided category should be kept');

        mirror.Amount__c = 999;
        try {
            update mirror;
            Assert.fail('Direct edits to a mirrored expense should be blocked');
        } catch (DmlException ex) {
            Assert.isTrue(ex.getDmlMessage(0).contains('trip'), ex.getDmlMessage(0));
        }

        Expense__c manual = new Expense__c(
            Expense_Category__c = category.Id,
            Amount__c = 10,
            Expense_Date__c = Date.today(),
            Is_Trip_Expense__c = true,
            Trip__c = trip.Id
        );
        try {
            insert manual;
            Assert.fail('A mirrored expense should not be inserted by hand');
        } catch (DmlException ex) {
            Assert.isTrue(ex.getDmlMessage(0).contains('trip'), ex.getDmlMessage(0));
        }
    }

    @isTest
    static void shouldSyncUpdatesAndFollowDeleteUndelete() {
        Trip__c trip = TripTestDataFactory.createTrip('Lisbon', Date.today(), Date.today().addDays(1), 800, true);
        Trip_Expense__c expense = TripTestDataFactory.createTripExpense(trip.Id, 25, 'Activities', true);
        expense = [SELECT Id, Linked_Expense__c, Merchant__c FROM Trip_Expense__c WHERE Id = :expense.Id];
        Id mirrorId = expense.Linked_Expense__c;

        expense.Amount__c = 30;
        expense.Merchant__c = 'Museum';
        expense.Notes__c = 'Tickets';
        update expense;

        Expense__c mirror = [SELECT Amount__c, Merchant__c, Notes__c FROM Expense__c WHERE Id = :mirrorId];
        Assert.areEqual(30, mirror.Amount__c, 'Amount changes should copy to the monthly expense');
        Assert.areEqual('Museum', mirror.Merchant__c, 'Merchant changes should copy');
        Assert.isTrue(mirror.Notes__c.contains('Tickets'), 'Note changes should copy');

        expense.Merchant__c = 'Museum';
        update expense;

        delete expense;
        Assert.areEqual(0, [SELECT COUNT() FROM Expense__c WHERE Id = :mirrorId], 'Deleting the trip expense deletes the mirror');

        undelete expense;
        Assert.areEqual(1, [SELECT COUNT() FROM Expense__c WHERE Id = :mirrorId], 'Undeleting the trip expense restores the mirror');
    }

    @isTest
    static void shouldBlockDirectDeleteOfMirror() {
        Trip__c trip = TripTestDataFactory.createTrip('Hampi', Date.today(), Date.today(), 500, true);
        Trip_Expense__c expense = TripTestDataFactory.createTripExpense(trip.Id, 20, 'Food', true);
        Id mirrorId = [SELECT Linked_Expense__c FROM Trip_Expense__c WHERE Id = :expense.Id].Linked_Expense__c;

        try {
            ExpenseTrackerController.deleteExpense(mirrorId);
            Assert.fail('Deleting a mirrored expense directly should be blocked');
        } catch (AuraHandledException ex) {
            Assert.areEqual(TripExpenseSyncService.MIRROR_DELETE_ERROR, ex.getMessage(), 'The user should be told to delete the trip expense');
        }
        Assert.areEqual(1, [SELECT COUNT() FROM Expense__c WHERE Id = :mirrorId], 'The mirror should still exist');
    }

    @isTest
    static void shouldRemoveAndRestoreMirrorsWithTheTrip() {
        Trip__c trip = TripTestDataFactory.createTrip('Coorg', Date.today(), Date.today().addDays(1), 500, true);
        Trip_Expense__c expense = TripTestDataFactory.createTripExpense(trip.Id, 35, 'Stay', true);
        Id mirrorId = [SELECT Linked_Expense__c FROM Trip_Expense__c WHERE Id = :expense.Id].Linked_Expense__c;

        Test.startTest();
        delete trip;
        Assert.areEqual(0, [SELECT COUNT() FROM Expense__c WHERE Id = :mirrorId], 'Deleting the trip removes the monthly mirror');

        undelete trip;
        Test.stopTest();

        Assert.areEqual(1, [SELECT COUNT() FROM Expense__c WHERE Id = :mirrorId], 'Undeleting the trip restores the monthly mirror');
        Assert.areEqual(
            mirrorId,
            [SELECT Linked_Expense__c FROM Trip_Expense__c WHERE Id = :expense.Id].Linked_Expense__c,
            'The trip expense should link to its restored mirror'
        );
    }

    @isTest
    static void shouldMirrorTwoHundredExpenses() {
        Trip__c trip = TripTestDataFactory.createTrip('Bulk', Date.today(), Date.today(), 5000, true);
        List<Trip_Expense__c> expenses = new List<Trip_Expense__c>();
        for (Integer index = 0; index < 200; index++) {
            expenses.add(TripTestDataFactory.createTripExpense(trip.Id, 5, 'Misc', false));
        }

        Test.startTest();
        insert expenses;
        Test.stopTest();

        Assert.areEqual(200, [SELECT COUNT() FROM Expense__c WHERE Trip__c = :trip.Id], 'Every bulk row should be mirrored');
        Assert.areEqual(
            1000,
            [SELECT Total_Spent__c FROM Trip__c WHERE Id = :trip.Id].Total_Spent__c,
            'Trip spend should roll up the bulk insert'
        );
    }

    @isTest
    static void shouldNoOpWhenSyncIsGivenNothing() {
        TripExpenseSyncService.applyDefaultCategory(null);
        TripExpenseSyncService.applyDefaultCategory(new List<Trip_Expense__c>());
        TripExpenseSyncService.syncAfterInsert(null);
        TripExpenseSyncService.syncAfterUpdate(null, null);
        TripExpenseSyncService.syncAfterDelete(new List<Trip_Expense__c>{ new Trip_Expense__c() });
        TripExpenseSyncService.syncAfterUndelete(new List<Trip_Expense__c>());
        TripExpenseTriggerHandler.handleBeforeSave(null);
        Assert.isFalse(TripExpenseSyncService.isSyncing, 'Sync flag should stay off after empty calls');
    }
}