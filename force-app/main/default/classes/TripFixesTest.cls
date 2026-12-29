@IsTest
private class TripFixesTest {
    private static Trip__c trip(String name) {
        return TripTestDataFactory.createTrip(name, Date.today().addDays(20), Date.today().addDays(23), 50000, true);
    }

    private static List<Trip_Expense__c> autoExpenses(Id bookingId) {
        return [
            SELECT Amount__c, Paid_From_Account__c, Linked_Expense__r.Paid_From_Account__c
            FROM Trip_Expense__c
            WHERE Booking__c = :bookingId AND Auto_From_Booking__c = TRUE
        ];
    }

    @IsTest
    static void costAddedAfterPayingCreatesTheExpenseAndZeroRemovesIt() {
        Trip__c t = trip('Coorg');
        Booking__c booking = TripTestDataFactory.createBooking(t.Id, 'Homestay', 'Hotel', null, false);
        booking.Payment_Status__c = 'Paid';
        insert booking;
        System.assertEquals(0, autoExpenses(booking.Id).size(), 'No cost yet, nothing to log');

        update new Booking__c(Id = booking.Id, Cost__c = 6000);
        System.assertEquals(6000, autoExpenses(booking.Id)[0].Amount__c, 'Adding the cost later logs it');

        update new Booking__c(Id = booking.Id, Cost__c = 0);
        System.assertEquals(0, autoExpenses(booking.Id).size(), 'Re-pricing to 0 removes the expense instead of failing');
    }

    @IsTest
    static void accountChangeReachesTripExpenseAndMoney() {
        Deposited_Account__c hdfc = new Deposited_Account__c(Name = 'HDFC', Active__c = true);
        Deposited_Account__c icici = new Deposited_Account__c(Name = 'ICICI', Active__c = true);
        insert new List<Deposited_Account__c>{ hdfc, icici };
        Trip__c t = trip('Munnar');
        Booking__c booking = TripTestDataFactory.createBooking(t.Id, 'Bus', 'Train', 900, false);
        booking.Payment_Status__c = 'Paid';
        booking.Paid_From_Account__c = hdfc.Id;
        insert booking;
        System.assertEquals(hdfc.Id, autoExpenses(booking.Id)[0].Paid_From_Account__c, 'The booking account is copied');

        Test.startTest();
        update new Booking__c(Id = booking.Id, Paid_From_Account__c = icici.Id);
        Test.stopTest();
        Trip_Expense__c expense = autoExpenses(booking.Id)[0];
        System.assertEquals(icici.Id, expense.Paid_From_Account__c);
        System.assertEquals(icici.Id, expense.Linked_Expense__r.Paid_From_Account__c, 'Money shows the new account');
    }

    @IsTest
    static void manualDepositDoesNotBlockAndUnpaidRemovesAutoExpense() {
        Trip__c t = trip('Gokarna');
        Booking__c booking = TripTestDataFactory.createBooking(t.Id, 'Beach hut', 'Hotel', 5000, true);
        Trip_Expense__c deposit = TripTestDataFactory.createTripExpense(t.Id, 1000, 'Stay', false);
        deposit.Booking__c = booking.Id;
        insert deposit;

        update new Booking__c(Id = booking.Id, Payment_Status__c = 'Paid');
        System.assertEquals(1, autoExpenses(booking.Id).size(), 'A manual deposit no longer stops the auto expense');

        update new Booking__c(Id = booking.Id, Payment_Status__c = 'Unpaid');
        System.assertEquals(0, autoExpenses(booking.Id).size(), 'Setting back to unpaid removes it');
        System.assertEquals(1, [SELECT COUNT() FROM Trip_Expense__c WHERE Id = :deposit.Id], 'The manual deposit stays');
    }

    @IsTest
    static void refundedBookingsAreNotBooked() {
        Trip__c t = trip('Alleppey');
        Booking__c kept = TripTestDataFactory.createBooking(t.Id, 'Houseboat', 'Hotel', 8000, true);
        Booking__c refunded = TripTestDataFactory.createBooking(t.Id, 'Cancelled hotel', 'Hotel', 3000, false);
        refunded.Payment_Status__c = 'Refunded';
        insert refunded;
        System.assertEquals(8000, [SELECT Booked_Cost__c FROM Trip__c WHERE Id = :t.Id].Booked_Cost__c);
        System.assertEquals(8000, TripExpenseSelector.selectBookedByType(t.Id).get('Stay'));
        System.assertNotEquals(null, kept.Id);
    }

