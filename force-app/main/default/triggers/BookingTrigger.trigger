trigger BookingTrigger on Booking__c(before insert, before update, after insert, after update) {
    if (Trigger.isBefore) {
        BookingTriggerHandler.applyDefaultSpendType(Trigger.new);
    } else {
        TripAutomationService.syncBookingExpenses(Trigger.new, Trigger.oldMap);
    }
}