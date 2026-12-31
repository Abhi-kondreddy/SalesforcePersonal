/**
 * Summarizes a trip after it ends: spend against budget, places, media, and to-dos.
 */
public with sharing class TripRecapController {
    private static final Integer TOP_EXPENSES = 5;

    /**
     * @param tripId Trip to summarize.
     * @return The recap.
     */
    @AuraEnabled(cacheable=true)
    public static RecapDTO getRecap(Id tripId) {
        if (tripId == null) {
            throw handled('Trip is required.');
        }
        try {
            List<Trip__c> trips = [
                SELECT Id, Name, Destination__c, Status__c, Start_Date__c, End_Date__c, Duration_Days__c,
                    Total_Budget__c, Total_Spent__c, Booked_Cost__c, Places_Count__c, Places_Visited__c,
                    Media_Planned__c, Media_Done__c
                FROM Trip__c
                WHERE Id = :tripId
                WITH USER_MODE
            ];
            if (trips.isEmpty()) {
                throw handled('Trip was not found.');
            }
            Trip__c trip = trips[0];
            RecapDTO recap = new RecapDTO();
            recap.status = trip.Status__c;
            recap.isOver = trip.Status__c == 'Completed' || (trip.End_Date__c != null && trip.End_Date__c < Date.today());
            recap.days = trip.Duration_Days__c == null ? 0 : trip.Duration_Days__c.intValue();
            recap.totalBudget = zero(trip.Total_Budget__c);
            recap.totalSpent = zero(trip.Total_Spent__c);
            recap.variance = recap.totalBudget - recap.totalSpent;
            recap.budgetUsedPercent = recap.totalBudget > 0 ? (recap.totalSpent * 100 / recap.totalBudget).setScale(0) : null;
            recap.spendPerDay = recap.days > 0 ? (recap.totalSpent / recap.days).setScale(0) : recap.totalSpent;
            recap.placesVisited = zero(trip.Places_Visited__c).intValue();
            recap.placesPlanned = zero(trip.Places_Count__c).intValue();
            recap.mediaDone = zero(trip.Media_Done__c).intValue();
            recap.mediaPlanned = zero(trip.Media_Planned__c).intValue();

            for (AggregateResult row : [
                SELECT Status__c status, COUNT(Id) total
                FROM To_Do__c
                WHERE Trip__c = :tripId
                WITH USER_MODE
                GROUP BY Status__c
            ]) {
                Integer count = (Integer) row.get('total');
                if ((String) row.get('status') != ToDoConstants.STATUS_CANCELLED) {
                    recap.todosTotal += count;
                }
                if ((String) row.get('status') == ToDoConstants.STATUS_COMPLETED) {
                    recap.todosDone += count;
                }
            }

            Map<String, Decimal> byType = new Map<String, Decimal>();
            for (AggregateResult row : [
                SELECT Trip_Spend_Type__r.Name typeName, Spend_Type__c spendType, SUM(Amount__c) amount
                FROM Trip_Expense__c
                WHERE Trip__c = :tripId
                WITH USER_MODE
                GROUP BY Trip_Spend_Type__r.Name, Spend_Type__c
            ]) {
                String label = (String) row.get('typeName');
                if (String.isBlank(label)) {
                    label = String.isBlank((String) row.get('spendType')) ? 'Misc' : (String) row.get('spendType');
                }
                byType.put(label, zero(byType.get(label)) + zero((Decimal) row.get('amount')));
            }
            for (String label : byType.keySet()) {
                Decimal amount = byType.get(label);
                SpendRowDTO spend = new SpendRowDTO();
                spend.label = label;
                spend.amount = amount;
                spend.share = recap.totalSpent > 0 ? (amount * 100 / recap.totalSpent).setScale(0) : 0;
                Integer at = 0;
                while (at < recap.bySpendType.size() && recap.bySpendType[at].amount >= amount) {
                    at++;
                }
                if (at == recap.bySpendType.size()) {
                    recap.bySpendType.add(spend);
                } else {
                    recap.bySpendType.add(at, spend);
                }
            }

            recap.topExpenses = [
                SELECT Id, Merchant__c, Amount__c, Expense_Date__c, Spend_Type__c
                FROM Trip_Expense__c
                WHERE Trip__c = :tripId
                WITH USER_MODE
                ORDER BY Amount__c DESC
                LIMIT :TOP_EXPENSES
            ];
            return recap;
        } catch (AuraHandledException ex) {
            throw ex;
        } catch (Exception ex) {
            throw handled('Unable to build the trip recap: ' + ex.getMessage());
        }
    }

    private static Decimal zero(Decimal value) {
        return value == null ? 0 : value;
    }

    private static AuraHandledException handled(String message) {
        AuraHandledException ex = new AuraHandledException(message);
        ex.setMessage(message);
        return ex;
    }

    /**
     * Trip recap.
     */
    public class RecapDTO {
        @AuraEnabled public String status;
        @AuraEnabled public Boolean isOver;
        @AuraEnabled public Integer days;
        @AuraEnabled public Decimal totalBudget;
        @AuraEnabled public Decimal totalSpent;
        @AuraEnabled public Decimal variance;
        @AuraEnabled public Decimal budgetUsedPercent;
        @AuraEnabled public Decimal spendPerDay;
        @AuraEnabled public Integer placesVisited;
        @AuraEnabled public Integer placesPlanned;
        @AuraEnabled public Integer mediaDone;
        @AuraEnabled public Integer mediaPlanned;
        @AuraEnabled public Integer todosDone = 0;
        @AuraEnabled public Integer todosTotal = 0;
        @AuraEnabled public List<SpendRowDTO> bySpendType = new List<SpendRowDTO>();
        @AuraEnabled public List<Trip_Expense__c> topExpenses = new List<Trip_Expense__c>();
    }

    /**
     * Spend for one spend type.
     */
    public class SpendRowDTO {
        @AuraEnabled public String label;
        @AuraEnabled public Decimal amount;
        @AuraEnabled public Decimal share;
    }
}