/**
 * Keeps each trip's own spend types, and points bookings and expenses at them.
 */
public with sharing class TripSpendTypeService {
    public static final List<String> DEFAULT_NAMES = new List<String>{
        'Transport',
        'Stay',
        'Food',
        'Activities',
        'Shopping',
        'Misc'
    };
    private static final Map<String, String> NAME_BY_BOOKING_TYPE = new Map<String, String>{
        'Flight' => 'Transport',
        'Train' => 'Transport',
        'Car Rental' => 'Transport',
        'Hotel' => 'Stay',
        'Tour' => 'Activities',
        'Restaurant' => 'Food'
    };

    /**
     * Gives new trips the standard spend types so the budget and the expense logger have types to choose from.
     *
     * @param tripIds Newly created trips.
     */
    public static void createDefaults(Set<Id> tripIds) {
        if (tripIds == null || tripIds.isEmpty()) {
            return;
        }
        Map<String, Trip_Spend_Type__c> existing = loadByKey(tripIds);
        List<Trip_Spend_Type__c> rows = new List<Trip_Spend_Type__c>();
        for (Id tripId : tripIds) {
            for (Integer i = 0; i < DEFAULT_NAMES.size(); i++) {
                if (!existing.containsKey(typeKey(tripId, DEFAULT_NAMES[i]))) {
                    rows.add(newType(tripId, DEFAULT_NAMES[i], (i + 1) * 10));
                }
            }
        }
        insert rows;
    }

    /**
     * Returns the spend type for a trip, creating it when the trip does not have that name yet.
     *
     * @param tripId Parent trip.
     * @param typeName Spend type name.
     * @return Spend type Id.
     */
    public static Id ensureOne(Id tripId, String typeName) {
        String cleaned = cleanName(typeName);
        List<Trip_Spend_Type__c> existing = [
            SELECT Id
            FROM Trip_Spend_Type__c
            WHERE Trip__c = :tripId AND Name = :cleaned
            LIMIT 1
        ];
        if (!existing.isEmpty()) {
            return existing[0].Id;
        }
        Trip_Spend_Type__c created = newType(tripId, cleaned, 100);
        insert created;
        return created.Id;
    }

    /**
     * Points bookings at a spend type on their trip. Uses the picklist when set, otherwise the booking type.
     *
     * @param bookings Bookings being saved.
     */
    public static void applyBookings(List<Booking__c> bookings) {
        if (bookings == null || bookings.isEmpty()) {
            return;
        }
        Set<Id> tripIds = new Set<Id>();
        for (Booking__c booking : bookings) {
            if (booking.Trip__c != null && (booking.Trip_Spend_Type__c == null || String.isBlank(booking.Spend_Type__c))) {
                tripIds.add(booking.Trip__c);
            }
        }
        if (tripIds.isEmpty()) {
            return;
        }
        Map<String, Id> idsByKey = idsByKey(loadByKey(tripIds));
        List<Trip_Spend_Type__c> missing = new List<Trip_Spend_Type__c>();
        Set<String> queued = new Set<String>();
        for (Booking__c booking : bookings) {
            if (booking.Trip__c == null || (booking.Trip_Spend_Type__c != null && String.isNotBlank(booking.Spend_Type__c))) {
                continue;
            }
            String typeName = nameForBooking(booking);
            String key = typeKey(booking.Trip__c, typeName);
            if (!idsByKey.containsKey(key) && !queued.contains(key)) {
                missing.add(newType(booking.Trip__c, typeName, 100));
                queued.add(key);
            }
        }
        if (!missing.isEmpty()) {
            insert missing;
            idsByKey = idsByKey(loadByKey(tripIds));
        }
        for (Booking__c booking : bookings) {
            if (booking.Trip__c == null || (booking.Trip_Spend_Type__c != null && String.isNotBlank(booking.Spend_Type__c))) {
                continue;
            }
            String typeName = nameForBooking(booking);
            booking.Trip_Spend_Type__c = idsByKey.get(typeKey(booking.Trip__c, typeName));
            if (String.isBlank(booking.Spend_Type__c)) {
                booking.Spend_Type__c = picklistValue(typeName);
            }
        }
    }

    /**
     * Points expenses at a spend type on their trip.
     *
     * @param expenses Expenses being saved.
     */
    public static void applyExpenses(List<Trip_Expense__c> expenses) {
        if (expenses == null || expenses.isEmpty()) {
            return;
        }
        Set<Id> tripIds = new Set<Id>();
        for (Trip_Expense__c expense : expenses) {
            if (expense.Trip__c != null && expense.Trip_Spend_Type__c == null && String.isNotBlank(expense.Spend_Type__c)) {
                tripIds.add(expense.Trip__c);
            }
        }
        if (tripIds.isEmpty()) {
            return;
        }
        Map<String, Id> idsByKey = idsByKey(loadByKey(tripIds));
        List<Trip_Spend_Type__c> missing = new List<Trip_Spend_Type__c>();
        Set<String> queued = new Set<String>();
        for (Trip_Expense__c expense : expenses) {
            if (expense.Trip__c == null || expense.Trip_Spend_Type__c != null || String.isBlank(expense.Spend_Type__c)) {
                continue;
            }
            String key = typeKey(expense.Trip__c, expense.Spend_Type__c);
            if (!idsByKey.containsKey(key) && !queued.contains(key)) {
                missing.add(newType(expense.Trip__c, cleanName(expense.Spend_Type__c), 100));
                queued.add(key);
            }
        }
        if (!missing.isEmpty()) {
            insert missing;
            idsByKey = idsByKey(loadByKey(tripIds));
        }
        for (Trip_Expense__c expense : expenses) {
            if (expense.Trip__c == null || expense.Trip_Spend_Type__c != null || String.isBlank(expense.Spend_Type__c)) {
                continue;
            }
            expense.Trip_Spend_Type__c = idsByKey.get(typeKey(expense.Trip__c, expense.Spend_Type__c));
        }
    }

    /**
     * Picklist value safe for the original restricted list. Custom names are stored on the trip spend type.
     *
     * @param typeName Requested name.
     * @return A restricted picklist value.
     */
    public static String picklistValue(String typeName) {
        return DEFAULT_NAMES.contains(cleanName(typeName)) ? cleanName(typeName) : 'Misc';
    }

    private static String nameForBooking(Booking__c booking) {
        if (String.isNotBlank(booking.Spend_Type__c)) {
            return cleanName(booking.Spend_Type__c);
        }
        String mapped = NAME_BY_BOOKING_TYPE.get(booking.Booking_Type__c);
        return mapped == null ? 'Misc' : mapped;
    }

    private static Map<String, Trip_Spend_Type__c> loadByKey(Set<Id> tripIds) {
        Map<String, Trip_Spend_Type__c> byKey = new Map<String, Trip_Spend_Type__c>();
        for (Trip_Spend_Type__c spendType : [
            SELECT Id, Name, Trip__c, Type_Key__c
            FROM Trip_Spend_Type__c
            WHERE Trip__c IN :tripIds
        ]) {
            byKey.put(typeKey(spendType.Trip__c, spendType.Name), spendType);
        }
        return byKey;
    }

    private static Map<String, Id> idsByKey(Map<String, Trip_Spend_Type__c> recordsByKey) {
        Map<String, Id> ids = new Map<String, Id>();
        for (String key : recordsByKey.keySet()) {
            ids.put(key, recordsByKey.get(key).Id);
        }
        return ids;
    }

    private static Trip_Spend_Type__c newType(Id tripId, String typeName, Integer sortOrder) {
        String cleaned = cleanName(typeName);
        return new Trip_Spend_Type__c(
            Trip__c = tripId,
            Name = cleaned,
            Sort_Order__c = sortOrder,
            Type_Key__c = typeKey(tripId, cleaned)
        );
    }

    private static String typeKey(Id tripId, String typeName) {
        return String.valueOf(tripId) + '-' + cleanName(typeName).toLowerCase();
    }

    private static String cleanName(String typeName) {
        String cleaned = String.isBlank(typeName) ? 'Misc' : typeName.trim();
        return cleaned.length() > 80 ? cleaned.substring(0, 80) : cleaned;
    }
}