    @IsTest
    static void markPaidPickerOffersActiveAccounts() {
        Deposited_Account__c hdfc = new Deposited_Account__c(Name = 'HDFC', Active__c = true);
        insert hdfc;
        Trip__c t = trip('Hampi');
        Booking__c booking = TripTestDataFactory.createBooking(t.Id, 'Guide', 'Tour', 1500, true);

        List<RecordActionController.Option> options = RecordActionController.getOptions(booking.Id, 'booking.paid');
        System.assertEquals('', options[0].value, 'First choice keeps the current account');
        RecordActionController.run(booking.Id, 'booking.paid', hdfc.Id);
        Booking__c saved = [SELECT Payment_Status__c, Paid_From_Account__c FROM Booking__c WHERE Id = :booking.Id];
        System.assertEquals('Paid', saved.Payment_Status__c);
        System.assertEquals(hdfc.Id, saved.Paid_From_Account__c);
    }

    @IsTest
    static void newTripsGetSpendTypesAndMovedTripsKeepTheirSchedule() {
        Trip__c t = trip('Shillong');
        System.assertEquals(TripSpendTypeService.DEFAULT_NAMES.size(), [SELECT COUNT() FROM Trip_Spend_Type__c WHERE Trip__c = :t.Id]);

        Trip_Day__c dayTwo = [SELECT Id FROM Trip_Day__c WHERE Trip__c = :t.Id AND Day_Number__c = 2];
        Booking__c booking = TripTestDataFactory.createBooking(t.Id, 'Cab', 'Car Rental', 2000, false);
        booking.Trip_Day__c = dayTwo.Id;
        insert booking;

        update new Trip__c(Id = t.Id, Start_Date__c = Date.today().addDays(40), End_Date__c = Date.today().addDays(43));

        Trip_Day__c moved = [SELECT Day_Date__c, Day_Number__c FROM Trip_Day__c WHERE Id = :dayTwo.Id];
        System.assertEquals(Date.today().addDays(41), moved.Day_Date__c, 'Day 2 moves with the trip');
        System.assertEquals(dayTwo.Id, [SELECT Trip_Day__c FROM Booking__c WHERE Id = :booking.Id].Trip_Day__c, 'The booking stays on day 2');
        System.assertEquals(4, [SELECT COUNT() FROM Trip_Day__c WHERE Trip__c = :t.Id]);
    }

    @IsTest
    static void pastPlanningTripsComplete() {
        Trip__c t = TripTestDataFactory.createTrip('Ziro', Date.today().addDays(-6), Date.today().addDays(-2), 0, false);
        t.Status__c = 'Planning';
        insert t;
        TripAutomationService.updateStatuses(Date.today());
        System.assertEquals('Completed', [SELECT Status__c FROM Trip__c WHERE Id = :t.Id].Status__c);
    }

    @IsTest
    static void untickingKeepsPriorityAndProgress() {
        Trip__c t = trip('Tawang');
        To_Do__c todo = new To_Do__c(
            Trip__c = t.Id,
            Name = 'Permit',
            Type__c = ToDoConstants.TYPE_TRAVEL,
            Source__c = ToDoConstants.SOURCE_MANUAL,
            Status__c = ToDoConstants.STATUS_PRIORITIZED,
            Is_Priority__c = true,
            Priority_Start_Date__c = Date.today()
        );
        insert todo;
        TripPlannerController.setToDoStatus(todo.Id, 'Done');
        TripPlannerController.setToDoStatus(todo.Id, 'Open');
        System.assertEquals(ToDoConstants.STATUS_PRIORITIZED, [SELECT Status__c FROM To_Do__c WHERE Id = :todo.Id].Status__c);
    }

    @IsTest
    static void recapUsesTheTripsOwnSpendTypes() {
        Trip__c t = trip('Spiti');
        Id visas = TripSpendTypeService.ensureOne(t.Id, 'Visas');
        Trip_Expense__c expense = TripTestDataFactory.createTripExpense(t.Id, 4000, 'Misc', false);
        expense.Trip_Spend_Type__c = visas;
        insert expense;
        TripRecapController.RecapDTO recap = TripRecapController.getRecap(t.Id);
        System.assertEquals('Visas', recap.bySpendType[0].label);
    }

    @IsTest
    static void loggerListsTheTripInProgressFirst() {
        Trip__c later = trip('Later');
        Trip__c now = TripTestDataFactory.createTrip('Now', Date.today().addDays(-1), Date.today().addDays(2), 0, true);
        System.assertEquals(now.Id, TripSelector.selectTripsForLogging(10)[0].Id);
        System.assertNotEquals(null, later.Id);
    }
}