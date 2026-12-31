/**
 * Keeps Media__c.Is_Complete__c aligned with Status so the trip roll-up can count finished media.
 */
public with sharing class MediaTriggerHandler {
    private static final Set<String> COMPLETE_STATUSES = new Set<String>{ 'Captured', 'Edited', 'Posted' };

    /**
     * Sets the complete checkbox from the media status.
     *
     * @param records Media being inserted or updated.
     */
    public static void applyCompletion(List<Media__c> records) {
        if (records == null) {
            return;
        }
        for (Media__c media : records) {
            media.Is_Complete__c = COMPLETE_STATUSES.contains(media.Status__c);
        }
    }
}