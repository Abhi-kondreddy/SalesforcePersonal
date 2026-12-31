/**
 * Selector for Trip__c and the records that hang off a trip.
 */
public inherited sharing class TripSelector {
    /**
     * Trips that have not ended and are not cancelled, soonest first, then trips still being planned without dates.
     *
     * @param maxRows Maximum trips to return.
     * @return Upcoming trips with budget and progress fields.
     */
    public static List<Trip__c> selectUpcoming(Integer maxRows) {
        Integer rowLimit = normalizeLimit(maxRows);
        return [
            SELECT
                Id,
                Name,
                Destination__c,
                Start_Date__c,
                End_Date__c,
                Status__c,
                Traveler_Count__c,
                Total_Budget__c,
                Total_Spent__c,
                Booked_Cost__c,
                Budget_Remaining__c,
                Budget_Used_Percent__c,
                Days_Until_Start__c,
                Duration_Days__c,
                Planned_Days__c,
                Trip_Type__c,
                Places_Count__c,
                Places_Visited__c,
                Media_Planned__c,
                Media_Done__c,
                Items_Packed__c
            FROM Trip__c
            WHERE Status__c != 'Cancelled' AND (End_Date__c >= TODAY OR End_Date__c = NULL)
            WITH USER_MODE
            ORDER BY Start_Date__c ASC NULLS LAST, Name ASC
            LIMIT :rowLimit
        ];
    }

    /**
     * Loads one trip with the fields the record page header needs.
     *
     * @param tripId Trip Id.
     * @return Matching trip, or an empty list.
     */
    public static List<Trip__c> selectById(Id tripId) {
        return [
            SELECT
                Id,
                Name,
                Destination__c,
                Start_Date__c,
                End_Date__c,
                Status__c,
                Traveler_Count__c,
                Total_Budget__c,
                Total_Spent__c,
                Booked_Cost__c,
                Budget_Remaining__c,
                Budget_Used_Percent__c,
                Days_Until_Start__c,
                Duration_Days__c,
                Planned_Days__c,
                Trip_Type__c,
                Places_Count__c,
                Places_Visited__c,
                Media_Planned__c,
                Media_Done__c,
                Items_Packed__c,
                Notes__c
            FROM Trip__c
            WHERE Id = :tripId
            WITH USER_MODE
            LIMIT 1
        ];
    }

    /**
     * @param tripId Parent trip Id.
     * @return Trip days in day order.
     */
    public static List<Trip_Day__c> selectDays(Id tripId) {
        return [
            SELECT Id, Name, Day_Date__c, Day_Number__c, Notes__c
            FROM Trip_Day__c
            WHERE Trip__c = :tripId
            WITH USER_MODE
            ORDER BY Day_Number__c ASC
        ];
    }

    /**
     * @param tripId Parent trip Id.
     * @return Bookings ordered by start time.
     */
    public static List<Booking__c> selectBookings(Id tripId) {
        return [
            SELECT
                Id,
                Name,
                Booking_Type__c,
                Confirmation_Number__c,
                Start_Date_Time__c,
                End_Date_Time__c,
                From_Location__c,
                To_Location__c,
                Cost__c,
                Payment_Status__c,
                Cancellation_Deadline__c,
                Days_To_Cancel__c,
                Booking_Link__c,
                Spend_Type__c,
                Trip_Day__c,
                Notes__c
            FROM Booking__c
            WHERE Trip__c = :tripId
            WITH USER_MODE
            ORDER BY Start_Date_Time__c ASC NULLS LAST, Name ASC
        ];
    }

    /**
     * @param tripId Parent trip Id.
     * @return Places ordered by planned time.
     */
    public static List<Place_To_Visit__c> selectPlaces(Id tripId) {
        return [
            SELECT
                Id,
                Name,
                Category__c,
                Priority__c,
                Status__c,
                Planned_Time__c,
                Duration_Minutes__c,
                Entry_Fee__c,
                Opening_Hours__c,
                Map_Link__c,
                Rating__c,
                Visit_Notes__c,
                Trip_Day__c
            FROM Place_To_Visit__c
            WHERE Trip__c = :tripId
            WITH USER_MODE
            ORDER BY Planned_Time__c ASC NULLS LAST, Name ASC
        ];
    }

    /**
     * @param tripId Parent trip Id.
     * @return Media ordered by name, with place and day labels.
     */
    public static List<Media__c> selectMedia(Id tripId) {
        return [
            SELECT
                Id,
                Name,
                Format__c,
                Platform__c,
                Place_To_Visit__c,
                Place_To_Visit__r.Name,
                Trip_Day__c,
                Trip_Day__r.Name,
                Hook__c,
                Script__c,
                Best_Time_To_Shoot__c,
                Gear_Notes__c,
                Status__c,
                Posted_Url__c,
                Is_Complete__c
            FROM Media__c
            WHERE Trip__c = :tripId
            WITH USER_MODE
            ORDER BY Name ASC
        ];
    }

    /**
     * @param tripId Parent trip Id.
     * @return Packing items grouped loosely by category then sort order.
     */
    public static List<Packing_Item__c> selectPacking(Id tripId) {
        return [
            SELECT Id, Name, Category__c, Is_Packed__c, Quantity__c, Sort_Order__c
            FROM Packing_Item__c
            WHERE Trip__c = :tripId
            WITH USER_MODE
            ORDER BY Category__c ASC, Sort_Order__c ASC NULLS LAST, Name ASC
        ];
    }

    /**
     * Reusable packing lists that have at least one item.
     *
     * @param maxRows Maximum rows.
     * @return Packing lists by name.
     */
    public static List<Packing_List__c> selectPackingLists(Integer maxRows) {
        Integer rowLimit = normalizeLimit(maxRows);
        return [
            SELECT Id, Name, Description__c, Item_Count__c
            FROM Packing_List__c
            WHERE Item_Count__c > 0
            WITH USER_MODE
            ORDER BY Name ASC
            LIMIT :rowLimit
        ];
    }

    /**
     * @param packingListIds Packing lists to read.
     * @return Their items in list, category, and sort order.
     */
    public static List<Packing_List_Item__c> selectPackingListItems(Set<Id> packingListIds) {
        return [
            SELECT Id, Name, Category__c, Quantity__c, Sort_Order__c, Packing_List__c
            FROM Packing_List_Item__c
            WHERE Packing_List__c IN :packingListIds
            WITH USER_MODE
            ORDER BY Packing_List__r.Name ASC, Category__c ASC, Sort_Order__c ASC NULLS LAST, Name ASC
        ];
    }

    /**
     * Trips the expense logger can post to.
     *
     * @param maxRows Maximum rows.
     * @return Non-cancelled trips: the trip in progress first, then upcoming trips soonest first, then past trips.
     */
    public static List<Trip__c> selectTripsForLogging(Integer maxRows) {
        Integer rowLimit = normalizeLimit(maxRows);
        Date today = Date.today();
        List<Trip__c> current = new List<Trip__c>();
        List<Trip__c> upcoming = new List<Trip__c>();
        List<Trip__c> past = new List<Trip__c>();
        for (Trip__c trip : [
            SELECT Id, Name, Destination__c, Start_Date__c, End_Date__c, Status__c
            FROM Trip__c
            WHERE Status__c != 'Cancelled'
            WITH USER_MODE
            ORDER BY Start_Date__c ASC NULLS LAST
            LIMIT 500
        ]) {
            if (trip.Status__c == 'In Progress' || (trip.Start_Date__c != null && trip.Start_Date__c <= today && (trip.End_Date__c == null || trip.End_Date__c >= today))) {
                current.add(trip);
            } else if (trip.Start_Date__c == null || trip.Start_Date__c > today) {
                upcoming.add(trip);
            } else {
                past.add(0, trip);
            }
        }
        List<Trip__c> ordered = new List<Trip__c>(current);
        ordered.addAll(upcoming);
        ordered.addAll(past);
        while (ordered.size() > rowLimit) {
            ordered.remove(ordered.size() - 1);
        }
        return ordered;
    }

    private static Integer normalizeLimit(Integer maxRows) {
        return (maxRows == null || maxRows <= 0) ? 20 : Math.min(maxRows, 100);
    }
}