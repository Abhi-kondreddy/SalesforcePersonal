/**
 * Keeps each idea's Posted Count in step when posts are linked, relinked, deleted, or restored.
 */
public with sharing class PostedContentTriggerHandler {
    /**
     * @param rows Trigger.new, or null on delete.
     * @param oldMap Trigger.oldMap, or null on insert and undelete.
     */
    public static void recountIdeas(List<Posted_Content__c> rows, Map<Id, Posted_Content__c> oldMap) {
        Set<Id> ideaIds = new Set<Id>();
        if (rows == null) {
            for (Posted_Content__c old : oldMap.values()) {
                ideaIds.add(old.Content_Idea__c);
            }
        } else {
            for (Posted_Content__c row : rows) {
                Posted_Content__c old = oldMap?.get(row.Id);
                if (old == null || old.Content_Idea__c != row.Content_Idea__c) {
                    ideaIds.add(row.Content_Idea__c);
                    ideaIds.add(old?.Content_Idea__c);
                }
            }
        }
        ideaIds.remove(null);
        if (!ideaIds.isEmpty()) {
            ContentIdeaRollupService.recalculate(ideaIds);
        }
    }
}