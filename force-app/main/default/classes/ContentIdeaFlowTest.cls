/**
 * Covers the idea pipeline: priority stage, template tasks, rollups, auto-advance, and the idea controller.
 */
@isTest
private class ContentIdeaFlowTest {
    @TestSetup
    static void setupAccess() {
        ContentTestDataFactory.grantAccess();
    }

    @isTest
    static void priorityCreatesTasksAndCompletingThemAdvancesTheStage() {
        Content_Idea__c idea = ContentTestDataFactory.createIdea('Bali vlog', 'Short');

        Test.startTest();
        ContentIdeaController.setPriority(idea.Id, true);
        Content_Idea__c prioritized = [SELECT Stage__c, Is_Priority__c, Priority_Since__c, Open_Tasks__c FROM Content_Idea__c WHERE Id = :idea.Id WITH SYSTEM_MODE];
        System.assertEquals('Prioritized', prioritized.Stage__c, 'Becoming a priority moves the idea to the priority stage');
        System.assertNotEquals(null, prioritized.Priority_Since__c);

        List<To_Do__c> tasks = [
            SELECT Id, Status__c, Is_Priority__c, Source__c, Type__c, Content_Stage__c
            FROM To_Do__c
            WHERE Content_Idea__c = :idea.Id WITH SYSTEM_MODE
        ];
        System.assertEquals(1, tasks.size(), 'The priority stage creates its template task');
        System.assertEquals(true, tasks[0].Is_Priority__c, 'Template tasks join the priority list');
        System.assertEquals(ToDoConstants.SOURCE_CONTENT_AUTO, tasks[0].Source__c);
        System.assertEquals(1, prioritized.Open_Tasks__c);

        Database.update(new To_Do__c(Id = tasks[0].Id, Status__c = ToDoConstants.STATUS_COMPLETED), AccessLevel.SYSTEM_MODE);
        Content_Idea__c filming = [SELECT Stage__c, Completed_Tasks__c FROM Content_Idea__c WHERE Id = :idea.Id WITH SYSTEM_MODE];
        System.assertEquals('Filming', filming.Stage__c, 'Finishing every task of an auto-advance stage moves the idea on');
        System.assertEquals(1, filming.Completed_Tasks__c);
        System.assertEquals(1, [SELECT COUNT() FROM To_Do__c WHERE Content_Idea__c = :idea.Id AND Content_Stage__c = 'Filming' WITH SYSTEM_MODE]);

        ContentIdeaController.setPriority(idea.Id, true);
        System.assertEquals(2, [SELECT COUNT() FROM To_Do__c WHERE Content_Idea__c = :idea.Id WITH SYSTEM_MODE], 'Saving again does not duplicate template tasks');
        Test.stopTest();
    }

    @isTest
    static void shortsSkipTheThumbnailStage() {
        System.assertEquals('Scheduled', ContentStageConfig.nextStage('Editing', 'Short'), 'Shorts have no thumbnail task');
        System.assertEquals('Thumbnail', ContentStageConfig.nextStage('Editing', 'Long Video'));
        System.assertEquals(true, ContentStageConfig.isPriorityOrLater('Editing'));
        System.assertEquals(false, ContentStageConfig.isPriorityOrLater('Idea'));
        System.assertEquals(true, ContentStageConfig.isTerminal('Dropped'));
    }

    @isTest
    static void removingPriorityAndDroppingCleanUp() {
        Content_Idea__c idea = ContentTestDataFactory.createIdea('Tokyo food', 'Long Video');
        ContentIdeaController.setPriority(idea.Id, true);

        Test.startTest();
        ContentIdeaController.setPriority(idea.Id, false);
        System.assertEquals(ContentStageConfig.stageBeforePriority(), [SELECT Stage__c FROM Content_Idea__c WHERE Id = :idea.Id WITH SYSTEM_MODE].Stage__c);

        ContentIdeaController.moveStage(idea.Id, 'Dropped');
        Test.stopTest();

        System.assertEquals(0, [
            SELECT COUNT() FROM To_Do__c WHERE Content_Idea__c = :idea.Id AND Status__c NOT IN :ToDoConstants.CLOSED_STATUSES WITH SYSTEM_MODE
        ], 'Dropping an idea cancels its open tasks');
        System.assertEquals(false, [SELECT Is_Priority__c FROM Content_Idea__c WHERE Id = :idea.Id WITH SYSTEM_MODE].Is_Priority__c);
    }

