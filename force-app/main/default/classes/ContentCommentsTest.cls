/**
 * Covers comment triage, the reply to-do, and the comments inbox controller.
 */
@isTest
private class ContentCommentsTest {
    @TestSetup
    static void setupAccess() {
        ContentTestDataFactory.grantAccess();
    }

    @isTest
    static void categorizesByKeywords() {
        System.assertEquals('Spam', CommentTriageService.categorize('Sub4sub check my channel'));
        System.assertEquals('Idea', CommentTriageService.categorize('Please make a video about Kyoto'));
        System.assertEquals('Question', CommentTriageService.categorize('Which camera do you use?'));
        System.assertEquals('Criticism', CommentTriageService.categorize('The audio is bad'));
        System.assertEquals('Praise', CommentTriageService.categorize('Love this, so beautiful'));
        System.assertEquals('Other', CommentTriageService.categorize('First'));
        System.assertEquals('Other', CommentTriageService.categorize(null));
    }

    @isTest
    static void ownerReplyClearsTheCommentAndTheReplyToDo() {
        Social_Account__c account = ContentTestDataFactory.createAccount('API');
        Posted_Content__c post = ContentTestDataFactory.createPost(account.Id, 'VID1', 3, 'Live');
        Content_Comment__c question = ContentTestDataFactory.createComment(post.Id, 'C1', 'How much did it cost?', false);
        ContentTestDataFactory.createComment(post.Id, 'C2', 'sub4sub whatsapp me', false);

        Test.startTest();
        CommentTriageService.triage(new Set<Id>{ post.Id });
        CommentTriageService.refreshReplyToDos(new Set<Id>{ account.Id });
        Content_Comment__c waiting = [SELECT Needs_Reply__c, Category__c FROM Content_Comment__c WHERE Id = :question.Id WITH SYSTEM_MODE];
        System.assertEquals(true, waiting.Needs_Reply__c);
        System.assertEquals('Question', waiting.Category__c);
        System.assertEquals(false, [SELECT Needs_Reply__c FROM Content_Comment__c WHERE External_Comment_Id__c = 'C2' WITH SYSTEM_MODE].Needs_Reply__c, 'Spam never needs a reply');
        To_Do__c todo = [SELECT Name, Status__c, Is_Priority__c FROM To_Do__c WHERE Content_Task_Key__c = :CommentTriageService.replyKey(account.Id) WITH SYSTEM_MODE];
        System.assertEquals('Reply to 1 YouTube comment (1 unread)', todo.Name);
        System.assertEquals(true, todo.Is_Priority__c);

        Content_Comment__c reply = new Content_Comment__c(
            Posted_Content__c = post.Id,
            External_Comment_Id__c = 'C1.R1',
            Thread_Id__c = 'C1',
            Parent_Comment__c = question.Id,
            Comment_Text__c = 'About 2000 dollars',
            Published_At__c = System.now(),
            Is_Owner_Reply__c = true,
            Status__c = 'Reviewed'
        );
        Database.insert(reply, AccessLevel.SYSTEM_MODE);
        CommentTriageService.triage(new Set<Id>{ post.Id });
        CommentTriageService.refreshReplyToDos(new Set<Id>{ account.Id });
        Test.stopTest();

        Content_Comment__c answered = [SELECT Needs_Reply__c, Has_Owner_Reply__c, Status__c FROM Content_Comment__c WHERE Id = :question.Id WITH SYSTEM_MODE];
        System.assertEquals(false, answered.Needs_Reply__c);
        System.assertEquals(true, answered.Has_Owner_Reply__c);
        System.assertEquals('Replied', answered.Status__c);
        System.assertEquals(ToDoConstants.STATUS_COMPLETED, [SELECT Status__c FROM To_Do__c WHERE Id = :todo.Id WITH SYSTEM_MODE].Status__c,
            'The reply to-do completes when nothing is waiting');
    }

