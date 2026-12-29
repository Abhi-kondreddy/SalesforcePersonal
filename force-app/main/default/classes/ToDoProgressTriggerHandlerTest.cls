/**
 * Covers the progress trigger when entries are inserted outside the controller.
 */
@isTest
private class ToDoProgressTriggerHandlerTest {
    @TestSetup
    static void setupAccess() {
        ToDoTestDataFactory.grantAccess();
    }

    @isTest
    static void userUpdateAndCompletionChangeParent() {
        To_Do__c todo = ToDoTestDataFactory.createPriority('Direct progress', Date.today().addDays(-1));
        insert new To_Do_Progress__c(
            To_Do__c = todo.Id,
            Progress_Date__c = Date.today().addDays(-1),
            Progress_Percent__c = 20,
            Entry_Type__c = ToDoConstants.ENTRY_USER,
            Unique_Key__c = ToDoConstants.progressKey(todo.Id, Date.today().addDays(-1)),
            Details__c = 'Started'
        );
        To_Do__c inProgress = [SELECT Status__c, Last_Progress_Date__c FROM To_Do__c WHERE Id = :todo.Id];
        System.assertEquals(ToDoConstants.STATUS_IN_PROGRESS, inProgress.Status__c);
        System.assertEquals(Date.today().addDays(-1), inProgress.Last_Progress_Date__c);

        To_Do_Progress__c done = new To_Do_Progress__c(
            To_Do__c = todo.Id,
            Progress_Date__c = Date.today(),
            Progress_Percent__c = 80,
            Mark_Complete__c = true,
            Entry_Type__c = ToDoConstants.ENTRY_USER,
            Unique_Key__c = ToDoConstants.progressKey(todo.Id, Date.today()),
            Details__c = 'Finished'
        );
        insert done;
        To_Do__c completed = [SELECT Status__c, Completed_Date__c, Last_Progress_Date__c FROM To_Do__c WHERE Id = :todo.Id];
        System.assertEquals(ToDoConstants.STATUS_COMPLETED, completed.Status__c);
        System.assertEquals(Date.today(), completed.Completed_Date__c);
        System.assertEquals(Date.today(), completed.Last_Progress_Date__c);
    }
}