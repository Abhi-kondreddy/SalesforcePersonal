@isTest
private class ContentCalendarControllerTest {
    @TestSetup
    static void setup() {
        ContentTestDataFactory.grantAccess();
    }

    @isTest
    static void scheduleListsDatedIdeasWithLabels() {
        Date today = Date.today();
        Content_Idea__c late = ContentTestDataFactory.createIdea('Late reel', 'Short');
        Content_Idea__c soon = ContentTestDataFactory.createIdea('Soon video', 'Long Video');
        Content_Idea__c undated = ContentTestDataFactory.createIdea('Someday', 'Short');
        Database.update(
            new List<Content_Idea__c>{
                new Content_Idea__c(Id = late.Id, Target_Publish_Date__c = today.addDays(-2)),
                new Content_Idea__c(Id = soon.Id, Target_Publish_Date__c = today.addDays(1)),
                new Content_Idea__c(Id = undated.Id, Stage__c = 'Scripting')
            },
            AccessLevel.SYSTEM_MODE
        );

        Test.startTest();
        ContentCalendarController.ScheduleDTO schedule = ContentCalendarController.getSchedule(today);
        Test.stopTest();

        Assert.areEqual(2, schedule.rows.size(), 'Both dated ideas are listed');
        Assert.areEqual('2 days late', schedule.rows[0].whenLabel, 'Overdue label');
        Assert.areEqual('Tomorrow', schedule.rows[1].whenLabel, 'Tomorrow label');
        Assert.areEqual(1, schedule.overdueCount, 'One overdue');
        Assert.areEqual(1, schedule.thisWeekCount, 'One this week');
        Assert.areEqual(1, schedule.unscheduledCount, 'Scripting idea without a date counts as unscheduled');
        Assert.areEqual(1, schedule.scheduledNext28Days, 'One upcoming');
    }

    @isTest
    static void datesCanBeMovedInBulk() {
        Content_Idea__c idea = ContentTestDataFactory.createIdea('Move me', 'Short');
        Date newDate = Date.today().addDays(5);

        Test.startTest();
        ContentCalendarController.saveDates(new List<Content_Idea__c>{ new Content_Idea__c(Id = idea.Id, Target_Publish_Date__c = newDate) });
        ContentCalendarController.saveDates(null);
        Test.stopTest();

        Assert.areEqual(newDate, [SELECT Target_Publish_Date__c FROM Content_Idea__c WHERE Id = :idea.Id].Target_Publish_Date__c, 'Date saved');
        try {
            ContentCalendarController.saveDates(new List<Content_Idea__c>{ new Content_Idea__c() });
            Assert.fail('Expected an error');
        } catch (AuraHandledException ex) {
            Assert.areEqual('Choose an idea to reschedule.', ex.getMessage(), 'Clear message');
        }
    }
}