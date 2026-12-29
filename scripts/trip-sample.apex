// Sample trip for the Trip Planner. Safe to run more than once: it only inserts when Kyoto Sample is missing.
List<Trip__c> existing = [SELECT Id FROM Trip__c WHERE Name = 'Kyoto Sample' LIMIT 1];
if (!existing.isEmpty()) {
    System.debug('Kyoto Sample already exists: ' + existing[0].Id);
} else {
    Trip__c trip = new Trip__c(
        Name = 'Kyoto Sample',
        Destination__c = 'Kyoto',
        Start_Date__c = Date.today(),
        End_Date__c = Date.today().addDays(2),
        Status__c = 'In Progress',
        Traveler_Count__c = 1,
        Total_Budget__c = 80000
    );
    insert trip;
    Trip_Day__c today = [SELECT Id FROM Trip_Day__c WHERE Trip__c = :trip.Id AND Day_Date__c = TODAY LIMIT 1];
    insert new Booking__c(
        Trip__c = trip.Id,
        Trip_Day__c = today.Id,
        Name = 'Shinkansen to Kyoto',
        Booking_Type__c = 'Train',
        Confirmation_Number__c = 'JR-2048',
        Start_Date_Time__c = Datetime.now(),
        From_Location__c = 'Tokyo',
        To_Location__c = 'Kyoto',
        Cost__c = 14000,
        Payment_Status__c = 'Paid',
        Cancellation_Deadline__c = Date.today().addDays(1)
    );
    insert new Place_To_Visit__c(
        Trip__c = trip.Id,
        Trip_Day__c = today.Id,
        Name = 'Fushimi Inari',
        Category__c = 'Sight',
        Priority__c = 'Must See',
        Status__c = 'Scheduled',
        Map_Link__c = 'https://maps.google.com/?q=Fushimi+Inari'
    );
    insert new Content_Shot__c(
        Trip__c = trip.Id,
        Trip_Day__c = today.Id,
        Name = 'Torii walk',
        Format__c = 'Short/Reel',
        Platform__c = 'Instagram',
        Hook__c = 'Start on the first gate',
        Best_Time_To_Shoot__c = 'Golden hour',
        Status__c = 'Planned'
    );
    insert new Packing_Item__c(Trip__c = trip.Id, Name = 'Passport', Category__c = 'Documents', Quantity__c = 1);
    insert new Trip_Expense__c(
        Trip__c = trip.Id,
        Amount__c = 1800,
        Expense_Date__c = Date.today(),
        Spend_Type__c = 'Food',
        Merchant__c = 'Nishiki Market',
        Payment_Method__c = 'Cash',
        Notes__c = 'Lunch'
    );
    System.debug('Created Kyoto Sample ' + trip.Id);
}
