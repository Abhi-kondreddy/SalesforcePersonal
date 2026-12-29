/**
 * Keeps Content_Shot__c.Is_Complete__c aligned with Status so the trip roll-up can count finished shots.
 */
public with sharing class ContentShotTriggerHandler {
    private static final Set<String> COMPLETE_STATUSES = new Set<String>{ 'Shot', 'Edited', 'Posted' };

    /**
     * Sets the complete checkbox from the shot status.
     *
     * @param records Shots being inserted or updated.
     */
    public static void applyCompletion(List<Content_Shot__c> records) {
        if (records == null) {
            return;
        }
        for (Content_Shot__c shot : records) {
            shot.Is_Complete__c = COMPLETE_STATUSES.contains(shot.Status__c);
        }
    }
}