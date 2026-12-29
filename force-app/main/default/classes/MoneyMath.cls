/**
 * Income, spend, and savings for a date range. Spend in Savings-type categories counts as saved, not spent.
 */
public with sharing class MoneyMath {
    public static final String SAVINGS_TYPE = 'Savings';

    public class Savings {
        public Decimal income = 0;
        public Decimal spent = 0;
        public Decimal saved = 0;
        public Decimal rate;
    }

    /**
     * @param startDate First day, inclusive.
     * @param endDate Day after the range.
     * @return Totals for the range.
     */
    public static Savings savingsFor(Date startDate, Date endDate) {
        Savings result = new Savings();
        result.income = (Decimal) [
            SELECT SUM(Amount__c) total FROM Income__c
            WHERE Income_Date__c >= :startDate AND Income_Date__c < :endDate
            WITH SYSTEM_MODE
        ][0].get('total') ?? 0;
        result.spent = spentFor(startDate, endDate);
        result.saved = result.income - result.spent;
        if (result.income > 0) {
            result.rate = (result.saved / result.income * 100).setScale(1, System.RoundingMode.HALF_UP);
        }
        return result;
    }

    /**
     * @param startDate First day, inclusive.
     * @param endDate Day after the range.
     * @return Spend in the range, leaving out Savings-type categories.
     */
    public static Decimal spentFor(Date startDate, Date endDate) {
        return (Decimal) [
            SELECT SUM(Amount__c) total FROM Expense__c
            WHERE Expense_Date__c >= :startDate AND Expense_Date__c < :endDate
                AND Expense_Category__r.Category_Type__c != :SAVINGS_TYPE
            WITH SYSTEM_MODE
        ][0].get('total') ?? 0;
    }

    /**
     * @param trendStart First month of the trend.
     * @return Income per month keyed YYYY-MM.
     */
    public static Map<String, Decimal> incomeByMonth(Date trendStart) {
        Map<String, Decimal> totals = new Map<String, Decimal>();
        for (AggregateResult row : [
            SELECT CALENDAR_YEAR(Income_Date__c) y, CALENDAR_MONTH(Income_Date__c) m, SUM(Amount__c) total
            FROM Income__c
            WHERE Income_Date__c >= :trendStart
            WITH SYSTEM_MODE
            GROUP BY CALENDAR_YEAR(Income_Date__c), CALENDAR_MONTH(Income_Date__c)
        ]) {
            String key = String.valueOf(row.get('y')) + '-' + String.valueOf(row.get('m')).leftPad(2, '0');
            totals.put(key, (Decimal) row.get('total'));
        }
        return totals;
    }
}