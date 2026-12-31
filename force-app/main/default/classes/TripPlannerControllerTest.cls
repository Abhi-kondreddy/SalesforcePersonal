/**
 * Tests for TripPlannerController, TripSelector, and TripExpenseSelector.
 */
@isTest
private class TripPlannerControllerTest {
    @isTest
    static void shouldLoadHomeItineraryBudgetAndLogger() {
        Date startDate = Date.today().addDays(-1);
        Trip__c active = TripTestDataFactory.createTrip('Active', startDate, Date.today().addDays(1), 1000, true);
        Trip__c later = TripTestDataFactory.createTrip('Later', Date.today().addDays(10), Date.today().addDays(12), 400, true);
        Trip_Day__c today = [
            SELECT Id
            FROM Trip_Day__c
            WHERE Trip__c = :active.Id AND Day_Date__c = TODAY
            LIMIT 1
        ];
        Booking__c booking = TripTestDataFactory.createBooking(active.Id, 'Hotel', 'Hotel', 300, true);
        update new Booking__c(
            Id = booking.Id,
            Trip_Day__c = today.Id,
            Cancellation_Deadline__c = Date.today().addDays(2)
        );
        Place_To_Visit__c place = TripTestDataFactory.createPlace(active.Id, 'Market', true);
        Media__c media = TripTestDataFactory.createMedia(active.Id, 'Market reel', 'Planned', true);
        TripTestDataFactory.createTripExpense(active.Id, 50, 'Food', true);
        TripTestDataFactory.createPackingItem(active.Id, 'Passport', 'Documents', true);

        Test.startTest();
        TripPlannerController.HomeDTO home = TripPlannerController.getHome();
        TripPlannerController.ItineraryDTO itinerary = TripPlannerController.getItinerary(active.Id);
        TripPlannerController.BudgetSummaryDTO budget = TripPlannerController.getBudgetSummary(active.Id);
        TripPlannerController.LoggerContextDTO logger = TripPlannerController.getLoggerContext();
        List<Booking__c> bookings = TripPlannerController.getBookings(active.Id);
        List<Place_To_Visit__c> places = TripPlannerController.getPlaces(active.Id);
        List<Media__c> mediaRows = TripPlannerController.getMedia(active.Id);
        Test.stopTest();

        Assert.areEqual(2, home.upcomingTrips.size(), 'Both future trips should be listed');
        Assert.areEqual(active.Id, home.activeOverview.trip.Id, 'The trip already underway should be the active one');
        Assert.areEqual(today.Id, home.activeOverview.today.Id, 'Today should resolve to the matching trip day');
        Assert.areEqual(1, home.activeOverview.todayBookings.size(), 'The booking assigned to today should show on the day plan');
        Assert.areEqual(3, itinerary.days.size(), 'The active trip covers three dates');
        Assert.areEqual(1, itinerary.unscheduledPlaces.size(), 'An unassigned place stays in the unscheduled tray');
        Assert.areEqual(1, bookings.size(), 'Bookings should load for the trip');
        Assert.areEqual(1, places.size(), 'Places should load for the trip');
        Assert.areEqual(1, mediaRows.size(), 'Media should load for the trip');
        Assert.areEqual(300, budget.totalBooked, 'Booked cost should include the hotel');
        Assert.areEqual(50, budget.totalSpent, 'Spent total should include the logged expense');
        Map<String, TripPlannerController.SpendTypeTotalDTO> byName = new Map<String, TripPlannerController.SpendTypeTotalDTO>();
        for (TripPlannerController.SpendTypeTotalDTO row : budget.byType) {
            byName.put(row.spendType, row);
        }
        Assert.areEqual(300, byName.get('Stay').booked, 'Stay should collect the hotel cost');
        Assert.areEqual(50, byName.get('Food').spent, 'Food should collect the logged expense');
        Assert.isTrue(logger.paymentMethods.contains('UPI'), 'Logger should list payment methods');
        Assert.isFalse(logger.trips.isEmpty(), 'Logger should list a trip');
        Assert.isNotNull(later.Id, 'The later trip should exist');
    }

