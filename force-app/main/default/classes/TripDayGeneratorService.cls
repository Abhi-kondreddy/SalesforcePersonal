/**
 * Keeps one Trip_Day__c per day number for each trip. A trip without dates gets Planned_Days__c undated days so it
 * can be planned as Day 1, Day 2, and so on. Once the trip has dates, Day N is dated Start_Date__c + (N - 1), so
 * moving the trip re-dates every day in place and its bookings, places, and media stay on the same day of the trip.
 * Growing the trip adds days at the end; shrinking it removes days from the end.
 */
public with sharing class TripDayGeneratorService {
    /**
     * Rebuilds trip days for the given trips.
     *
     * @param tripIds Trips whose dates or planned days should be reflected as Trip Day records.
     */
    public static void syncDays(Set<Id> tripIds) {
        if (tripIds == null || tripIds.isEmpty()) {
            return;
        }

        List<Trip__c> trips = [
            SELECT Id, Start_Date__c, End_Date__c, Planned_Days__c
            FROM Trip__c
            WHERE Id IN :tripIds
        ];
        Map<Id, List<Trip_Day__c>> daysByTrip = new Map<Id, List<Trip_Day__c>>();
        for (Trip_Day__c day : [
            SELECT Id, Name, Trip__c, Day_Date__c, Day_Number__c, Day_Key__c
            FROM Trip_Day__c
            WHERE Trip__c IN :tripIds
            ORDER BY Day_Number__c ASC, CreatedDate ASC
        ]) {
            if (!daysByTrip.containsKey(day.Trip__c)) {
                daysByTrip.put(day.Trip__c, new List<Trip_Day__c>());
            }
            daysByTrip.get(day.Trip__c).add(day);
        }

        List<Trip_Day__c> toInsert = new List<Trip_Day__c>();
        List<Trip_Day__c> toUpdate = new List<Trip_Day__c>();
        List<Trip_Day__c> toDelete = new List<Trip_Day__c>();

        for (Trip__c trip : trips) {
            Integer dayCount = dayCount(trip);
            Map<Integer, Trip_Day__c> existingByNumber = new Map<Integer, Trip_Day__c>();
            List<Trip_Day__c> existingDays = daysByTrip.containsKey(trip.Id)
                ? daysByTrip.get(trip.Id)
                : new List<Trip_Day__c>();
            for (Trip_Day__c day : existingDays) {
                Integer dayNumber = day.Day_Number__c == null ? null : day.Day_Number__c.intValue();
                if (dayNumber == null || dayNumber < 1 || dayNumber > dayCount || existingByNumber.containsKey(dayNumber)) {
                    toDelete.add(day);
                } else {
                    existingByNumber.put(dayNumber, day);
                }
            }

            for (Integer dayNumber = 1; dayNumber <= dayCount; dayNumber++) {
                Date dayDate = trip.Start_Date__c == null ? null : trip.Start_Date__c.addDays(dayNumber - 1);
                String dayName = dayName(dayNumber, dayDate);
                String dayKey = dayKey(trip.Id, dayNumber);
                Trip_Day__c existing = existingByNumber.get(dayNumber);
                if (existing == null) {
                    toInsert.add(
                        new Trip_Day__c(
                            Trip__c = trip.Id,
                            Name = dayName,
                            Day_Date__c = dayDate,
                            Day_Number__c = dayNumber,
                            Day_Key__c = dayKey
                        )
                    );
                } else if (existing.Day_Date__c != dayDate || existing.Name != dayName || existing.Day_Key__c != dayKey) {
                    toUpdate.add(
                        new Trip_Day__c(Id = existing.Id, Name = dayName, Day_Date__c = dayDate, Day_Key__c = dayKey)
                    );
                }
            }
        }

        if (!toDelete.isEmpty()) {
            delete toDelete;
        }
        if (!toUpdate.isEmpty()) {
            update toUpdate;
        }
        if (!toInsert.isEmpty()) {
            insert toInsert;
        }
    }

    /**
     * @param tripId Parent trip.
     * @param dayNumber 1-based day of the trip.
     * @return External id that allows one day per trip per day number.
     */
    public static String dayKey(Id tripId, Integer dayNumber) {
        return tripId + '-D' + dayNumber;
    }

    private static Integer dayCount(Trip__c trip) {
        if (trip.Start_Date__c != null && trip.End_Date__c != null) {
            return trip.Start_Date__c.daysBetween(trip.End_Date__c) + 1;
        }
        return trip.Planned_Days__c == null ? 0 : trip.Planned_Days__c.intValue();
    }

    private static String dayName(Integer dayNumber, Date dayDate) {
        return dayDate == null ? 'Day ' + dayNumber : 'Day ' + dayNumber + ' - ' + String.valueOf(dayDate);
    }
}
