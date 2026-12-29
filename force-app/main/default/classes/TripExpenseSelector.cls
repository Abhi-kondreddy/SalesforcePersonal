/**
 * Aggregates booked and spent amounts for a trip by spend type.
 */
public inherited sharing class TripExpenseSelector {
    /**
     * @param tripId Parent trip Id.
     * @return Spent amount keyed by spend type.
     */
    public static Map<String, Decimal> selectSpentByType(Id tripId) {
        Map<String, Decimal> totals = new Map<String, Decimal>();
        for (AggregateResult result : [
            SELECT Trip_Spend_Type__r.Name typeName, SUM(Amount__c) totalAmount
            FROM Trip_Expense__c
            WHERE Trip__c = :tripId AND Trip_Spend_Type__c != NULL
            WITH USER_MODE
            GROUP BY Trip_Spend_Type__r.Name
        ]) {
            totals.put((String) result.get('typeName'), (Decimal) result.get('totalAmount'));
        }
        return totals;
    }

    /**
     * @param tripId Parent trip Id.
     * @return Booked cost keyed by spend type, leaving out refunded bookings.
     */
    public static Map<String, Decimal> selectBookedByType(Id tripId) {
        Map<String, Decimal> totals = new Map<String, Decimal>();
        for (AggregateResult result : [
            SELECT Trip_Spend_Type__r.Name typeName, SUM(Cost__c) totalAmount
            FROM Booking__c
            WHERE Trip__c = :tripId AND Trip_Spend_Type__c != NULL AND Payment_Status__c != 'Refunded'
            WITH USER_MODE
            GROUP BY Trip_Spend_Type__r.Name
        ]) {
            totals.put((String) result.get('typeName'), (Decimal) result.get('totalAmount'));
        }
        return totals;
    }
}