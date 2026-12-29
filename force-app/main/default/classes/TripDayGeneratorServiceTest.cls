/**
 * Tests for automatic trip days, booking spend types, and shot completion.
 */
@isTest
private class TripDayGeneratorServiceTest {
    @isTest
    static void shouldCreateAndResizeTripDays() {
        Date startDate = Date.today();
        Trip__c trip = TripTestDataFactory.createTrip('Rome', startDate, startDate.addDays(2), 900, true);

        List<Trip_Day__c> days = [
            SELECT Name, Day_Number__c, Day_Date__c, Day_Key__c
            FROM Trip_Day__c
            WHERE Trip__c = :trip.Id
            ORDER BY Day_Date__c ASC
        ];
        Assert.areEqual(3, days.size(), 'A three-date range should create three days');
        Assert.areEqual(1, days[0].Day_Number__c, 'The first day should be numbered 1');
        Assert.areEqual(startDate, days[0].Day_Date__c, 'The first day should be the start date');
        Assert.areEqual(trip.Id + '-' + String.valueOf(startDate), days[0].Day_Key__c, 'Day key should be trip plus date');

        trip.End_Date__c = startDate.addDays(3);
        update trip;
        Assert.areEqual(4, [SELECT COUNT() FROM Trip_Day__c WHERE Trip__c = :trip.Id], 'Extending the trip should add a day');

        trip.Start_Date__c = startDate.addDays(1);
        update trip;
        days = [
            SELECT Day_Number__c, Day_Date__c
            FROM Trip_Day__c
            WHERE Trip__c = :trip.Id
            ORDER BY Day_Date__c ASC
        ];
        Assert.areEqual(3, days.size(), 'Moving the start date forward should drop the old first day');
        Assert.areEqual(1, days[0].Day_Number__c, 'Remaining days should be renumbered from 1');
        Assert.areEqual(startDate.addDays(1), days[0].Day_Date__c, 'The new first day should match the new start date');

        trip.Status__c = 'Booked';
        update trip;
        Assert.areEqual(3, [SELECT COUNT() FROM Trip_Day__c WHERE Trip__c = :trip.Id], 'A status change should leave the days alone');
    }

    @isTest
    static void shouldGenerateDaysForManyTrips() {
        List<Trip__c> trips = new List<Trip__c>();
        for (Integer index = 0; index < 50; index++) {
            trips.add(TripTestDataFactory.createTrip('Trip ' + index, Date.today(), Date.today(), 100, false));
        }

        Test.startTest();
        insert trips;
        Test.stopTest();

        Assert.areEqual(50, [SELECT COUNT() FROM Trip_Day__c], 'Each one-day trip should get one day');
        TripDayGeneratorService.syncDays(null);
        TripTriggerHandler.handleAfterUpdate(null, null);
    }

    @isTest
    static void shouldDefaultBookingSpendTypeWithoutOverwriting() {
        Trip__c trip = TripTestDataFactory.createTrip('Train trip', Date.today(), Date.today(), 200, true);
        Booking__c hotel = TripTestDataFactory.createBooking(trip.Id, 'Inn', 'Hotel', 80, true);
        Booking__c flight = TripTestDataFactory.createBooking(trip.Id, 'Flight home', 'Flight', 120, false);
        flight.Spend_Type__c = 'Food';
        insert flight;

        Assert.areEqual(
            'Stay',
            [SELECT Spend_Type__c FROM Booking__c WHERE Id = :hotel.Id].Spend_Type__c,
            'A hotel should count as Stay'
        );
        Assert.areEqual(
            'Food',
            [SELECT Spend_Type__c FROM Booking__c WHERE Id = :flight.Id].Spend_Type__c,
            'An explicit spend type should be kept'
        );

        hotel.Booking_Type__c = 'Tour';
        update new Booking__c(Id = hotel.Id, Booking_Type__c = 'Tour', Spend_Type__c = null);
        Assert.areEqual(
            'Activities',
            [SELECT Spend_Type__c FROM Booking__c WHERE Id = :hotel.Id].Spend_Type__c,
            'Clearing spend type should map the booking type again'
        );
        BookingTriggerHandler.applyDefaultSpendType(null);
    }

    @isTest
    static void shouldMarkShotCompleteFromStatus() {
        Trip__c trip = TripTestDataFactory.createTrip('Shots', Date.today(), Date.today(), 100, true);
        Content_Shot__c shot = TripTestDataFactory.createShot(trip.Id, 'Temple gate', 'Idea', true);
        Assert.isFalse(
            [SELECT Is_Complete__c FROM Content_Shot__c WHERE Id = :shot.Id].Is_Complete__c,
            'An idea is not complete'
        );

        update new Content_Shot__c(Id = shot.Id, Status__c = 'Posted');
        Assert.isTrue(
            [SELECT Is_Complete__c FROM Content_Shot__c WHERE Id = :shot.Id].Is_Complete__c,
            'A posted shot is complete'
        );
        ContentShotTriggerHandler.applyCompletion(null);
    }
}