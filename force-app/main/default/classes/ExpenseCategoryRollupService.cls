/**
 * Service responsible for keeping Expense_Category__c.Current_Month_Spent__c
 * synchronized with current-month Expense__c transactions.
 */
public with sharing class ExpenseCategoryRollupService {
    /**
     * Recalculates Current_Month_Spent__c for the specified expense categories.
     * Only persists categories whose computed value differs from their stored value.
     *
     * @param categoryIds Set of Expense_Category__c IDs to recalculate.
     */
    public static void recalculateCurrentMonthSpend(Set<Id> categoryIds) {
        if (categoryIds == null || categoryIds.isEmpty()) {
            return;
        }

        Map<Id, Decimal> totalsByCategoryId = ExpenseSelector.selectCurrentMonthTotalsByCategory(categoryIds);
        List<Expense_Category__c> existingCategories = ExpenseCategorySelector.selectByIds(categoryIds);
        List<Expense_Category__c> categoriesToUpdate = new List<Expense_Category__c>();

        for (Expense_Category__c category : existingCategories) {
            Decimal computedTotal = totalsByCategoryId.containsKey(category.Id)
                ? totalsByCategoryId.get(category.Id)
                : 0;
            Decimal currentStored = category.Current_Month_Spent__c ?? 0;

            if (currentStored != computedTotal) {
                alertOnBudgetCrossing(category, currentStored, computedTotal);
                categoriesToUpdate.add(
                    new Expense_Category__c(
                        Id = category.Id,
                        Current_Month_Spent__c = computedTotal
                    )
                );
            }
        }

        if (!categoriesToUpdate.isEmpty()) {
            Database.update(categoriesToUpdate, AccessLevel.USER_MODE);
        }
    }

    private static final List<Integer> ALERT_THRESHOLDS = new List<Integer>{ 100, 80 };

    @TestVisible
    private static void alertOnBudgetCrossing(Expense_Category__c category, Decimal before, Decimal after) {
        Decimal budget = category.Monthly_Budget__c;
        if (budget == null || budget <= 0 || after <= before) {
            return;
        }
        for (Integer threshold : ALERT_THRESHOLDS) {
            Decimal line = budget * threshold / 100;
            if (before < line && after >= line) {
                String spent = after.setScale(0, System.RoundingMode.HALF_UP).format();
                String limitText = budget.setScale(0, System.RoundingMode.HALF_UP).format();
                String title = threshold == 100
                    ? category.Name + ' is over budget'
                    : category.Name + ' has used ' + threshold + '% of its budget';
                String body = 'Spent ' + spent + ' of ' + limitText + ' this month. '
                    + (threshold == 100
                        ? 'Anything more here comes out of savings.'
                        : (budget - after).setScale(0, System.RoundingMode.HALF_UP).format() + ' left for the rest of the month.');
                TrackerNotificationService.notifyOwner(title, body, category.Id);
                return;
            }
        }
    }

    /**
     * Recalculates Current_Month_Spent__c across all Expense_Category__c records.
     * Intended for monthly rollover execution at the start of a new calendar month.
     */
    public static void recalculateAllCategories() {
        Set<Id> allCategoryIds = ExpenseCategorySelector.selectAllCategoryIds();
        recalculateCurrentMonthSpend(allCategoryIds);
    }
}