/**
 * Trigger handler for Trip__c. Keeps generated Trip Day records aligned with the trip dates or planned days and
 * seeds spend types.
 */
public with sharing class TripTriggerHandler {
    private static final String NAME_SUFFIX = ' Trip';
    private static final Integer NAME_MAX_LENGTH = 80;

    /**
     * Names the trip after its destination and keeps the dates and Planned_Days__c consistent. A start date without
     * an end date gets an end date from the planned days, a planned-days change on a dated trip moves the end date,
     * clearing the start date clears the end date, and a dated trip always stores its length in Planned_Days__c.
     *
     * @param records Trips about to be saved.
     * @param oldRecords Prior values keyed by Id, or null on insert.
     */
    public static void handleBeforeSave(List<Trip__c> records, Map<Id, Trip__c> oldRecords) {
        if (records == null) {
            return;
        }
        for (Trip__c trip : records) {
            if (String.isNotBlank(trip.Destination__c)) {
                trip.Name = tripName(trip.Destination__c);
            }
            Trip__c previous = oldRecords == null ? null : oldRecords.get(trip.Id);
            Boolean datesChanged = previous == null
                || trip.Start_Date__c != previous.Start_Date__c
                || trip.End_Date__c != previous.End_Date__c;
            Boolean plannedChanged = previous != null && trip.Planned_Days__c != previous.Planned_Days__c;

            if (trip.Start_Date__c == null) {
                if (previous != null && previous.Start_Date__c != null && trip.End_Date__c == previous.End_Date__c) {
                    trip.End_Date__c = null;
                }
                continue;
            }
            Integer planned = trip.Planned_Days__c == null || trip.Planned_Days__c < 1 ? 1 : trip.Planned_Days__c.intValue();
            if (trip.End_Date__c == null) {
                trip.End_Date__c = trip.Start_Date__c.addDays(planned - 1);
            } else if (plannedChanged && !datesChanged) {
                trip.End_Date__c = trip.Start_Date__c.addDays(planned - 1);
            }
            if (trip.End_Date__c >= trip.Start_Date__c) {
                trip.Planned_Days__c = trip.Start_Date__c.daysBetween(trip.End_Date__c) + 1;
            }
        }
    }

    /**
     * Creates the trip days for a new trip (dated, or undated from Planned_Days__c), plus the standard spend types.
     *
     * @param records Newly inserted trips.
     */
    public static void handleAfterInsert(List<Trip__c> records) {
        Set<Id> tripIds = collectIds(records);
        TripDayGeneratorService.syncDays(tripIds);
        TripSpendTypeService.createDefaults(tripIds);
    }

    /**
     * Regenerates Trip Days when the start date, end date, or planned days change.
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
            if (
                trip.Start_Date__c != previous.Start_Date__c ||
                trip.End_Date__c != previous.End_Date__c ||
                trip.Planned_Days__c != previous.Planned_Days__c
            ) {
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

    /**
     * @param destination Where the trip goes.
     * @return The destination followed by Trip, for example Goa Trip. A destination already ending in Trip is kept.
     */
    @TestVisible
    private static String tripName(String destination) {
        String place = destination.normalizeSpace();
        String name = place.toLowerCase().endsWith(NAME_SUFFIX.toLowerCase()) ? place : place + NAME_SUFFIX;
        if (name.length() <= NAME_MAX_LENGTH) {
            return name;
        }
        return place.left(NAME_MAX_LENGTH - NAME_SUFFIX.length()).trim() + NAME_SUFFIX;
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