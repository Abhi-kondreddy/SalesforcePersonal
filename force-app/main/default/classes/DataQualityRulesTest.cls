@IsTest
private class DataQualityRulesTest {
    @IsTest
    static void rejectsNegativeAndOutOfRangeFitnessValues() {
        FitnessTestDataFactory.createGoal(80.0, 72.0, true);

        System.assertEquals(
            'Weight and BMI must be greater than zero, and body fat and muscle rate must be between 0% and 100%.',
            insertError(new Weight_Log__c(Log_Date__c = Date.today(), Weight__c = 80, Body_Fat_Percent__c = 140))
        );
        System.assertEquals(
            'Duration must be greater than zero, and distance and calories burned cannot be negative.',
            insertError(new Cardio_Log__c(Log_Date__c = Date.today(), Activity_Type__c = 'Running', Duration_Minutes__c = 30, Distance__c = -1))
        );
        System.assertEquals(
            'Target date must be after the start date.',
            insertError(
                new Fitness_Goal__c(
                    Name = 'Backwards goal',
                    Goal_Type__c = 'Weight Loss',
                    Weight_Unit__c = 'kg',
                    Active__c = false,
                    Start_Weight__c = 80,
                    Target_Weight__c = 75,
                    Start_Date__c = Date.today(),
                    Target_Date__c = Date.today().addDays(-1)
                )
            )
        );
        System.assertEquals('', insertError(new Weight_Log__c(Log_Date__c = Date.today(), Weight__c = 79.5)), 'Blank optional measurements are allowed');
    }

    @IsTest
    static void rejectsNegativeBudgetsAndCrossTripLinks() {
        Trip__c tripA = TripTestDataFactory.createTrip('Goa', Date.today().addDays(5), Date.today().addDays(7), 1000, true);
        Trip__c tripB = TripTestDataFactory.createTrip('Leh', Date.today().addDays(20), Date.today().addDays(25), 1000, true);
        Booking__c bookingB = TripTestDataFactory.createBooking(tripB.Id, 'Hotel', 'Hotel', 300, true);

        System.assertEquals('Budget cannot be negative.', insertError(TripTestDataFactory.createTrip('Bad', Date.today(), Date.today(), -5, false)));
        System.assertEquals('Monthly budget cannot be negative.', insertError(new Expense_Category__c(Name = 'Bad', Monthly_Budget__c = -1)));

        Trip_Expense__c crossTrip = TripTestDataFactory.createTripExpense(tripA.Id, 50, 'Food', false);
        crossTrip.Booking__c = bookingB.Id;
        System.assertEquals('Choose a booking from this trip.', insertError(crossTrip));
    }

    private static String insertError(SObject record) {
        try {
            insert record;
            return '';
        } catch (DmlException ex) {
            return ex.getDmlMessage(0);
        }
    }
}