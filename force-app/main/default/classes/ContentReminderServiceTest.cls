@isTest
private class ContentReminderServiceTest {
    @TestSetup
    static void setup() {
        ContentTestDataFactory.grantAccess();
    }

    @isTest
    static void ideasDueSoonAreReminded() {
        Date today = Date.today();
        Content_Idea__c tomorrow = ContentTestDataFactory.createIdea('Kyoto reel', 'Short');
        Content_Idea__c later = ContentTestDataFactory.createIdea('Gear video', 'Long Video');
        Content_Idea__c posted = ContentTestDataFactory.createIdea('Old one', 'Short');
        Database.update(
            new List<Content_Idea__c>{
                new Content_Idea__c(Id = tomorrow.Id, Target_Publish_Date__c = today.addDays(1)),
                new Content_Idea__c(Id = later.Id, Target_Publish_Date__c = today.addDays(10)),
                new Content_Idea__c(Id = posted.Id, Target_Publish_Date__c = today.addDays(3), Stage__c = 'Dropped')
            },
            AccessLevel.SYSTEM_MODE
        );

        Test.startTest();
        Integer sent = ContentReminderService.remindPublishDates(today);
        Test.stopTest();

        Assert.areEqual(1, sent, 'Only the open idea publishing tomorrow is reminded');
    }

    @isTest
    static void manualPostsAreRemindedOnDayOneSevenAndThirty() {
        Social_Account__c account = ContentTestDataFactory.createAccount('Manual');
        List<Posted_Content__c> posts = new List<Posted_Content__c>{
            ContentTestDataFactory.createPost(account.Id, 'm1', 1, 'Live'),
            ContentTestDataFactory.createPost(account.Id, 'm7', 7, 'Live'),
            ContentTestDataFactory.createPost(account.Id, 'm30', 30, 'Live'),
            ContentTestDataFactory.createPost(account.Id, 'm5', 5, 'Live'),
            ContentTestDataFactory.createPost(account.Id, 'logged', 7, 'Live'),
            ContentTestDataFactory.createPost(account.Id, 'synced', 7, 'Live')
        };
        for (Posted_Content__c post : posts) {
            post.Is_Manual__c = post.External_Post_Id__c != 'synced';
            post.Last_Snapshot_Date__c = post.External_Post_Id__c == 'logged' ? Date.today() : null;
        }
        Database.update(posts, AccessLevel.SYSTEM_MODE);

        Test.startTest();
        Integer sent = ContentReminderService.sendReminders(Date.today());
        Test.stopTest();

        Assert.areEqual(3, sent, 'Day 1, 7, and 30 manual posts not yet logged today');
    }
}