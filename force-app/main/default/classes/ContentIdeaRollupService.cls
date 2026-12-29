/**
 * Rolls task counts, time spent, and posted versions up to content ideas, and moves an idea to its next stage
 * when every task for an auto-advance stage is closed.
 */
public without sharing class ContentIdeaRollupService {
    /**
     * @param todoIds To-dos that changed. Their content ideas are recalculated.
     */
    public static void recalculateForToDos(Set<Id> todoIds) {
        if (todoIds == null || todoIds.isEmpty()) {
            return;
        }
        Set<Id> ideaIds = new Set<Id>();
        for (To_Do__c row : [SELECT Content_Idea__c FROM To_Do__c WHERE Id IN :todoIds AND Content_Idea__c != NULL WITH SYSTEM_MODE]) {
            ideaIds.add(row.Content_Idea__c);
        }
        recalculate(ideaIds);
    }

    /**
     * @param ideaIds Content ideas to recalculate.
     */
    public static void recalculate(Set<Id> ideaIds) {
        if (ideaIds == null || ideaIds.isEmpty()) {
            return;
        }
        Map<Id, Content_Idea__c> ideas = new Map<Id, Content_Idea__c>([
            SELECT Id, Stage__c, Format__c, Open_Tasks__c, Completed_Tasks__c, Total_Time_Spent_Minutes__c, Posted_Count__c
            FROM Content_Idea__c
            WHERE Id IN :ideaIds
            WITH SYSTEM_MODE
        ]);
        if (ideas.isEmpty()) {
            return;
        }
        Map<Id, Counts> countsByIdea = new Map<Id, Counts>();
        for (Id ideaId : ideas.keySet()) {
            countsByIdea.put(ideaId, new Counts());
        }
        for (To_Do__c row : [
            SELECT Content_Idea__c, Status__c, Content_Stage__c, Source__c
            FROM To_Do__c
            WHERE Content_Idea__c IN :ideas.keySet()
            WITH SYSTEM_MODE
        ]) {
            if (row.Source__c == ToDoConstants.SOURCE_CONTENT_COMMENT) {
                continue;
            }
            Counts counts = countsByIdea.get(row.Content_Idea__c);
            Boolean closed = ToDoConstants.CLOSED_STATUSES.contains(row.Status__c);
            Boolean done = row.Status__c == ToDoConstants.STATUS_COMPLETED;
            if (!closed) {
                counts.open++;
            }
            if (done) {
                counts.completed++;
            }
            if (row.Content_Stage__c != null && row.Content_Stage__c == ideas.get(row.Content_Idea__c).Stage__c) {
                counts.stageTotal++;
                if (closed) {
                    counts.stageClosed++;
                }
                if (done) {
                    counts.stageCompleted++;
                }
            }
        }
        for (AggregateResult result : [
            SELECT To_Do__r.Content_Idea__c ideaId, SUM(Time_Spent_Minutes__c) minutes
            FROM To_Do_Progress__c
            WHERE To_Do__r.Content_Idea__c IN :ideas.keySet()
            WITH SYSTEM_MODE
            GROUP BY To_Do__r.Content_Idea__c
        ]) {
            Decimal minutes = (Decimal) result.get('minutes');
            countsByIdea.get((Id) result.get('ideaId')).minutes = minutes == null ? 0 : minutes;
        }
        for (AggregateResult result : [
            SELECT Content_Idea__c ideaId, COUNT(Id) total
            FROM Posted_Content__c
            WHERE Content_Idea__c IN :ideas.keySet()
            WITH SYSTEM_MODE
            GROUP BY Content_Idea__c
        ]) {
            countsByIdea.get((Id) result.get('ideaId')).posted = (Integer) result.get('total');
        }

        List<Content_Idea__c> updates = new List<Content_Idea__c>();
        for (Content_Idea__c idea : ideas.values()) {
            Counts counts = countsByIdea.get(idea.Id);
            Content_Idea__c updateRow = new Content_Idea__c(Id = idea.Id);
            Boolean dirty = false;
            if (idea.Open_Tasks__c != counts.open) {
                updateRow.Open_Tasks__c = counts.open;
                dirty = true;
            }
            if (idea.Completed_Tasks__c != counts.completed) {
                updateRow.Completed_Tasks__c = counts.completed;
                dirty = true;
            }
            if (idea.Total_Time_Spent_Minutes__c != counts.minutes) {
                updateRow.Total_Time_Spent_Minutes__c = counts.minutes;
                dirty = true;
            }
            if (idea.Posted_Count__c != counts.posted) {
                updateRow.Posted_Count__c = counts.posted;
                dirty = true;
            }
            Content_Stage__mdt stage = ContentStageConfig.stageFor(idea.Stage__c);
            if (stage != null && stage.Auto_Advance__c && counts.stageTotal > 0
                && counts.stageClosed == counts.stageTotal && counts.stageCompleted > 0) {
                String next = ContentStageConfig.nextStage(idea.Stage__c, idea.Format__c);
                if (next != null) {
                    updateRow.Stage__c = next;
                    dirty = true;
                }
            }
            if (dirty) {
                updates.add(updateRow);
            }
        }
        if (!updates.isEmpty()) {
            Database.update(updates, AccessLevel.SYSTEM_MODE);
        }
    }

    private class Counts {
        Integer open = 0;
        Integer completed = 0;
        Integer stageTotal = 0;
        Integer stageClosed = 0;
        Integer stageCompleted = 0;
        Integer posted = 0;
        Decimal minutes = 0;
    }
}