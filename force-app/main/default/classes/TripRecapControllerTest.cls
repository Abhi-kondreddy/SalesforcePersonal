@isTest
private class TripRecapControllerTest {
    @isTest
    static void recapTotalsSpendAndProgress() {
        Date today = Date.today();
        Trip__c trip = TripTestDataFactory.createTrip('Coorg', today.addDays(-4), today.addDays(-1), 10000, false);
        trip.Status__c = 'Completed';
        insert trip;
        insert new List<Trip_Expense__c>{
            TripTestDataFactory.createTripExpense(trip.Id, 9000, 'Stay', false),
            TripTestDataFactory.createTripExpense(trip.Id, 3000, 'Food', false)
        };
        List<To_Do__c> todos = new List<To_Do__c>();
        for (String status : new List<String>{ ToDoConstants.STATUS_COMPLETED, ToDoConstants.STATUS_NEW, ToDoConstants.STATUS_CANCELLED }) {
            todos.add(new To_Do__c(
                Trip__c = trip.Id,
                Name = status,
                Type__c = ToDoConstants.TYPE_TRAVEL,
                Status__c = status,
                Priority_Start_Date__c = today
            ));
        }
        insert todos;

        Test.startTest();
        TripRecapController.RecapDTO recap = TripRecapController.getRecap(trip.Id);
        Test.stopTest();

        Assert.isTrue(recap.isOver, 'Completed trip is over');
        Assert.areEqual(12000, recap.totalSpent, 'Spend totals the trip expenses');
        Assert.areEqual(-2000, recap.variance, 'Over budget shows as negative variance');
        Assert.areEqual(120, recap.budgetUsedPercent, 'Budget used percent');
        Assert.areEqual(4, recap.days, 'Four-day trip');
        Assert.areEqual(3000, recap.spendPerDay, 'Spend per day');
        Assert.areEqual('Stay', recap.bySpendType[0].label, 'Largest spend type comes first');
        Assert.areEqual(75, recap.bySpendType[0].share, 'Stay is three quarters of spend');
        Assert.areEqual(9000, recap.topExpenses[0].Amount__c, 'Biggest expense first');
        Assert.areEqual(1, recap.todosDone, 'One to-do completed');
        Assert.areEqual(2, recap.todosTotal, 'Cancelled to-dos are not counted');
    }

    @isTest
    static void missingTripIsRejected() {
        try {
            TripRecapController.getRecap(null);
            Assert.fail('Expected an error');
        } catch (AuraHandledException ex) {
            Assert.areEqual('Trip is required.', ex.getMessage(), 'Clear message');
        }
    }
}