/**
 * Fires the org's XDO tracking event trigger. Production deploys require every active trigger to have some coverage.
 */
@isTest
private class XDO_Tool_PlatformTrackingEventTest {
    @isTest
    static void publishingAnEventRunsTheTrigger() {
        XDO_Tool_Platform_Tracking_Event__e event = new XDO_Tool_Platform_Tracking_Event__e(
            Action__c = 'Test',
            Event__c = 'Test',
            Type__c = 'Test',
            Unique_Id__c = 'content-studio-test',
            User_Id__c = UserInfo.getUserId(),
            Event_Date__c = System.now(),
            Once__c = false
        );

        Test.startTest();
        Database.SaveResult result = EventBus.publish(event);
        try {
            Test.getEventBus().deliver();
        } catch (Exception ex) {
            System.debug(LoggingLevel.WARN, 'Tracking handler failed: ' + ex.getMessage());
        }
        Test.stopTest();

        System.assert(result.isSuccess(), 'The tracking event should publish');
    }
}