    @isTest
    static void shouldAssignAddPackingListsAndUpdateChildren() {
        Trip__c source = TripTestDataFactory.createTrip('Source', Date.today().addDays(3), Date.today().addDays(4), 200, true);
        Trip__c target = TripTestDataFactory.createTrip('Target', Date.today().addDays(5), Date.today().addDays(6), 200, true);
        Packing_List__c toiletries = TripTestDataFactory.createPackingList('Basic Toiletries', 'Toiletries', new List<String>{ 'Toothbrush', 'Charger' });
        Packing_List__c bike = TripTestDataFactory.createPackingList('Bike Trip Essentials', 'Gear', new List<String>{ 'Helmet', 'charger ' });
        TripTestDataFactory.createPackingItem(target.Id, 'Toothbrush', 'Toiletries', true);
        Place_To_Visit__c place = TripTestDataFactory.createPlace(target.Id, 'Museum', true);
        Media__c media = TripTestDataFactory.createMedia(target.Id, 'Doorway', 'Idea', true);
        Trip_Day__c otherDay = [SELECT Id FROM Trip_Day__c WHERE Trip__c = :source.Id LIMIT 1];
        Trip_Day__c targetDay = [SELECT Id FROM Trip_Day__c WHERE Trip__c = :target.Id ORDER BY Day_Date__c ASC LIMIT 1];

        try {
            TripPlannerController.assignToDay(place.Id, 'Place_To_Visit__c', otherDay.Id);
            Assert.fail('A day from another trip should be rejected');
        } catch (AuraHandledException ex) {
            Assert.isTrue(ex.getMessage().contains('different trip'), ex.getMessage());
        }

        TripPlannerController.assignToDay(place.Id, 'Place_To_Visit__c', targetDay.Id);
        TripPlannerController.ItineraryDTO itinerary = TripPlannerController.getItinerary(target.Id);
        Assert.areEqual(1, itinerary.days[0].places.size(), 'The place should sit on the chosen day');
        Assert.areEqual(0, itinerary.unscheduledPlaces.size(), 'The place should leave the unscheduled tray');

        TripPlannerController.assignToDay(place.Id, 'Place_To_Visit__c', null);
        itinerary = TripPlannerController.getItinerary(target.Id);
        Assert.areEqual(1, itinerary.unscheduledPlaces.size(), 'Clearing the day should unschedule the place');

        Assert.areEqual(
            2,
            TripPlannerController.addPackingLists(new List<Id>{ toiletries.Id, bike.Id, null }, target.Id),
            'Items already on the trip and repeats across lists are skipped, ignoring case and spaces'
        );
        Assert.areEqual(0, TripPlannerController.addPackingLists(new List<Id>{ bike.Id }, target.Id), 'Adding a list again adds nothing new');

        TripPlannerController.PackingBoardDTO board = TripPlannerController.getPackingBoard(target.Id);
        Assert.areEqual(3, board.items.size(), 'The trip should hold Toothbrush, Charger, and Helmet');
        Packing_Item__c helmet = [SELECT Category__c, Is_Packed__c, Quantity__c FROM Packing_Item__c WHERE Trip__c = :target.Id AND Name = 'Helmet'];
        Assert.areEqual('Gear', helmet.Category__c, 'The category comes from the packing list');
        Assert.isFalse(helmet.Is_Packed__c, 'Added items start unpacked');
        Assert.areEqual(2, board.packingLists.size(), 'Both packing lists are offered');
        Assert.areEqual(0, [SELECT COUNT() FROM Packing_Item__c WHERE Trip__c = :source.Id], 'Other trips are untouched');

        Id addedId = TripPlannerController.addPackingItem(target.Id, 'Adapter', 'Electronics', 2);
        TripPlannerController.setPacked(addedId, true);
        Assert.isTrue([SELECT Is_Packed__c FROM Packing_Item__c WHERE Id = :addedId].Is_Packed__c, 'The new item should be packed');

        TripPlannerController.updatePlaceStatus(place.Id, 'Visited', 4);
        Place_To_Visit__c visited = [SELECT Status__c, Rating__c FROM Place_To_Visit__c WHERE Id = :place.Id];
        Assert.areEqual('Visited', visited.Status__c, 'The place should be marked visited');
        Assert.areEqual(4, visited.Rating__c, 'The rating should be saved');

        TripPlannerController.updateMediaStatus(media.Id, 'Captured');
        Assert.areEqual('Captured', [SELECT Status__c FROM Media__c WHERE Id = :media.Id].Status__c, 'Media status should update');

        Deposited_Account__c wallet = new Deposited_Account__c(Name = 'Wallet');
        insert wallet;
        Assert.areEqual(1, TripPlannerController.getLoggerContext().accounts.size(), 'Active accounts are offered in the logger');
        Id loggedId = TripPlannerController.logTripExpense(
            target.Id,
            12,
            Date.today(),
            'Shopping',
            'Shop',
            'Cash',
            'Gift',
            null,
            null,
            wallet.Id
        );
        Assert.areEqual(1, [SELECT COUNT() FROM Expense__c WHERE Trip__c = :target.Id], 'Logging from the controller should mirror the expense');
        Assert.areEqual(wallet.Id, [SELECT Paid_From_Account__c FROM Expense__c WHERE Trip__c = :target.Id].Paid_From_Account__c, 'The paid-from account is copied to Money');
        Assert.isNotNull(loggedId, 'Logging should return the trip expense id');
    }

