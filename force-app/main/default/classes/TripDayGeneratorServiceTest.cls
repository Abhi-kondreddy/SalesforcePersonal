/**
 * Tests for automatic trip days, booking spend types, and media completion.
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
        Assert.areEqual(trip.Id + '-D1', days[0].Day_Key__c, 'Day key should be trip plus day number');
        Assert.areEqual(3, [SELECT Planned_Days__c FROM Trip__c WHERE Id = :trip.Id].Planned_Days__c, 'A dated trip stores its length');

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
    static void shouldPlanUndatedDaysThenDateThemInOrder() {
        Trip__c trip = undatedTrip('Ladakh', 3);
        List<Trip_Day__c> days = daysOf(trip.Id);
        Assert.areEqual(3, days.size(), 'Planned days should create one undated day each');
        Assert.isNull(days[0].Day_Date__c, 'Planned days have no date yet');
        Assert.areEqual('Day 1', days[0].Name, 'An undated day is named by its number');
        Assert.areEqual(trip.Id + '-D3', days[2].Day_Key__c, 'Day key should be trip plus day number');
        Assert.isNull(
            [SELECT Days_Until_Start__c FROM Trip__c WHERE Id = :trip.Id].Days_Until_Start__c,
            'An undated trip has no countdown'
        );

        Booking__c booking = TripTestDataFactory.createBooking(trip.Id, 'Camp', 'Hotel', 50, false);
        booking.Trip_Day__c = days[1].Id;
        insert booking;

        Date startDate = Date.today().addDays(30);
        Test.startTest();
        TripPlannerController.setTripDates(trip.Id, startDate, null);
        Test.stopTest();

        Trip__c saved = [SELECT Start_Date__c, End_Date__c, Status__c, Planned_Days__c FROM Trip__c WHERE Id = :trip.Id];
        Assert.areEqual(startDate.addDays(2), saved.End_Date__c, 'The end date follows the planned days');
        Assert.areEqual('Planning', saved.Status__c, 'An idea moves to planning once it has dates');
        days = daysOf(trip.Id);
        Assert.areEqual(3, days.size(), 'Dating the trip keeps the planned days');
        Assert.areEqual(startDate, days[0].Day_Date__c, 'Day 1 gets the start date');
        Assert.areEqual(startDate.addDays(1), days[1].Day_Date__c, 'Day 2 gets the next date');
        Assert.areEqual('Day 2 - ' + String.valueOf(startDate.addDays(1)), days[1].Name, 'A dated day shows its date');
        Assert.areEqual(days[1].Id, [SELECT Trip_Day__c FROM Booking__c WHERE Id = :booking.Id].Trip_Day__c, 'The booking stays on day 2');
    }

    @isTest
    static void shouldGrowAndShrinkPlannedDays() {
        Trip__c trip = undatedTrip('Coorg', 3);
        Trip_Day__c dayThree = daysOf(trip.Id)[2];
        Place_To_Visit__c place = TripTestDataFactory.createPlace(trip.Id, 'Falls', false);
        place.Trip_Day__c = dayThree.Id;
        insert place;

        update new Trip__c(Id = trip.Id, Planned_Days__c = 5);
        Assert.areEqual(5, daysOf(trip.Id).size(), 'Growing the plan adds days at the end');
        Assert.areEqual(dayThree.Id, daysOf(trip.Id)[2].Id, 'Existing days are kept');

        update new Trip__c(Id = trip.Id, Planned_Days__c = 2);
        Assert.areEqual(2, daysOf(trip.Id).size(), 'Shrinking the plan removes days from the end');
        Assert.isNull([SELECT Trip_Day__c FROM Place_To_Visit__c WHERE Id = :place.Id].Trip_Day__c, 'Items on removed days become unscheduled');
    }

    @isTest
    static void shouldMoveEndDateWhenPlannedDaysChangeOnDatedTrip() {
        Date startDate = Date.today().addDays(10);
        Trip__c trip = TripTestDataFactory.createTrip('Goa', startDate, startDate.addDays(2), 0, true);

        update new Trip__c(Id = trip.Id, Planned_Days__c = 5);

        Assert.areEqual(startDate.addDays(4), [SELECT End_Date__c FROM Trip__c WHERE Id = :trip.Id].End_Date__c, 'Planned days move the end date');
        Assert.areEqual(5, daysOf(trip.Id).size(), 'The extra days are added');
    }

    @isTest
    static void shouldUndateDaysWhenStartDateIsCleared() {
        Date startDate = Date.today().addDays(10);
        Trip__c trip = TripTestDataFactory.createTrip('Hampi', startDate, startDate.addDays(1), 0, true);

        update new Trip__c(Id = trip.Id, Start_Date__c = null);

        Trip__c saved = [SELECT End_Date__c, Planned_Days__c FROM Trip__c WHERE Id = :trip.Id];
        Assert.isNull(saved.End_Date__c, 'Clearing the start date clears the end date');
        Assert.areEqual(2, saved.Planned_Days__c, 'The planned length is kept');
        List<Trip_Day__c> days = daysOf(trip.Id);
        Assert.areEqual(2, days.size(), 'The days are kept');
        Assert.isNull(days[0].Day_Date__c, 'The days lose their dates');
    }

    @isTest
    static void shouldRequireDatesOrPlannedDays() {
        Trip__c noLength = new Trip__c(Name = 'Somewhere', Destination__c = 'Somewhere', Status__c = 'Idea', Traveler_Count__c = 1);
        Database.SaveResult missingLength = Database.insert(noLength, false);
        Assert.isFalse(missingLength.isSuccess(), 'An undated trip needs planned days');

        Trip__c bookedNoDates = undatedTrip('Spiti', 4);
        bookedNoDates.Status__c = 'Booked';
        Database.SaveResult booked = Database.update(bookedNoDates, false);
        Assert.isFalse(booked.isSuccess(), 'A booked trip needs dates');

        try {
            TripPlannerController.setTripDates(bookedNoDates.Id, null, null);
            Assert.fail('A start date is required');
        } catch (AuraHandledException ex) {
            Assert.areEqual('Choose a start date.', ex.getMessage(), 'The start date message should show');
        }
        try {
            TripPlannerController.setTripDates(bookedNoDates.Id, Date.today().addDays(5), Date.today());
            Assert.fail('The end date cannot be before the start date');
        } catch (AuraHandledException ex) {
            Assert.areEqual('End date must be on or after the start date.', ex.getMessage(), 'The range message should show');
        }
    }

    @isTest
    static void shouldFillTripTypeFromLength() {
        Date startDate = Date.today().addDays(20);
        Trip__c dayTrip = TripTestDataFactory.createTrip('Pondy', startDate, startDate, 0, true);
        Trip__c weekend = TripTestDataFactory.createTrip('Ooty', startDate, startDate.addDays(1), 0, true);
        Trip__c longer = TripTestDataFactory.createTrip('Bali', startDate, startDate.addDays(2), 0, true);
        Trip__c plannedWeekend = undatedTrip('Wayanad', 2);

        Map<Id, Trip__c> saved = new Map<Id, Trip__c>(
            [SELECT Id, Trip_Type__c FROM Trip__c WHERE Id IN :new List<Id>{ dayTrip.Id, weekend.Id, longer.Id, plannedWeekend.Id }]
        );
        Assert.areEqual('Day Trip', saved.get(dayTrip.Id).Trip_Type__c, 'One day is a day trip');
        Assert.areEqual('Weekend Trip', saved.get(weekend.Id).Trip_Type__c, 'One night is a weekend trip');
        Assert.areEqual('Longer Trip', saved.get(longer.Id).Trip_Type__c, 'Two or more nights is a longer trip');
        Assert.areEqual('Weekend Trip', saved.get(plannedWeekend.Id).Trip_Type__c, 'Planned days set the type before there are dates');
    }

    @isTest
    static void shouldNameTripAfterDestination() {
        Trip__c trip = undatedTrip('  Ahobilam  ', 2);
        Assert.areEqual('Ahobilam Trip', [SELECT Name FROM Trip__c WHERE Id = :trip.Id].Name, 'The name is the destination plus Trip');

        update new Trip__c(Id = trip.Id, Name = 'Typed by hand', Destination__c = 'Srisailam');
        Assert.areEqual('Srisailam Trip', [SELECT Name FROM Trip__c WHERE Id = :trip.Id].Name, 'The name follows the destination');

        update new Trip__c(Id = trip.Id, Destination__c = 'Goa road trip');
        Assert.areEqual('Goa road trip', [SELECT Name FROM Trip__c WHERE Id = :trip.Id].Name, 'A destination ending in Trip is not doubled');

        String longPlace = 'A'.repeat(100);
        update new Trip__c(Id = trip.Id, Destination__c = longPlace);
        String longName = [SELECT Name FROM Trip__c WHERE Id = :trip.Id].Name;
        Assert.areEqual(80, longName.length(), 'The name fits the 80 character limit');
        Assert.isTrue(longName.endsWith(' Trip'), 'A shortened name still ends with Trip');
    }

    private static Trip__c undatedTrip(String name, Integer plannedDays) {
        Trip__c trip = new Trip__c(
            Name = name,
            Destination__c = name,
            Status__c = 'Idea',
            Traveler_Count__c = 1,
            Planned_Days__c = plannedDays
        );
        insert trip;
        return trip;
    }

    private static List<Trip_Day__c> daysOf(Id tripId) {
        return [
            SELECT Id, Name, Day_Number__c, Day_Date__c, Day_Key__c
            FROM Trip_Day__c
            WHERE Trip__c = :tripId
            ORDER BY Day_Number__c ASC
        ];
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
    static void shouldMarkMediaCompleteFromStatus() {
        Trip__c trip = TripTestDataFactory.createTrip('Media', Date.today(), Date.today(), 100, true);
        Media__c media = TripTestDataFactory.createMedia(trip.Id, 'Temple gate', 'Idea', true);
        Assert.isFalse(
            [SELECT Is_Complete__c FROM Media__c WHERE Id = :media.Id].Is_Complete__c,
            'An idea is not complete'
        );

        update new Media__c(Id = media.Id, Status__c = 'Posted');
        Assert.isTrue(
            [SELECT Is_Complete__c FROM Media__c WHERE Id = :media.Id].Is_Complete__c,
            'Posted media is complete'
        );
        MediaTriggerHandler.applyCompletion(null);
    }
}