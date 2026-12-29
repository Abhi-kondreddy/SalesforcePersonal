// Gives every existing trip its own spend types and links current bookings and expenses to them.
List<Trip__c> trips = [SELECT Id FROM Trip__c];
Set<Id> tripIds = new Map<Id, Trip__c>(trips).keySet();
TripSpendTypeService.ensureDefaults(tripIds);

List<Booking__c> bookings = [
    SELECT Id, Trip__c, Booking_Type__c, Spend_Type__c, Trip_Spend_Type__c
    FROM Booking__c
    WHERE Trip_Spend_Type__c = NULL
];
TripSpendTypeService.applyBookings(bookings);
if (!bookings.isEmpty()) {
    update bookings;
}

List<Trip_Expense__c> expenses = [
    SELECT Id, Trip__c, Spend_Type__c, Trip_Spend_Type__c
    FROM Trip_Expense__c
    WHERE Trip_Spend_Type__c = NULL
];
TripSpendTypeService.applyExpenses(expenses);
if (!expenses.isEmpty()) {
    update expenses;
}
System.debug('Spend types ready for ' + tripIds.size() + ' trips');