    @isTest
    static void shouldRejectIncompleteRequests() {
        assertError(delegate('overview'), 'Trip is required.');
        assertError(delegate('itinerary'), 'Trip is required.');
        assertError(delegate('budget'), 'Trip is required.');
        assertError(delegate('bookings'), 'Trip is required.');
        assertError(delegate('places'), 'Trip is required.');
        assertError(delegate('mediaList'), 'Trip is required.');
        assertError(delegate('packing'), 'Trip is required.');
        assertError(delegate('assign'), 'Choose a booking');
        assertError(delegate('media'), 'Choose a media');
        assertError(delegate('place'), 'Choose a place');
        assertError(delegate('lists-trip'), 'Trip is required.');
        assertError(delegate('lists-none'), 'Choose at least one packing list.');
        assertError(delegate('expense'), 'Choose a trip');
        assertError(delegate('amount'), 'greater than zero');
        assertError(delegate('type'), 'spend type');
        assertError(delegate('item'), 'item name');
        assertError(delegate('packed'), 'packing item');

        Trip__c trip = TripTestDataFactory.createTrip('Missing', Date.today().addDays(20), Date.today().addDays(21), 10, true);
        try {
            TripPlannerController.getTripOverview(trip.Id);
            TripPlannerController.getBudgetSummary(trip.Id);
        } catch (AuraHandledException ex) {
            Assert.fail('A real trip should load. ' + ex.getMessage());
        }
    }

    private static String delegate(String action) {
        Trip__c trip = TripTestDataFactory.createTrip('Err ' + action, Date.today().addDays(30), Date.today().addDays(31), 10, true);
        try {
            if (action == 'overview') {
                TripPlannerController.getTripOverview(null);
            } else if (action == 'itinerary') {
                TripPlannerController.getItinerary(null);
            } else if (action == 'budget') {
                TripPlannerController.getBudgetSummary(null);
            } else if (action == 'bookings') {
                TripPlannerController.getBookings(null);
            } else if (action == 'places') {
                TripPlannerController.getPlaces(null);
            } else if (action == 'mediaList') {
                TripPlannerController.getMedia(null);
            } else if (action == 'packing') {
                TripPlannerController.getPackingBoard(null);
            } else if (action == 'assign') {
                TripPlannerController.assignToDay(null, 'Account', null);
            } else if (action == 'media') {
                TripPlannerController.updateMediaStatus(null, null);
            } else if (action == 'place') {
                TripPlannerController.updatePlaceStatus(null, null, null);
            } else if (action == 'lists-trip') {
                TripPlannerController.addPackingLists(new List<Id>(), null);
            } else if (action == 'lists-none') {
                TripPlannerController.addPackingLists(new List<Id>{ null }, trip.Id);
            } else if (action == 'expense') {
                TripPlannerController.logTripExpense(null, 1, Date.today(), 'Food', null, null, null, null, null, null);
            } else if (action == 'amount') {
                TripPlannerController.logTripExpense(trip.Id, 0, Date.today(), 'Food', null, null, null, null, null, null);
            } else if (action == 'type') {
                TripPlannerController.logTripExpense(trip.Id, 5, Date.today(), null, null, null, null, null, null, null);
            } else if (action == 'item') {
                TripPlannerController.addPackingItem(trip.Id, ' ', 'Misc', 1);
            } else if (action == 'packed') {
                TripPlannerController.setPacked(null, true);
            }
            return '';
        } catch (AuraHandledException ex) {
            return ex.getMessage();
        }
    }

