/**
 * Sends the Personal Tracker bell and mobile notification. A notification failure never fails the caller.
 */
public without sharing class TrackerNotificationService {
    public static final String TYPE_NAME = 'Personal_Tracker_Alert';
    private static final String HOME_PAGE_REF = '{"type":"standard__namedPage","attributes":{"pageName":"home"}}';

    @TestVisible
    private static List<String> sentTitles = new List<String>();
    private static Id typeId;

    /**
     * @param title Notification title.
     * @param body Notification body.
     * @param targetId Record to open from the notification. When null the notification opens Home.
     */
    public static void notifyOwner(String title, String body, Id targetId) {
        try {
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
            if (targetId != null) {
                notification.setTargetId(targetId);
            } else {
                notification.setTargetPageRef(HOME_PAGE_REF);
            }
            notification.send(new Set<String>{ UserInfo.getUserId() });
            sentTitles.add(title);
        } catch (Exception ex) {
            System.debug(LoggingLevel.WARN, 'Personal Tracker notification failed: ' + ex.getMessage());
        }
    }
}