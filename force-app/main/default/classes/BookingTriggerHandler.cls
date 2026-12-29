/**
 * Defaults Booking spend type from the booking type when the user leaves it blank.
 */
public with sharing class BookingTriggerHandler {
    /**
     * Sets Spend Type from Booking Type when Spend Type is empty.
     *
     * @param records Bookings being inserted or updated.
     */
    public static void applyDefaultSpendType(List<Booking__c> records) {
        if (records == null) {
            return;
        }
        TripSpendTypeService.applyBookings(records);
    }
}