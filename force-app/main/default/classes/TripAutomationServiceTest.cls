@isTest
private class TripAutomationServiceTest {
    @isTest
    static void paidBookingIsLoggedAsTripExpenseOnce() {
        Trip__c trip = TripTestDataFactory.createTrip('Kyoto', Date.today().addDays(30), Date.today().addDays(35), 100000, true);
        Booking__c booking = TripTestDataFactory.createBooking(trip.Id, 'Ryokan', 'Hotel', 24000, true);

        Test.startTest();
        update new Booking__c(Id = booking.Id, Payment_Status__c = 'Paid');
        update new Booking__c(Id = booking.Id, Payment_Status__c = 'Deposit Paid');
        update new Booking__c(Id = booking.Id, Payment_Status__c = 'Paid');
        Test.stopTest();

        List<Trip_Expense__c> expenses = [SELECT Amount__c, Trip__c, Merchant__c, Spend_Type__c FROM Trip_Expense__c WHERE Booking__c = :booking.Id];
        Assert.areEqual(1, expenses.size(), 'Paying the same booking twice logs one expense');
        Assert.areEqual(24000, expenses[0].Amount__c, 'Expense uses the booking cost');
        Assert.areEqual(trip.Id, expenses[0].Trip__c, 'Expense is on the booking trip');
        Assert.areEqual('Ryokan', expenses[0].Merchant__c, 'Merchant is the booking name');
        Assert.areEqual('Stay', expenses[0].Spend_Type__c, 'Hotel bookings count as Stay');
    }

    @isTest
    static void autoExpenseFollowsCostChangesAndRefunds() {
        Trip__c trip = TripTestDataFactory.createTrip('Ooty', Date.today().addDays(30), Date.today().addDays(32), 40000, true);
        Booking__c booking = TripTestDataFactory.createBooking(trip.Id, 'Toy train', 'Train', 1200, false);
        booking.Payment_Status__c = 'Paid';
        insert booking;

        Test.startTest();
        update new Booking__c(Id = booking.Id, Cost__c = 1500);
        Decimal repriced = [SELECT Amount__c FROM Trip_Expense__c WHERE Booking__c = :booking.Id].Amount__c;
        update new Booking__c(Id = booking.Id, Payment_Status__c = 'Refunded');
        Test.stopTest();

        Assert.areEqual(1500, repriced, 'Cost change on a paid booking re-prices the expense');
        Assert.areEqual(0, [SELECT COUNT() FROM Trip_Expense__c WHERE Booking__c = :booking.Id], 'Refund removes the auto-logged expense');
    }

    @isTest
    static void bookingInsertedAsPaidIsLogged() {
        Trip__c trip = TripTestDataFactory.createTrip('Goa', Date.today().addDays(10), Date.today().addDays(12), 30000, true);
        Booking__c booking = TripTestDataFactory.createBooking(trip.Id, 'Flight', 'Flight', 8000, false);
        booking.Payment_Status__c = 'Paid';
        insert booking;

        Assert.areEqual(1, [SELECT COUNT() FROM Trip_Expense__c WHERE Booking__c = :booking.Id], 'Paid booking is logged on insert');
    }

    @isTest
    static void tripsStartAndCompleteByDate() {
        Date today = Date.today();
        Trip__c starting = TripTestDataFactory.createTrip('Leh', today.addDays(-1), today.addDays(3), 50000, false);
        starting.Status__c = 'Booked';
        Trip__c ending = TripTestDataFactory.createTrip('Pondy', today.addDays(-5), today.addDays(-1), 20000, false);
        ending.Status__c = 'In Progress';
        Trip__c idea = TripTestDataFactory.createTrip('Bali', today.addDays(-2), today.addDays(2), 0, false);
        idea.Status__c = 'Idea';
        Trip__c missed = TripTestDataFactory.createTrip('Wayanad', today.addDays(-6), today.addDays(-3), 0, false);
        missed.Status__c = 'Booked';
        insert new List<Trip__c>{ starting, ending, idea, missed };

        Test.startTest();
        Integer changed = TripAutomationService.updateStatuses(today);
        Test.stopTest();

        Assert.areEqual(3, changed, 'Booked and in-progress trips move');
        Map<Id, Trip__c> after = new Map<Id, Trip__c>([SELECT Status__c FROM Trip__c]);
        Assert.areEqual('In Progress', after.get(starting.Id).Status__c, 'Trip under way is started');
        Assert.areEqual('Completed', after.get(ending.Id).Status__c, 'Trip that ended is completed');
        Assert.areEqual('Idea', after.get(idea.Id).Status__c, 'Ideas are left alone');
        Assert.areEqual('Completed', after.get(missed.Id).Status__c, 'Booked trip whose dates passed is completed');
        Assert.isTrue(TrackerNotificationService.sentTitles.contains('Welcome back from Pondy'), 'Completion sends a recap prompt');
        Assert.isTrue(TrackerNotificationService.sentTitles.contains('Day 1 in Leh'), 'Start sends a notification');
    }

    @isTest
    static void remindersCoverUpcomingTripsAndCancellationDeadlines() {
        Date today = Date.today();
        Trip__c trip = TripTestDataFactory.createTrip('Hampi', today.addDays(7), today.addDays(9), 15000, true);
        insert new To_Do__c(
            Trip__c = trip.Id,
            Name = 'Book guide',
            Type__c = ToDoConstants.TYPE_TRAVEL,
            Source__c = ToDoConstants.SOURCE_MANUAL,
            Status__c = ToDoConstants.STATUS_NEW,
            Priority_Start_Date__c = today.addDays(4)
        );
        Booking__c booking = TripTestDataFactory.createBooking(trip.Id, 'Heritage stay', 'Hotel', 9000, false);
        booking.Cancellation_Deadline__c = today.addDays(2);
        insert booking;

        Test.startTest();
        TripAutomationService.sendReminders(today);
        Test.stopTest();

        Assert.isTrue(TrackerNotificationService.sentTitles.contains('Hampi starts in 7 days'), 'Week-out reminder is sent');
        Assert.isTrue(
            TrackerNotificationService.sentTitles.contains('Free cancellation ends in 2 days: Heritage stay'),
            'Cancellation deadline reminder is sent'
        );
    }
}