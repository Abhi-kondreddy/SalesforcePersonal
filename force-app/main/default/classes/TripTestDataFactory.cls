/**
 * Test data for trip planner unit tests.
 */
@isTest
public class TripTestDataFactory {
    /**
     * Creates a trip. Inserting it also generates trip days.
     *
     * @param name Trip name and destination.
     * @param startDate First day.
     * @param endDate Last day.
     * @param budget Total budget.
     * @param doInsert Whether to insert the record.
     * @return The trip.
     */
    public static Trip__c createTrip(String name, Date startDate, Date endDate, Decimal budget, Boolean doInsert) {
        Trip__c trip = new Trip__c(
            Name = name,
            Destination__c = name,
            Start_Date__c = startDate,
            End_Date__c = endDate,
            Status__c = 'Planning',
            Traveler_Count__c = 1,
            Total_Budget__c = budget
        );
        if (doInsert) {
            insert trip;
        }
        return trip;
    }

    /**
     * @param tripId Parent trip.
     * @param bookingName Booking name.
     * @param bookingType Booking type.
     * @param cost Cost.
     * @param doInsert Whether to insert.
     * @return The booking.
     */
    public static Booking__c createBooking(
        Id tripId,
        String bookingName,
        String bookingType,
        Decimal cost,
        Boolean doInsert
    ) {
        Booking__c booking = new Booking__c(
            Trip__c = tripId,
            Name = bookingName,
            Booking_Type__c = bookingType,
            Cost__c = cost,
            Confirmation_Number__c = 'ABC123',
            Start_Date_Time__c = Datetime.now()
        );
        if (doInsert) {
            insert booking;
        }
        return booking;
    }

    /**
     * @param tripId Parent trip.
     * @param placeName Place name.
     * @param doInsert Whether to insert.
     * @return The place.
     */
    public static Place_To_Visit__c createPlace(Id tripId, String placeName, Boolean doInsert) {
        Place_To_Visit__c place = new Place_To_Visit__c(
            Trip__c = tripId,
            Name = placeName,
            Priority__c = 'Must See',
            Status__c = 'Wishlist',
            Category__c = 'Sight'
        );
        if (doInsert) {
            insert place;
        }
        return place;
    }

    /**
     * @param tripId Parent trip.
     * @param mediaName Media name.
     * @param status Media status.
     * @param doInsert Whether to insert.
     * @return The media record.
     */
    public static Media__c createMedia(Id tripId, String mediaName, String status, Boolean doInsert) {
        Media__c media = new Media__c(
            Trip__c = tripId,
            Name = mediaName,
            Format__c = 'Short/Reel',
            Status__c = status
        );
        if (doInsert) {
            insert media;
        }
        return media;
    }

    /**
     * @param tripId Parent trip.
     * @param amount Amount.
     * @param spendType Spend type.
     * @param doInsert Whether to insert. Insert also mirrors a monthly expense.
     * @return The trip expense.
     */
    public static Trip_Expense__c createTripExpense(Id tripId, Decimal amount, String spendType, Boolean doInsert) {
        Trip_Expense__c expense = new Trip_Expense__c(
            Trip__c = tripId,
            Amount__c = amount,
            Expense_Date__c = Date.today(),
            Spend_Type__c = spendType,
            Merchant__c = 'Cafe',
            Payment_Method__c = 'UPI',
            Notes__c = 'Lunch'
        );
        if (doInsert) {
            insert expense;
        }
        return expense;
    }

    /**
     * @param tripId Parent trip.
     * @param itemName Item name.
     * @param category Packing category.
     * @param doInsert Whether to insert.
     * @return The packing item.
     */
    public static Packing_Item__c createPackingItem(Id tripId, String itemName, String category, Boolean doInsert) {
        Packing_Item__c item = new Packing_Item__c(
            Trip__c = tripId,
            Name = itemName,
            Category__c = category,
            Quantity__c = 1,
            Is_Packed__c = false
        );
        if (doInsert) {
            insert item;
        }
        return item;
    }

    /**
     * Creates and inserts a reusable packing list with one item per name.
     *
     * @param listName Packing list name.
     * @param category Category for every item.
     * @param itemNames Item names, in sort order.
     * @return The packing list.
     */
    public static Packing_List__c createPackingList(String listName, String category, List<String> itemNames) {
        Packing_List__c packingList = new Packing_List__c(Name = listName);
        insert packingList;
        List<Packing_List_Item__c> items = new List<Packing_List_Item__c>();
        Integer order = 1;
        for (String itemName : itemNames) {
            items.add(
                new Packing_List_Item__c(
                    Packing_List__c = packingList.Id,
                    Name = itemName,
                    Category__c = category,
                    Quantity__c = 1,
                    Sort_Order__c = order++
                )
            );
        }
        insert items;
        return packingList;
    }
}