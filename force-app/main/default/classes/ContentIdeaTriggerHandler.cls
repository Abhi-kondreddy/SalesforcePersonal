/**
 * Keeps a content idea's stage, priority flag, and production to-dos in step.
 * Entering a stage creates that stage's template to-dos once. Becoming a priority promotes open tasks.
 * Dropping or archiving an idea cancels its open production tasks.
 */
public with sharing class ContentIdeaTriggerHandler {
    private static final Set<String> CANCEL_STAGES = new Set<String>{ 'Archived', 'Dropped' };

    public static void beforeInsert(List<Content_Idea__c> rows) {
        for (Content_Idea__c row : rows) {
            if (String.isBlank(row.Stage__c)) {
                row.Stage__c = 'Idea';
            }
            if (row.Is_Priority__c == true && !ContentStageConfig.isPriorityOrLater(row.Stage__c) && !ContentStageConfig.isTerminal(row.Stage__c)) {
                row.Stage__c = ContentStageConfig.priorityStage();
            }
            row.Stage_Changed_Date__c = Date.today();
            applyStageRules(row);
        }
    }

    public static void beforeUpdate(List<Content_Idea__c> rows, Map<Id, Content_Idea__c> oldMap) {
        for (Content_Idea__c row : rows) {
            Content_Idea__c previous = oldMap.get(row.Id);
            Boolean stageChanged = row.Stage__c != previous.Stage__c;
            if (!stageChanged && row.Is_Priority__c == true && previous.Is_Priority__c != true
                && !ContentStageConfig.isPriorityOrLater(row.Stage__c) && !ContentStageConfig.isTerminal(row.Stage__c)) {
                row.Stage__c = ContentStageConfig.priorityStage();
                stageChanged = true;
            } else if (!stageChanged && row.Is_Priority__c != true && previous.Is_Priority__c == true
                && ContentStageConfig.isPriorityOrLater(row.Stage__c)) {
                String fallback = ContentStageConfig.stageBeforePriority();
                if (fallback != null) {
                    row.Stage__c = fallback;
                    stageChanged = true;
                }
            }
            if (stageChanged) {
                row.Stage_Changed_Date__c = Date.today();
                applyStageRules(row);
            }
        }
    }

    public static void afterInsert(List<Content_Idea__c> rows) {
        createStageTasks(rows);
    }

    public static void afterUpdate(List<Content_Idea__c> rows, Map<Id, Content_Idea__c> oldMap) {
        List<Content_Idea__c> entered = new List<Content_Idea__c>();
        Set<Id> becamePriority = new Set<Id>();
        Set<Id> cancelled = new Set<Id>();
        for (Content_Idea__c row : rows) {
            Content_Idea__c previous = oldMap.get(row.Id);
            if (row.Stage__c != previous.Stage__c) {
                entered.add(row);
                if (CANCEL_STAGES.contains(row.Stage__c)) {
                    cancelled.add(row.Id);
                }
            }
            if (row.Is_Priority__c == true && previous.Is_Priority__c != true) {
                becamePriority.add(row.Id);
            }
        }
        promoteOpenTasks(becamePriority);
        cancelOpenTasks(cancelled);
        createStageTasks(entered);
    }

    private static void applyStageRules(Content_Idea__c row) {
        if (ContentStageConfig.isTerminal(row.Stage__c)) {
            row.Is_Priority__c = false;
        } else if (ContentStageConfig.isPriorityOrLater(row.Stage__c)) {
            row.Is_Priority__c = true;
            if (row.Priority_Since__c == null) {
                row.Priority_Since__c = Date.today();
            }
        }
    }

    private static void createStageTasks(List<Content_Idea__c> ideas) {
        if (ideas.isEmpty()) {
            return;
        }
        Map<String, To_Do__c> candidates = new Map<String, To_Do__c>();
        for (Content_Idea__c idea : ideas) {
            for (Content_Task_Template__mdt template : ContentStageConfig.templatesFor(idea.Stage__c, idea.Format__c)) {
                String key = taskKey(idea.Id, template.DeveloperName);
                Integer offset = template.Due_Offset_Days__c == null ? 0 : template.Due_Offset_Days__c.intValue();
                candidates.put(key, new To_Do__c(
                    Name = truncate(template.Task_Name__c + ': ' + idea.Name, 80),
                    Description__c = 'Created when "' + idea.Name + '" entered ' + idea.Stage__c + '.',
                    Type__c = ToDoConstants.TYPE_CONTENT,
                    Sub_Type__c = template.To_Do_Sub_Type__c,
                    Source__c = ToDoConstants.SOURCE_CONTENT_AUTO,
                    Status__c = ToDoConstants.STATUS_PRIORITIZED,
                    Is_Priority__c = true,
                    Priority_Since__c = Date.today(),
                    Priority_Level__c = template.Default_Priority__c,
                    Due_Date__c = Date.today().addDays(offset),
                    Content_Idea__c = idea.Id,
                    Content_Stage__c = idea.Stage__c,
                    Content_Task_Key__c = key
                ));
            }
        }
        if (candidates.isEmpty()) {
            return;
        }
        for (To_Do__c existing : [
            SELECT Content_Task_Key__c
            FROM To_Do__c
            WHERE Content_Task_Key__c IN :candidates.keySet()
            WITH SYSTEM_MODE
        ]) {
            candidates.remove(existing.Content_Task_Key__c);
        }
        if (!candidates.isEmpty()) {
            Database.insert(candidates.values(), AccessLevel.SYSTEM_MODE);
        }
    }

    private static void promoteOpenTasks(Set<Id> ideaIds) {
        if (ideaIds.isEmpty()) {
            return;
        }
        List<To_Do__c> updates = new List<To_Do__c>();
        for (To_Do__c row : [
            SELECT Id, Status__c, Is_Priority__c, Priority_Since__c
            FROM To_Do__c
            WHERE Content_Idea__c IN :ideaIds
                AND Is_Priority__c = FALSE
                AND Status__c NOT IN :ToDoConstants.CLOSED_STATUSES
            WITH SYSTEM_MODE
        ]) {
            ToDoController.applyPriority(row, Date.today());
            updates.add(new To_Do__c(Id = row.Id, Is_Priority__c = true, Priority_Since__c = row.Priority_Since__c, Status__c = row.Status__c));
        }
        if (!updates.isEmpty()) {
            Database.update(updates, AccessLevel.SYSTEM_MODE);
        }
    }

    private static void cancelOpenTasks(Set<Id> ideaIds) {
        if (ideaIds.isEmpty()) {
            return;
        }
        List<To_Do__c> updates = new List<To_Do__c>();
        for (To_Do__c row : [
            SELECT Id
            FROM To_Do__c
            WHERE Content_Idea__c IN :ideaIds
                AND Status__c NOT IN :ToDoConstants.CLOSED_STATUSES
                AND Source__c != :ToDoConstants.SOURCE_CONTENT_COMMENT
            WITH SYSTEM_MODE
        ]) {
            updates.add(new To_Do__c(Id = row.Id, Status__c = ToDoConstants.STATUS_CANCELLED));
        }
        if (!updates.isEmpty()) {
            Database.update(updates, AccessLevel.SYSTEM_MODE);
        }
    }

    @TestVisible
    private static String taskKey(Id ideaId, String templateName) {
        return String.valueOf(ideaId) + '-' + templateName;
    }

    private static String truncate(String value, Integer size) {
        return value == null || value.length() <= size ? value : value.left(size);
    }
}