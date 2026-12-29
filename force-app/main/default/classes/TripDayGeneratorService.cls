/**
 * Creates, renumbers, and removes Trip_Day__c rows so a trip has one day for each date from start through end.
 * When a trip is moved to new dates but keeps its length, the existing days move with it so their bookings, places,
 * and shots stay scheduled on the same day of the trip.
 */
public with sharing class TripDayGeneratorService {
    /**
     * Rebuilds trip days for the given trips. Existing days outside the date range are deleted.
     *
     * @param tripIds Trips whose start or end date should be reflected as Trip Day records.
     */
    public static void syncDays(Set<Id> tripIds) {
        if (tripIds == null || tripIds.isEmpty()) {
            return;
        }

        List<Trip__c> trips = [
            SELECT Id, Start_Date__c, End_Date__c
            FROM Trip__c
            WHERE Id IN :tripIds AND Start_Date__c != NULL AND End_Date__c != NULL
        ];
        Map<Id, List<Trip_Day__c>> daysByTrip = new Map<Id, List<Trip_Day__c>>();
        for (Trip_Day__c day : [
            SELECT Id, Name, Trip__c, Day_Date__c, Day_Number__c
            FROM Trip_Day__c
            WHERE Trip__c IN :tripIds
        ]) {
            if (!daysByTrip.containsKey(day.Trip__c)) {
                daysByTrip.put(day.Trip__c, new List<Trip_Day__c>());
            }
            daysByTrip.get(day.Trip__c).add(day);
        }

        List<Trip_Day__c> toInsert = new List<Trip_Day__c>();
        List<Trip_Day__c> toUpdate = new List<Trip_Day__c>();
        List<Trip_Day__c> toDelete = new List<Trip_Day__c>();

        List<Trip_Day__c> moved = new List<Trip_Day__c>();
        for (Trip__c trip : trips) {
            if (moveDays(trip, daysByTrip.get(trip.Id), moved)) {
                continue;
            }
            Map<Date, Trip_Day__c> existingByDate = new Map<Date, Trip_Day__c>();
            if (daysByTrip.containsKey(trip.Id)) {
                for (Trip_Day__c day : daysByTrip.get(trip.Id)) {
                    existingByDate.put(day.Day_Date__c, day);
                }
            }

            Set<Date> wantedDates = new Set<Date>();
            Integer dayNumber = 1;
            for (Date cursor = trip.Start_Date__c; cursor <= trip.End_Date__c; cursor = cursor.addDays(1)) {
                wantedDates.add(cursor);
                String dayName = 'Day ' + dayNumber + ' - ' + String.valueOf(cursor);
                Trip_Day__c existing = existingByDate.get(cursor);
                if (existing == null) {
                    toInsert.add(
                        new Trip_Day__c(
                            Trip__c = trip.Id,
                            Name = dayName,
                            Day_Date__c = cursor,
                            Day_Number__c = dayNumber,
                            Day_Key__c = trip.Id + '-' + String.valueOf(cursor)
                        )
                    );
                } else if (existing.Day_Number__c != dayNumber || existing.Name != dayName) {
                    toUpdate.add(new Trip_Day__c(Id = existing.Id, Name = dayName, Day_Number__c = dayNumber));
                }
                dayNumber++;
            }

            for (Date existingDate : existingByDate.keySet()) {
                if (!wantedDates.contains(existingDate)) {
                    toDelete.add(existingByDate.get(existingDate));
                }
            }
        }

        if (!moved.isEmpty()) {
            List<Trip_Day__c> parked = new List<Trip_Day__c>();
            for (Trip_Day__c day : moved) {
                parked.add(new Trip_Day__c(Id = day.Id, Day_Key__c = day.Id));
            }
            update parked;
            update moved;
        }
        if (!toDelete.isEmpty()) {
            delete toDelete;
        }
        if (!toInsert.isEmpty()) {
            insert toInsert;
        }
        if (!toUpdate.isEmpty()) {
            update toUpdate;
        }
    }

    /**
     * Re-dates a moved trip's days in place when the trip kept the same number of days.
     *
     * @param trip Trip with its new dates.
     * @param days Existing days, or null.
     * @param moved Collects the re-dated days.
     * @return True when the days were moved.
     */
    private static Boolean moveDays(Trip__c trip, List<Trip_Day__c> days, List<Trip_Day__c> moved) {
        Integer length = trip.Start_Date__c.daysBetween(trip.End_Date__c) + 1;
        if (days == null || days.size() != length) {
            return false;
        }
        Date firstExisting;
        for (Trip_Day__c day : days) {
            if (firstExisting == null || day.Day_Date__c < firstExisting) {
                firstExisting = day.Day_Date__c;
            }
        }
        if (firstExisting == trip.Start_Date__c) {
            return false;
        }
        for (Trip_Day__c day : days) {
            Integer offset = firstExisting.daysBetween(day.Day_Date__c);
            Date newDate = trip.Start_Date__c.addDays(offset);
            moved.add(new Trip_Day__c(
                Id = day.Id,
                Day_Date__c = newDate,
                Day_Number__c = offset + 1,
                Name = 'Day ' + (offset + 1) + ' - ' + String.valueOf(newDate),
                Day_Key__c = trip.Id + '-' + String.valueOf(newDate)
            ));
        }
        return true;
    }
}