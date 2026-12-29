/**
 * Selector for querying Expense__c records and monthly spending aggregates in user mode.
 */
public inherited sharing class ExpenseSelector {
    /**
     * Queries the most recent expenses across all categories.
     *
     * @param maxRows Maximum number of expense rows to return.
     * @return List of recent Expense__c records ordered by date descending.
     */
    public static List<Expense__c> selectRecentExpenses(Integer maxRows) {
        Integer rowLimit = (maxRows == null || maxRows <= 0) ? 10 : Math.min(maxRows, 100);
        return [
            SELECT
                Id,
                Name,
                Amount__c,
                Expense_Date__c,
                Expense_Month__c,
                Merchant__c,
                Payment_Method__c,
                Notes__c,
                Expense_Category__c,
                Expense_Category__r.Name,
                Expense_Category__r.Color_Hex__c,
                Recurring_Bill__c,
                Recurring_Bill__r.Name
            FROM Expense__c
            WITH USER_MODE
            ORDER BY Expense_Date__c DESC, CreatedDate DESC
            LIMIT :rowLimit
        ];
    }

    /**
     * Queries recent expenses for a single category.
     *
     * @param categoryId Parent Expense_Category__c record ID.
     * @param maxRows Maximum number of expense rows to return.
     * @return List of recent Expense__c records for the category.
     */
    public static List<Expense__c> selectRecentByCategory(Id categoryId, Integer maxRows) {
        if (categoryId == null) {
            return new List<Expense__c>();
        }
        Integer rowLimit = (maxRows == null || maxRows <= 0) ? 10 : Math.min(maxRows, 100);
        return [
            SELECT
                Id,
                Name,
                Amount__c,
                Expense_Date__c,
                Expense_Month__c,
                Merchant__c,
                Payment_Method__c,
                Notes__c,
                Expense_Category__c,
                Expense_Category__r.Name,
                Expense_Category__r.Color_Hex__c
            FROM Expense__c
            WHERE Expense_Category__c = :categoryId
            WITH USER_MODE
            ORDER BY Expense_Date__c DESC, CreatedDate DESC
            LIMIT :rowLimit
        ];
    }

    /**
     * Aggregates current calendar month spending grouped by Expense_Category__c.
     *
     * @param categoryIds Set of category IDs to aggregate.
     * @return Map of Expense_Category__c ID to current month total spend.
     */
    public static Map<Id, Decimal> selectCurrentMonthTotalsByCategory(Set<Id> categoryIds) {
        Map<Id, Decimal> totalsByCategoryId = new Map<Id, Decimal>();
        if (categoryIds == null || categoryIds.isEmpty()) {
            return totalsByCategoryId;
        }
        for (AggregateResult result : [
            SELECT Expense_Category__c categoryId, SUM(Amount__c) totalAmount
            FROM Expense__c
            WHERE Expense_Category__c IN :categoryIds AND Expense_Date__c = THIS_MONTH
            WITH USER_MODE
            GROUP BY Expense_Category__c
        ]) {
            Id categoryId = (Id) result.get('categoryId');
            Decimal totalAmount = (Decimal) result.get('totalAmount');
            totalsByCategoryId.put(categoryId, totalAmount ?? 0);
        }
        return totalsByCategoryId;
    }

    /**
     * Queries expenses for one category, optionally limited to a YYYY-MM expense month.
     * A blank month or the value ALL returns every expense for the category.
     *
     * @param categoryId Parent Expense_Category__c record ID.
     * @param expenseMonth Month key in YYYY-MM format, ALL, or blank.
     * @return Matching Expense__c records ordered by date descending.
     */
    public static List<Expense__c> selectByCategoryAndMonth(Id categoryId, String expenseMonth) {
        if (categoryId == null) {
            return new List<Expense__c>();
        }
        if (String.isBlank(expenseMonth) || expenseMonth == 'ALL') {
            return [
                SELECT
                    Id,
                    Name,
                    Amount__c,
                    Expense_Date__c,
                    Expense_Month__c,
                    Merchant__c,
                    Payment_Method__c,
                    Notes__c,
                    CreatedDate
                FROM Expense__c
                WHERE Expense_Category__c = :categoryId
                WITH USER_MODE
                ORDER BY Expense_Date__c DESC, CreatedDate DESC
                LIMIT 2000
            ];
        }
        return [
            SELECT
                Id,
                Name,
                Amount__c,
                Expense_Date__c,
                Expense_Month__c,
                Merchant__c,
                Payment_Method__c,
                Notes__c,
                CreatedDate
            FROM Expense__c
            WHERE Expense_Category__c = :categoryId AND Expense_Month__c = :expenseMonth
            WITH USER_MODE
            ORDER BY Expense_Date__c DESC, CreatedDate DESC
            LIMIT 2000
        ];
    }

    /**
     * Returns distinct expense months for a category, newest first.
     *
     * @param categoryId Parent Expense_Category__c record ID.
     * @return Month keys formatted as YYYY-MM.
     */
    public static List<String> selectDistinctMonthsByCategory(Id categoryId) {
        List<String> months = new List<String>();
        if (categoryId == null) {
            return months;
        }
        for (AggregateResult result : [
            SELECT CALENDAR_YEAR(Expense_Date__c) expenseYear, CALENDAR_MONTH(Expense_Date__c) expenseMonth
            FROM Expense__c
            WHERE Expense_Category__c = :categoryId AND Expense_Date__c != NULL
            WITH USER_MODE
            GROUP BY CALENDAR_YEAR(Expense_Date__c), CALENDAR_MONTH(Expense_Date__c)
            ORDER BY CALENDAR_YEAR(Expense_Date__c) DESC, CALENDAR_MONTH(Expense_Date__c) DESC
            LIMIT 200
        ]) {
            Integer expenseYear = (Integer) result.get('expenseYear');
            Integer expenseMonth = (Integer) result.get('expenseMonth');
            months.add(
                String.valueOf(expenseYear) + '-' + String.valueOf(expenseMonth).leftPad(2, '0')
            );
        }
        return months;
    }

    public static List<Expense__c> selectById(Id expenseId) {
        if (expenseId == null) {
            return new List<Expense__c>();
        }
        return [
            SELECT Id, Expense_Category__c
            FROM Expense__c
            WHERE Id = :expenseId
            WITH USER_MODE
            LIMIT 1
        ];
    }

    /**
     * Returns all distinct expense months across all categories, newest first.
     *
     * @return Month keys formatted as YYYY-MM.
     */
    public static List<String> selectDistinctMonths() {
        List<String> months = new List<String>();
        for (AggregateResult result : [
            SELECT CALENDAR_YEAR(Expense_Date__c) expenseYear, CALENDAR_MONTH(Expense_Date__c) expenseMonth
            FROM Expense__c
            WHERE Expense_Date__c != NULL
            WITH USER_MODE
            GROUP BY CALENDAR_YEAR(Expense_Date__c), CALENDAR_MONTH(Expense_Date__c)
            ORDER BY CALENDAR_YEAR(Expense_Date__c) DESC, CALENDAR_MONTH(Expense_Date__c) DESC
            LIMIT 200
        ]) {
            Integer expenseYear = (Integer) result.get('expenseYear');
            Integer expenseMonth = (Integer) result.get('expenseMonth');
            months.add(
                String.valueOf(expenseYear) + '-' + String.valueOf(expenseMonth).leftPad(2, '0')
            );
        }
        return months;
    }

    /**
     * Returns total spend, count, and largest single expense for a date range [startDate, endDate).
     */
    public static AggregateResult selectMonthSummary(Date startDate, Date endDate) {
        List<AggregateResult> results = [
            SELECT SUM(Amount__c) totalAmount, COUNT(Id) expenseCount, MAX(Amount__c) maxAmount
            FROM Expense__c
            WHERE Expense_Date__c >= :startDate AND Expense_Date__c < :endDate
            WITH USER_MODE
        ];
        return results.isEmpty() ? null : results[0];
    }

    /**
     * Aggregates spend by category for a date range [startDate, endDate), highest spend first.
     */
    public static List<AggregateResult> selectTotalsByCategoryForRange(Date startDate, Date endDate) {
        return [
            SELECT
                Expense_Category__c categoryId,
                Expense_Category__r.Name categoryName,
                Expense_Category__r.Color_Hex__c colorHex,
                SUM(Amount__c) totalAmount,
                COUNT(Id) expenseCount
            FROM Expense__c
            WHERE Expense_Date__c >= :startDate AND Expense_Date__c < :endDate
            WITH USER_MODE
            GROUP BY
                Expense_Category__c,
                Expense_Category__r.Name,
                Expense_Category__r.Color_Hex__c
            ORDER BY SUM(Amount__c) DESC
            LIMIT 200
        ];
    }

    /**
     * Aggregates spend by calendar day for a date range [startDate, endDate), chronologically.
     */
    public static List<AggregateResult> selectTotalsByDayForRange(Date startDate, Date endDate) {
        return [
            SELECT Expense_Date__c expenseDate, SUM(Amount__c) totalAmount, COUNT(Id) expenseCount
            FROM Expense__c
            WHERE Expense_Date__c >= :startDate AND Expense_Date__c < :endDate
            WITH USER_MODE
            GROUP BY Expense_Date__c
            ORDER BY Expense_Date__c ASC
            LIMIT 40
        ];
    }

    /**
     * Aggregates spend by payment method for a date range [startDate, endDate), highest spend first.
     */
    public static List<AggregateResult> selectTotalsByPaymentMethodForRange(Date startDate, Date endDate) {
        return [
            SELECT Payment_Method__c paymentMethod, SUM(Amount__c) totalAmount, COUNT(Id) expenseCount
            FROM Expense__c
            WHERE Expense_Date__c >= :startDate AND Expense_Date__c < :endDate
            WITH USER_MODE
            GROUP BY Payment_Method__c
            ORDER BY SUM(Amount__c) DESC
            LIMIT 50
        ];
    }

    /**
     * Aggregates spend by category type (Need, Want, Fixed Bill, Savings) for a date range.
     */
    public static List<AggregateResult> selectTotalsByCategoryTypeForRange(Date startDate, Date endDate) {
        return [
            SELECT
                Expense_Category__r.Category_Type__c categoryType,
                SUM(Amount__c) totalAmount,
                COUNT(Id) expenseCount
            FROM Expense__c
            WHERE Expense_Date__c >= :startDate AND Expense_Date__c < :endDate
            WITH USER_MODE
            GROUP BY Expense_Category__r.Category_Type__c
            ORDER BY SUM(Amount__c) DESC
            LIMIT 20
        ];
    }

    /**
     * Aggregates spend by merchant for a date range [startDate, endDate), highest spend first.
     */
    public static List<AggregateResult> selectTopMerchantsForRange(Date startDate, Date endDate, Integer maxRows) {
        Integer rowLimit = (maxRows == null || maxRows <= 0) ? 8 : Math.min(maxRows, 50);
        return [
            SELECT Merchant__c merchant, SUM(Amount__c) totalAmount, COUNT(Id) expenseCount
            FROM Expense__c
            WHERE Expense_Date__c >= :startDate AND Expense_Date__c < :endDate AND Merchant__c != NULL
            WITH USER_MODE
            GROUP BY Merchant__c
            ORDER BY SUM(Amount__c) DESC
            LIMIT :rowLimit
        ];
    }

    /**
     * Aggregates monthly spend starting from startDate, ordered chronologically.
     */
    public static List<AggregateResult> selectMonthlyTrend(Date startDate) {
        return [
            SELECT
                CALENDAR_YEAR(Expense_Date__c) expenseYear,
                CALENDAR_MONTH(Expense_Date__c) expenseMonth,
                SUM(Amount__c) totalAmount,
                COUNT(Id) expenseCount
            FROM Expense__c
            WHERE Expense_Date__c >= :startDate
            WITH USER_MODE
            GROUP BY CALENDAR_YEAR(Expense_Date__c), CALENDAR_MONTH(Expense_Date__c)
            ORDER BY CALENDAR_YEAR(Expense_Date__c) ASC, CALENDAR_MONTH(Expense_Date__c) ASC
            LIMIT 24
        ];
    }

    /**
     * Returns the largest individual expenses in a date range [startDate, endDate).
     */
    public static List<Expense__c> selectLargestExpensesForRange(Date startDate, Date endDate, Integer maxRows) {
        Integer rowLimit = (maxRows == null || maxRows <= 0) ? 8 : Math.min(maxRows, 50);
        return [
            SELECT
                Id,
                Name,
                Amount__c,
                Expense_Date__c,
                Merchant__c,
                Payment_Method__c,
                Notes__c,
                Expense_Category__c,
                Expense_Category__r.Name,
                Expense_Category__r.Color_Hex__c
            FROM Expense__c
            WHERE Expense_Date__c >= :startDate AND Expense_Date__c < :endDate
            WITH USER_MODE
            ORDER BY Amount__c DESC, Expense_Date__c DESC
            LIMIT :rowLimit
        ];
    }
}