    @isTest
    static void completedReplyToDoReopensForNewComments() {
        Social_Account__c account = ContentTestDataFactory.createAccount('API');
        Posted_Content__c post = ContentTestDataFactory.createPost(account.Id, 'VID1', 3, 'Live');
        Database.insert(
            new To_Do__c(
                Name = 'Reply to 0 comments',
                Type__c = ToDoConstants.TYPE_CONTENT,
                Source__c = ToDoConstants.SOURCE_CONTENT_COMMENT,
                Status__c = ToDoConstants.STATUS_COMPLETED,
                Completed_Date__c = Date.today().addDays(-2),
                Content_Task_Key__c = CommentTriageService.replyKey(account.Id)
            ),
            AccessLevel.SYSTEM_MODE
        );
        ContentTestDataFactory.createComment(post.Id, 'C1', 'Where is this?', false);
        ContentTestDataFactory.createComment(post.Id, 'C2', 'What lens?', false);

        Test.startTest();
        CommentTriageService.triage(new Set<Id>{ post.Id });
        CommentTriageService.refreshReplyToDos(new Set<Id>{ account.Id });
        Test.stopTest();

        To_Do__c todo = [SELECT Name, Status__c, Is_Priority__c FROM To_Do__c WHERE Content_Task_Key__c = :CommentTriageService.replyKey(account.Id) WITH SYSTEM_MODE];
        System.assert(!ToDoConstants.CLOSED_STATUSES.contains(todo.Status__c), 'New comments reopen the reply to-do');
        System.assertEquals(true, todo.Is_Priority__c);
        System.assertEquals('Reply to 2 YouTube comments (2 unread)', todo.Name);
    }

    @isTest
    static void inboxFiltersAndActions() {
        Social_Account__c account = ContentTestDataFactory.createAccount('API');
        Posted_Content__c post = ContentTestDataFactory.createPost(account.Id, 'VID1', 3, 'Live');
        Content_Comment__c question = ContentTestDataFactory.createComment(post.Id, 'C1', 'Which drone is this?', false);
        Content_Comment__c idea = ContentTestDataFactory.createComment(post.Id, 'C2', 'Next video on Bali please', false);
        ContentTestDataFactory.createComment(post.Id, 'C3', 'Thanks all!', true);
        CommentTriageService.triage(new Set<Id>{ post.Id });

        Test.startTest();
        ContentCommentController.Inbox needsReply = ContentCommentController.getInbox(null, null, null);
        ContentCommentController.Inbox ideas = ContentCommentController.getInbox('ideas', null, post.Id);
        ContentCommentController.Inbox questions = ContentCommentController.getInbox('all', 'Question', null);
        ContentCommentController.markReviewed(new List<Id>{ question.Id });
        ContentCommentController.ignore(new List<Id>{ idea.Id });
        ContentCommentController.Inbox unread = ContentCommentController.getInbox('unread', null, null);
        Test.stopTest();

        System.assertEquals('needsReply', needsReply.filter);
        System.assertEquals(2, needsReply.needsReplyCount);
        System.assertEquals(2, needsReply.unreadCount, 'Owner replies are never unread');
        System.assertEquals(2, needsReply.comments.size());
        System.assertEquals(1, ideas.comments.size());
        System.assertEquals('https://www.youtube.com/watch?v=VID1&lc=C2', ideas.comments[0].replyUrl);
        System.assertEquals(1, questions.comments.size());
        System.assertEquals(0, unread.comments.size());
        System.assertEquals(1, unread.needsReplyCount, 'Reading a comment does not answer it; ignoring does');

        ContentCommentController.Inbox everything = ContentCommentController.getInbox('all', null, post.Id);
        System.assertEquals(3, everything.comments.size(), 'All includes the owner\'s own comment');
        Integer owned = 0;
        for (ContentCommentController.CommentRow row : everything.comments) {
            if (row.isOwnerReply) {
                owned++;
            }
        }
        System.assertEquals(1, owned, 'Only the owner comment is flagged as yours');

        String message;
        try {
            ContentCommentController.markReviewed(new List<Id>());
        } catch (AuraHandledException ex) {
            message = ex.getMessage();
        }
        System.assertNotEquals(null, message);
    }
}