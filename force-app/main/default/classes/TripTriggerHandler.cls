/**
 * Trigger handler for Trip__c. Keeps generated Trip Day records aligned with the trip dates and seeds spend types.
 */
public with sharing class TripTriggerHandler {
    /**
     * Creates one Trip Day for each date on a new trip, plus the standard spend types.
     *
     * @param records Newly inserted trips.
     */
    public static void handleAfterInsert(List<Trip__c> records) {
        Set<Id> tripIds = collectIds(records);
        TripDayGeneratorService.syncDays(tripIds);
        TripSpendTypeService.createDefaults(tripIds);
    }

    /**
     * Regenerates Trip Days when the start or end date changes.
     *
     * @param records Updated trips.
     * @param oldRecords Prior values keyed by Id.
     */
    public static void handleAfterUpdate(List<Trip__c> records, Map<Id, Trip__c> oldRecords) {
        if (records == null || oldRecords == null) {
            return;
        }
        Set<Id> changedTripIds = new Set<Id>();
        for (Trip__c trip : records) {
            Trip__c previous = oldRecords.get(trip.Id);
            if (previous == null) {
                continue;
            }
            if (trip.Start_Date__c != previous.Start_Date__c || trip.End_Date__c != previous.End_Date__c) {
                changedTripIds.add(trip.Id);
            }
        }
        TripDayGeneratorService.syncDays(changedTripIds);
    }

    /**
     * Removes the monthly expenses mirrored from this trip's expenses before the cascade delete.
     *
     * @param tripIds Trips about to be deleted.
     */
    public static void handleBeforeDelete(Set<Id> tripIds) {
        TripExpenseSyncService.removeMirrorsForTrips(tripIds);
    }

    /**
     * Restores the mirrored monthly expenses when a trip comes back from the recycle bin.
     *
     * @param tripIds Trips that were undeleted.
     */
    public static void handleAfterUndelete(Set<Id> tripIds) {
        TripExpenseSyncService.restoreMirrorsForTrips(tripIds);
    }

    private static Set<Id> collectIds(List<Trip__c> records) {
        Set<Id> tripIds = new Set<Id>();
        if (records == null) {
            return tripIds;
        }
        for (Trip__c trip : records) {
            if (trip.Id != null) {
                tripIds.add(trip.Id);
            }
        }
        return tripIds;
    }
}