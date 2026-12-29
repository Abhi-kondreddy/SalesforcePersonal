/**
 * Marks priority to-dos Abandoned when they have no user progress for the checked day. Bill, fitness, and comment
 * to-dos and items On Hold or Missed are left alone.
 * After the batch finishes, daily fitness scoring and travel promotion run.
 */
public without sharing class ToDoNightlyBatch implements Database.Batchable<SObject>, Database.Stateful {
    private Date checkDate;
    public Integer abandonedCount = 0;

    public ToDoNightlyBatch() {
        this(Date.today().addDays(-1));
    }

    /**
     * @param checkDate The day that must already have a user progress entry. The scheduled job uses yesterday.
     */
    public ToDoNightlyBatch(Date checkDate) {
        this.checkDate = checkDate == null ? Date.today().addDays(-1) : checkDate;
    }

    /**
     * @param context Batch context.
     * @return Priority to-dos that were already priority on the checked day and have no user progress for it.
     */
    public Database.QueryLocator start(Database.BatchableContext context) {
        Date activityDate = checkDate;
        Set<String> closedStatuses = new Set<String>(ToDoConstants.CLOSED_STATUSES);
        closedStatuses.addAll(ToDoConstants.PAUSED_STATUSES);
        Set<String> skippedSources = ToDoConstants.NO_DAILY_UPDATE_SOURCES;
        return Database.getQueryLocator([
            SELECT Id, Status__c, Abandoned_Days__c
            FROM To_Do__c
            WHERE Is_Priority__c = TRUE
                AND Status__c NOT IN :closedStatuses
                AND Source__c NOT IN :skippedSources
                AND Priority_Since__c <= :activityDate
            WITH SYSTEM_MODE
        ]);
    }

    /**
     * @param context Batch context.
     * @param scope Priority to-dos missing a user update for the checked day.
     */
    public void execute(Database.BatchableContext context, List<To_Do__c> scope) {
        if (scope == null || scope.isEmpty()) {
            return;
        }
        Set<String> keys = new Set<String>();
        for (To_Do__c row : scope) {
            keys.add(ToDoConstants.progressKey(row.Id, checkDate));
        }
        Map<String, String> entryTypeByKey = new Map<String, String>();
        for (To_Do_Progress__c entry : [
            SELECT Unique_Key__c, Entry_Type__c
            FROM To_Do_Progress__c
            WHERE Unique_Key__c IN :keys
            WITH SYSTEM_MODE
        ]) {
            entryTypeByKey.put(entry.Unique_Key__c, entry.Entry_Type__c);
        }

        List<To_Do_Progress__c> entries = new List<To_Do_Progress__c>();
        List<To_Do__c> parents = new List<To_Do__c>();
        for (To_Do__c row : scope) {
            String key = ToDoConstants.progressKey(row.Id, checkDate);
            if (entryTypeByKey.get(key) == ToDoConstants.ENTRY_USER) {
                continue;
            }
            entries.add(new To_Do_Progress__c(
                Unique_Key__c = key,
                To_Do__c = row.Id,
                Progress_Date__c = checkDate,
                Status__c = ToDoConstants.STATUS_MISSED,
                Reason__c = ToDoConstants.ABANDONED_DETAILS,
                Entry_Type__c = ToDoConstants.ENTRY_ABANDONED,
                Details__c = ToDoConstants.ABANDONED_DETAILS
            ));
            To_Do__c parent = new To_Do__c(Id = row.Id, Status__c = ToDoConstants.STATUS_ABANDONED);
            if (!entryTypeByKey.containsKey(key)) {
                Decimal days = row.Abandoned_Days__c == null ? 0 : row.Abandoned_Days__c;
                parent.Abandoned_Days__c = days + 1;
                abandonedCount++;
            }
            parents.add(parent);
        }
        if (!entries.isEmpty()) {
            Database.upsert(entries, To_Do_Progress__c.Unique_Key__c, true, AccessLevel.SYSTEM_MODE);
        }
        if (!parents.isEmpty()) {
            Database.update(parents, AccessLevel.SYSTEM_MODE);
        }
    }

    /**
     * @param context Batch context.
     */
    public void finish(Database.BatchableContext context) {
        System.enqueueJob(new ToDoDailySetupQueueable());
    }
}