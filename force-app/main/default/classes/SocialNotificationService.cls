/**
 * Sends the Content Studio bell and mobile notification. A notification failure never fails the sync.
 */
public without sharing class SocialNotificationService {
    public static final String TYPE_NAME = 'Content_Studio_Alert';

    @TestVisible
    private static Integer sentCount = 0;
    private static Id typeId;

    /**
     * @param title Notification title.
     * @param body Notification body.
     * @param targetId Record to open from the notification.
     */
    public static void notifyOwner(String title, String body, Id targetId) {
        try {
            if (targetId == null) {
                return;
            }
            if (typeId == null) {
                List<CustomNotificationType> types = [
                    SELECT Id FROM CustomNotificationType WHERE DeveloperName = :TYPE_NAME WITH SYSTEM_MODE LIMIT 1
                ];
                if (types.isEmpty()) {
                    return;
                }
                typeId = types[0].Id;
            }
            Messaging.CustomNotification notification = new Messaging.CustomNotification();
            notification.setNotificationTypeId(typeId);
            notification.setTitle(title.left(250));
            notification.setBody(body.left(750));
            notification.setTargetId(targetId);
            notification.send(new Set<String>{ UserInfo.getUserId() });
            sentCount++;
        } catch (Exception ex) {
            System.debug(LoggingLevel.WARN, 'Content Studio notification failed: ' + ex.getMessage());
        }
    }
}