    @isTest
    static void controllerBuildsPipelineAndCreatesTasks() {
        Id ideaId = ContentIdeaController.quickAddIdea('  Street food tour  ', 'Long Video', 'You will not believe this');
        Content_Idea__c other = ContentTestDataFactory.createIdea('Hidden waterfall', 'Reel');
        ContentIdeaController.setPriority(other.Id, true);

        Test.startTest();
        ContentIdeaController.Pipeline pipeline = ContentIdeaController.getPipeline(false);
        Id taskId = ContentIdeaController.createTask(buildTask(ideaId, 'Research locations', true));
        ContentIdeaController.IdeaDetail detail = ContentIdeaController.getIdeaDetail(ideaId);
        Test.stopTest();

        Integer ideaCount = 0;
        for (ContentIdeaController.StageColumn column : pipeline.columns) {
            ideaCount += column.count;
            System.assertNotEquals('Archived', column.value, 'Closed stages are hidden by default');
        }
        System.assertEquals(2, ideaCount);
        To_Do__c task = [SELECT Is_Priority__c, Type__c, Content_Idea__c FROM To_Do__c WHERE Id = :taskId WITH SYSTEM_MODE];
        System.assertEquals(true, task.Is_Priority__c, 'Move to priority puts the task on the priority list');
        System.assertEquals(ToDoConstants.TYPE_CONTENT, task.Type__c);
        System.assertEquals('Street food tour', detail.idea.name);
        System.assert(detail.tasks.size() >= 1);
        System.assert(!detail.stageOptions.isEmpty());
    }

    @isTest
    static void controllerRejectsBadInput() {
        Content_Idea__c idea = ContentTestDataFactory.createIdea('Posted one', 'Short');
        ContentIdeaController.moveStage(idea.Id, 'Posted');
        Integer errors = 0;
        try {
            ContentIdeaController.quickAddIdea(' ', null, null);
        } catch (AuraHandledException ex) {
            errors++;
        }
        try {
            ContentIdeaController.moveStage(idea.Id, 'Not a stage');
        } catch (AuraHandledException ex) {
            errors++;
        }
        try {
            ContentIdeaController.setPriority(idea.Id, true);
        } catch (AuraHandledException ex) {
            errors++;
        }
        try {
            ContentIdeaController.createTask(buildTask(idea.Id, '', false));
        } catch (AuraHandledException ex) {
            errors++;
        }
        System.assertEquals(4, errors);
    }

    @isTest
    static void commentBecomesAnIdea() {
        Social_Account__c account = ContentTestDataFactory.createAccount('API');
        Posted_Content__c post = ContentTestDataFactory.createPost(account.Id, 'VID1', 3, 'Live');
        Content_Comment__c comment = ContentTestDataFactory.createComment(post.Id, 'C1', 'Please make a video on Bali', false);

        Test.startTest();
        Id ideaId = ContentIdeaController.convertCommentToIdea(comment.Id);
        Test.stopTest();

        Content_Idea__c idea = [SELECT Source__c, Source_Comment__c, Stage__c FROM Content_Idea__c WHERE Id = :ideaId WITH SYSTEM_MODE];
        System.assertEquals('Comment', idea.Source__c);
        System.assertEquals(comment.Id, idea.Source_Comment__c);
        Content_Comment__c updated = [SELECT Converted_To_Idea__c, Status__c FROM Content_Comment__c WHERE Id = :comment.Id WITH SYSTEM_MODE];
        System.assertEquals(true, updated.Converted_To_Idea__c);
        System.assertEquals('Reviewed', updated.Status__c);
    }

    @isTest
    static void loggedTimeRollsUpToTheIdea() {
        Content_Idea__c idea = ContentTestDataFactory.createIdea('Night market', 'Short');
        ContentIdeaController.setPriority(idea.Id, true);
        To_Do__c task = [SELECT Id FROM To_Do__c WHERE Content_Idea__c = :idea.Id WITH SYSTEM_MODE LIMIT 1];

        Test.startTest();
        Database.insert(
            new To_Do_Progress__c(
                To_Do__c = task.Id,
                Progress_Date__c = Date.today(),
                Progress_Percent__c = 50,
                Time_Spent_Minutes__c = 45,
                Entry_Type__c = ToDoConstants.ENTRY_USER,
                Unique_Key__c = ToDoConstants.progressKey(task.Id, Date.today())
            ),
            AccessLevel.SYSTEM_MODE
        );
        Test.stopTest();

        System.assertEquals(45, [SELECT Total_Time_Spent_Minutes__c FROM Content_Idea__c WHERE Id = :idea.Id WITH SYSTEM_MODE].Total_Time_Spent_Minutes__c);
    }

    private static ContentIdeaController.ContentTaskInput buildTask(Id ideaId, String name, Boolean moveToPriority) {
        ContentIdeaController.ContentTaskInput input = new ContentIdeaController.ContentTaskInput();
        input.ideaId = ideaId;
        input.name = name;
        input.subType = 'Script';
        input.priorityLevel = 'High';
        input.dueDate = Date.today().addDays(3);
        input.moveToPriority = moveToPriority;
        return input;
    }
}