    @isTest
    static void shouldCreateBookingPlaceAndMedia() {
        Trip__c trip = TripTestDataFactory.createTrip('Create', Date.today().addDays(8), Date.today().addDays(9), 100, true);
        Trip_Day__c day = [SELECT Id FROM Trip_Day__c WHERE Trip__c = :trip.Id LIMIT 1];

        Test.startTest();
        Id bookingId = TripPlannerController.createBooking(trip.Id, 'Hotel', 'Hotel', 'H1', 50, 'Tokyo', 'Kyoto', day.Id, 'Stay');
        Id placeId = TripPlannerController.createPlace(trip.Id, 'Temple', 'Must See', 'Sight', day.Id);
        Id mediaId = TripPlannerController.createMedia(trip.Id, 'Gate', 'Photo', 'YouTube', 'Open on the gate', day.Id);
        Test.stopTest();

        Assert.areEqual('Hotel', [SELECT Booking_Type__c FROM Booking__c WHERE Id = :bookingId].Booking_Type__c);
        Assert.areEqual(day.Id, [SELECT Trip_Day__c FROM Place_To_Visit__c WHERE Id = :placeId].Trip_Day__c);
        Assert.areEqual('Photo', [SELECT Format__c FROM Media__c WHERE Id = :mediaId].Format__c);
        Assert.areEqual(2, TripPlannerController.getTripDays(trip.Id).size(), 'Only this trip’s days should be returned');
        Id visaId = TripPlannerController.createSpendType(trip.Id, 'Visas', 2500);
        Assert.areEqual(2500, [SELECT Budget_Amount__c FROM Trip_Spend_Type__c WHERE Id = :visaId].Budget_Amount__c);
        Assert.areEqual('Visas', [SELECT Name FROM Trip_Spend_Type__c WHERE Id = :visaId].Name);
        List<String> names = new List<String>();
        for (Trip_Spend_Type__c spendType : TripPlannerController.getSpendTypes(trip.Id)) {
            names.add(spendType.Name);
        }
        Assert.isTrue(names.contains('Visas'), 'A custom spend type belongs to this trip');

        try {
            TripPlannerController.createBooking(null, null, null, null, null, null, null, null, null);
            Assert.fail('A booking needs a trip and a name');
        } catch (AuraHandledException ex) {
            Assert.isTrue(ex.getMessage().contains('booking'), ex.getMessage());
        }
        try {
            TripPlannerController.createPlace(trip.Id, ' ', null, null, null);
            Assert.fail('A place needs a name');
        } catch (AuraHandledException ex) {
            Assert.isTrue(ex.getMessage().contains('place'), ex.getMessage());
        }
        try {
            TripPlannerController.createMedia(null, 'Gate', null, null, null, null);
            Assert.fail('Media needs a trip');
        } catch (AuraHandledException ex) {
            Assert.isTrue(ex.getMessage().contains('media'), ex.getMessage());
        }
    }

    @isTest
    static void shouldSurfaceValidationAndRejectCrossTripLinks() {
        Trip__c trip = TripTestDataFactory.createTrip('Valid', Date.today().addDays(5), Date.today().addDays(6), 100, true);
        Trip__c other = TripTestDataFactory.createTrip('Other', Date.today().addDays(5), Date.today().addDays(6), 100, true);
        Booking__c foreignBooking = TripTestDataFactory.createBooking(other.Id, 'Train', 'Train', 20, true);

        Test.startTest();
        try {
            TripPlannerController.createBooking(trip.Id, 'Refund', 'Flight', null, -5, null, null, null, null);
            Assert.fail('A negative booking cost should be rejected');
        } catch (AuraHandledException ex) {
            assertError(ex.getMessage(), 'Cost cannot be negative');
        }
        try {
            TripPlannerController.logTripExpense(trip.Id, 10, Date.today(), 'Food', null, null, null, null, foreignBooking.Id, null);
            Assert.fail('A trip expense should not link to another trip’s booking');
        } catch (AuraHandledException ex) {
            assertError(ex.getMessage(), 'different trip');
        }
        try {
            TripPlannerController.createSpendType(trip.Id, 'Visas', -1);
            Assert.fail('A negative spend type budget should be rejected');
        } catch (AuraHandledException ex) {
            assertError(ex.getMessage(), 'negative');
        }
        Test.stopTest();
    }

    @isTest
    static void tripToDosAreTravelToDos() {
        Trip__c trip = TripTestDataFactory.createTrip('Munnar', Date.today().addDays(20), Date.today().addDays(22), 20000, true);

        Test.startTest();
        Id undated = TripPlannerController.addToDo(trip.Id, ' Buy SIM ', null);
        Id dated = TripPlannerController.addToDo(trip.Id, 'Print tickets', Date.today().addDays(1));
        TripPlannerController.setToDoStatus(dated, 'Done');
        Test.stopTest();

        Map<Id, To_Do__c> rows = new Map<Id, To_Do__c>(
            [SELECT Name, Type__c, Status__c, Priority_Start_Date__c FROM To_Do__c WHERE Trip__c = :trip.Id]
        );
        Assert.areEqual('Buy SIM', rows.get(undated).Name, 'Name is trimmed');
        Assert.areEqual(ToDoConstants.TYPE_TRAVEL, rows.get(undated).Type__c, 'Trip to-dos are Travel to-dos');
        Assert.areEqual(Date.today().addDays(17), rows.get(undated).Priority_Start_Date__c, 'Undated to-dos surface 3 days before the trip');
        Assert.areEqual(Date.today(), rows.get(dated).Priority_Start_Date__c, 'Never earlier than today');
        Assert.areEqual(ToDoConstants.STATUS_COMPLETED, rows.get(dated).Status__c, 'Ticking completes the to-do');
        Assert.areEqual(2, TripPlannerController.getToDos(trip.Id).size(), 'Both are listed on the trip');
    }

    private static void assertError(String message, String expectedFragment) {
        Assert.isTrue(message.contains(expectedFragment), 'Expected "' + expectedFragment + '" but got "' + message + '"');
    }
}