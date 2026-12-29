/**
 * Selector for querying Expense_Category__c records in user mode.
 */
public inherited sharing class ExpenseCategorySelector {
    /**
     * Queries all active expense categories ordered for mobile display.
     *
     * @return Ordered list of active Expense_Category__c records.
     */
    public static List<Expense_Category__c> selectActiveCategories() {
        return [
            SELECT
                Id,
                Name,
                Category_Type__c,
                Color_Hex__c,
                Current_Month_Spent__c,
                Monthly_Budget__c,
                Remaining_Budget__c,
                Budget_Used_Percent__c,
                Budget_Status__c,
                Total_All_Time_Spent__c,
                Expense_Count__c,
                Last_Expense_Date__c,
                Sort_Order__c,
                Is_Active__c
            FROM Expense_Category__c
            WHERE Is_Active__c = TRUE
            WITH USER_MODE
            ORDER BY Sort_Order__c ASC NULLS LAST, Name ASC
            LIMIT 200
        ];
    }

    /**
     * Queries expense categories by their Salesforce IDs.
     *
     * @param categoryIds Set of Expense_Category__c record IDs.
     * @return List of matching Expense_Category__c records.
     */
    public static List<Expense_Category__c> selectByIds(Set<Id> categoryIds) {
        if (categoryIds == null || categoryIds.isEmpty()) {
            return new List<Expense_Category__c>();
        }
        return [
            SELECT
                Id,
                Name,
                Category_Type__c,
                Color_Hex__c,
                Current_Month_Spent__c,
                Monthly_Budget__c,
                Remaining_Budget__c,
                Budget_Used_Percent__c,
                Budget_Status__c,
                Total_All_Time_Spent__c,
                Expense_Count__c,
                Last_Expense_Date__c,
                Sort_Order__c,
                Is_Active__c
            FROM Expense_Category__c
            WHERE Id IN :categoryIds
            WITH USER_MODE
        ];
    }

    /**
     * Queries all expense category IDs in the org for monthly recalculation.
     *
     * @return Set of all Expense_Category__c record IDs.
     */
    public static Set<Id> selectAllCategoryIds() {
        return new Map<Id, Expense_Category__c>([
            SELECT Id
            FROM Expense_Category__c
            WITH USER_MODE
            LIMIT 10000
        ]).keySet();
    }
}