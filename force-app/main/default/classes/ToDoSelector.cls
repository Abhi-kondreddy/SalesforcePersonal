/**
 * Queries for the master to-do list, priority list, daily fitness, travel, and bill items. They run in system mode
 * because this is a single-user org and every to-do belongs to its owner.
 */
public inherited sharing class ToDoSelector {
    private static final String CARD_FIELDS =
        'Id, Name, Description__c, Type__c, Sub_Type__c, Status__c, Is_Priority__c, Priority_Level__c, ' +
        'Priority_Since__c, Priority_Start_Date__c, Due_Date__c, To_Do_Date__c, Target_Value__c, Actual_Value__c, ' +
        'Unit__c, Trip__c, Trip__r.Name, Content_Idea__c, Content_Idea__r.Name, Source__c, ' +
        'Last_Progress_Date__c, Abandoned_Days__c, Completed_Date__c';

    /**
     * @param until Last due date to include.
     * @return Open "Pay" to-dos due on or before the given day, overdue first.
     */
    public static List<To_Do__c> selectBillTodos(Date until) {
        return [
            SELECT
                Id, Name, Description__c, Type__c, Sub_Type__c, Status__c, Is_Priority__c, Priority_Level__c,
                Priority_Since__c, Priority_Start_Date__c, Due_Date__c, To_Do_Date__c, Target_Value__c, Actual_Value__c,
                Unit__c, Trip__c, Trip__r.Name, Content_Idea__c, Content_Idea__r.Name, Source__c,
                Last_Progress_Date__c, Abandoned_Days__c, Completed_Date__c, Recurring_Bill__c, Recurring_Bill__r.Amount__c
            FROM To_Do__c
            WHERE Source__c = :ToDoConstants.SOURCE_BILL
                AND Status__c NOT IN :ToDoConstants.CLOSED_STATUSES
                AND Due_Date__c <= :until
            WITH SYSTEM_MODE
            ORDER BY Due_Date__c ASC, Name ASC
            LIMIT 50
        ];
    }

    /**
     * @return Active priority to-dos, excluding generated daily fitness items.
     */
    public static List<To_Do__c> selectPriorityItems() {
        return [
            SELECT
                Id, Name, Description__c, Type__c, Sub_Type__c, Status__c, Is_Priority__c, Priority_Level__c,
                Priority_Since__c, Priority_Start_Date__c, Due_Date__c, To_Do_Date__c, Target_Value__c, Actual_Value__c,
                Unit__c, Trip__c, Trip__r.Name, Content_Idea__c, Content_Idea__r.Name, Source__c,
                Last_Progress_Date__c, Abandoned_Days__c, Completed_Date__c
            FROM To_Do__c
            WHERE Is_Priority__c = TRUE
                AND Status__c NOT IN :ToDoConstants.CLOSED_STATUSES
                AND Source__c != :ToDoConstants.SOURCE_DAILY_FITNESS
            WITH SYSTEM_MODE
            ORDER BY Priority_Since__c ASC, Name ASC
            LIMIT 200
        ];
    }

    /**
     * @param activityDate Day the fitness items belong to.
     * @return Generated fitness to-dos for that day.
     */
    public static List<To_Do__c> selectFitnessForDate(Date activityDate) {
        if (activityDate == null) {
            return new List<To_Do__c>();
        }
        return [
            SELECT
                Id, Name, Description__c, Type__c, Sub_Type__c, Status__c, Is_Priority__c, Priority_Level__c,
                Priority_Since__c, Priority_Start_Date__c, Due_Date__c, To_Do_Date__c, Target_Value__c, Actual_Value__c,
                Unit__c, Trip__c, Trip__r.Name, Content_Idea__c, Content_Idea__r.Name, Source__c,
                Last_Progress_Date__c, Abandoned_Days__c, Completed_Date__c
            FROM To_Do__c
            WHERE Source__c = :ToDoConstants.SOURCE_DAILY_FITNESS AND To_Do_Date__c = :activityDate
            WITH SYSTEM_MODE
            ORDER BY Sub_Type__c ASC
            LIMIT 20
        ];
    }

    /**
     * @return Open travel to-dos, including ones waiting for their priority start date.
     */
    public static List<To_Do__c> selectTravelBoard() {
        return [
            SELECT
                Id, Name, Description__c, Type__c, Sub_Type__c, Status__c, Is_Priority__c, Priority_Level__c,
                Priority_Since__c, Priority_Start_Date__c, Due_Date__c, To_Do_Date__c, Target_Value__c, Actual_Value__c,
                Unit__c, Trip__c, Trip__r.Name, Content_Idea__c, Content_Idea__r.Name, Source__c,
                Last_Progress_Date__c, Abandoned_Days__c, Completed_Date__c
            FROM To_Do__c
            WHERE Type__c = :ToDoConstants.TYPE_TRAVEL AND Status__c NOT IN :ToDoConstants.CLOSED_STATUSES
            WITH SYSTEM_MODE
            ORDER BY Priority_Start_Date__c ASC NULLS LAST, Name ASC
            LIMIT 100
        ];
    }

    /**
     * @param searchText Optional text matched against the title, subtype, and description.
     * @param typeFilter Optional Type__c value.
     * @param statusFilter Optional Status__c value.
     * @return Manual and travel to-dos for the master list. Daily fitness items are excluded.
     */
    public static List<To_Do__c> selectMaster(String searchText, String typeFilter, String statusFilter) {
        List<String> clauses = new List<String>{ 'Source__c != :dailySource' };
        String likeTerm;
        String dailySource = ToDoConstants.SOURCE_DAILY_FITNESS;
        if (String.isNotBlank(searchText)) {
            likeTerm = '%' + searchText.trim() + '%';
            clauses.add('(Name LIKE :likeTerm OR Sub_Type__c LIKE :likeTerm)');
        }
        if (String.isNotBlank(typeFilter)) {
            clauses.add('Type__c = :typeFilter');
        }
        if (String.isNotBlank(statusFilter)) {
            clauses.add('Status__c = :statusFilter');
        }
        String soql =
            'SELECT ' + CARD_FIELDS +
            ' FROM To_Do__c WHERE ' + String.join(clauses, ' AND ') +
            ' WITH SYSTEM_MODE ORDER BY CreatedDate DESC LIMIT 200';
        return Database.query(soql);
    }

    /**
     * @param todoId To-do Id.
     * @return The to-do, or null when it does not exist.
     */
    public static To_Do__c selectById(Id todoId) {
        if (todoId == null) {
            return null;
        }
        List<To_Do__c> rows = [
            SELECT
                Id, Name, Description__c, Type__c, Sub_Type__c, Status__c, Is_Priority__c, Priority_Level__c,
                Priority_Since__c, Priority_Start_Date__c, Due_Date__c, To_Do_Date__c, Target_Value__c, Actual_Value__c,
                Unit__c, Trip__c, Trip__r.Name, Content_Idea__c, Content_Idea__r.Name, Source__c,
                Last_Progress_Date__c, Abandoned_Days__c, Completed_Date__c
            FROM To_Do__c
            WHERE Id = :todoId
            WITH SYSTEM_MODE
            LIMIT 1
        ];
        return rows.isEmpty() ? null : rows[0];
    }

    /**
     * @param todoIds Parent to-do Ids.
     * @return User progress entries, newest first.
     */
    public static List<To_Do_Progress__c> selectUserProgress(Set<Id> todoIds) {
        if (todoIds == null || todoIds.isEmpty()) {
            return new List<To_Do_Progress__c>();
        }
        return [
            SELECT Id, To_Do__c, Progress_Date__c, Progress_Percent__c, Entry_Type__c
            FROM To_Do_Progress__c
            WHERE To_Do__c IN :todoIds AND Entry_Type__c = :ToDoConstants.ENTRY_USER
            WITH SYSTEM_MODE
            ORDER BY Progress_Date__c DESC, CreatedDate DESC
            LIMIT 2000
        ];
    }

    /**
     * @param todoId Parent to-do Id.
     * @return All progress entries for the record page timeline, newest first.
     */
    public static List<To_Do_Progress__c> selectHistory(Id todoId) {
        if (todoId == null) {
            return new List<To_Do_Progress__c>();
        }
        return [
            SELECT
                Id, Name, Progress_Date__c, Status__c, Reason__c, Progress_Percent__c, Details__c,
                Time_Spent_Minutes__c, Entry_Type__c, Mark_Complete__c, CreatedDate
            FROM To_Do_Progress__c
            WHERE To_Do__c = :todoId
            WITH SYSTEM_MODE
            ORDER BY Progress_Date__c DESC, CreatedDate DESC
            LIMIT 200
        ];
    }
}