/**
 * Covers repeat syncs, platform errors, run progress, and the guard branches of the Content Studio controllers.
 */
@isTest
private class ContentStudioEdgeCasesTest {
    @TestSetup
    static void setupAccess() {
        ContentTestDataFactory.grantAccess();
    }

    @isTest
    static void secondCommentSyncUpdatesExistingAndRereadsWaitingThreads() {
        Social_Account__c account = ContentTestDataFactory.createAccount('API');
        Posted_Content__c post = ContentTestDataFactory.createPost(account.Id, 'VID1', 5, 'Live');
        Content_Comment__c waiting = ContentTestDataFactory.createComment(post.Id, 'C2', 'Can you make a video on Bali?', false);
        waiting.Thread_Id__c = 'T2';
        Database.update(waiting, AccessLevel.SYSTEM_MODE);
        CommentTriageService.triage(new Set<Id>{ post.Id });
        Social_Sync_Run__c run = ContentTestDataFactory.createRun(account.Id, 'Metrics');
        Social_Sync_Run__c failed = ContentTestDataFactory.createRun(account.Id, 'Failed');
        Test.setMock(HttpCalloutMock.class, new ContentTestDataFactory.YouTubeMock());

        Test.startTest();
        Database.executeBatch(new SocialCommentsBatch(new List<Id>{ run.Id, failed.Id }), SocialCommentsBatch.SCOPE_SIZE);
        Test.stopTest();

        System.assertEquals(1, [SELECT COUNT() FROM Content_Comment__c WHERE External_Comment_Id__c = 'C2' WITH SYSTEM_MODE], 'Known comments are updated, not duplicated');
        System.assertEquals(5, [SELECT Like_Count__c FROM Content_Comment__c WHERE External_Comment_Id__c = 'C2' WITH SYSTEM_MODE].Like_Count__c);
        System.assertEquals('Completed', [SELECT Status__c FROM Social_Sync_Run__c WHERE Id = :run.Id WITH SYSTEM_MODE].Status__c);
        System.assertEquals('Failed', [SELECT Status__c FROM Social_Sync_Run__c WHERE Id = :failed.Id WITH SYSTEM_MODE].Status__c, 'Failed runs are left alone');
    }

    @isTest
    static void commentErrorsFinishAsPartial() {
        Social_Account__c account = ContentTestDataFactory.createAccount('API');
        ContentTestDataFactory.createPost(account.Id, 'VID1', 5, 'Live');
        Social_Sync_Run__c run = ContentTestDataFactory.createRun(account.Id, 'Metrics');
        Test.setMock(HttpCalloutMock.class, new StaticMock(500, ''));

        Test.startTest();
        Database.executeBatch(new SocialCommentsBatch(new List<Id>{ run.Id }), SocialCommentsBatch.SCOPE_SIZE);
        Test.stopTest();

        Social_Sync_Run__c finished = [SELECT Status__c, Error_Message__c FROM Social_Sync_Run__c WHERE Id = :run.Id WITH SYSTEM_MODE];
        System.assertEquals('Completed', finished.Status__c);
        System.assert(finished.Error_Message__c.contains('Comments failed'), finished.Error_Message__c);
        System.assertEquals('Partial', [SELECT Last_Sync_Status__c FROM Social_Account__c WHERE Id = :account.Id WITH SYSTEM_MODE].Last_Sync_Status__c);
    }

    @isTest
    static void metricsErrorsAreWarningsAndCheckpointsFreeze() {
        Social_Account__c account = ContentTestDataFactory.createAccount('API');
        ContentTestDataFactory.createPost(account.Id, 'VID1', 8, 'Live');
        Social_Sync_Run__c run = ContentTestDataFactory.createRun(account.Id, 'Scanning');
        Social_Sync_Run__c failed = ContentTestDataFactory.createRun(account.Id, 'Failed');
        Test.setMock(HttpCalloutMock.class, new StaticMock(500, '{"error":{"message":"quotaExceeded"}}'));

        Test.startTest();
        Database.executeBatch(new SocialMetricsBatch(new List<Id>{ run.Id, failed.Id }), SocialMetricsBatch.SCOPE_SIZE);
        Test.stopTest();

        Social_Sync_Run__c warned = [SELECT Error_Message__c FROM Social_Sync_Run__c WHERE Id = :run.Id WITH SYSTEM_MODE];
        System.assert(warned.Error_Message__c.contains('quotaExceeded'), warned.Error_Message__c);
        System.assertEquals('Live', [SELECT Availability__c FROM Posted_Content__c WHERE External_Post_Id__c = 'VID1' WITH SYSTEM_MODE].Availability__c,
            'A failed stats call never marks posts absent');
    }

    @isTest
    static void weekAndMonthCheckpointsAndRenamedTitles() {
        Social_Account__c account = ContentTestDataFactory.createAccount('API');
        Posted_Content__c week = ContentTestDataFactory.createPost(account.Id, 'VID1', 8, 'Live');
        week.Title__c = 'Old title';
        Database.update(week, AccessLevel.SYSTEM_MODE);
        Posted_Content__c month = ContentTestDataFactory.createPost(account.Id, 'VID2', 31, 'Live');
        Social_Sync_Run__c run = ContentTestDataFactory.createRun(account.Id, 'Scanning');
        Test.setMock(HttpCalloutMock.class, new ContentTestDataFactory.YouTubeMock());

        Test.startTest();
        Database.executeBatch(new SocialMetricsBatch(new List<Id>{ run.Id }), SocialMetricsBatch.SCOPE_SIZE);
        Test.stopTest();

        Posted_Content__c weekAfter = [SELECT Views_7d__c, Title__c FROM Posted_Content__c WHERE Id = :week.Id WITH SYSTEM_MODE];
        System.assertEquals(500, weekAfter.Views_7d__c);
        System.assertEquals('Video VID1', weekAfter.Title__c, 'A title changed on the platform is copied over');
        System.assertEquals(500, [SELECT Views_30d__c FROM Posted_Content__c WHERE Id = :month.Id WITH SYSTEM_MODE].Views_30d__c);
    }

    @isTest
    static void runRowsReportProgressForEachStep() {
        AsyncApexJob job = (AsyncApexJob) JSON.deserialize('{"JobItemsProcessed":1,"TotalJobItems":4}', AsyncApexJob.class);
        System.assertEquals(2, SocialSyncController.toRow(run('Queued', 0), null).percent);
        System.assertEquals(16, SocialSyncController.toRow(run('Scanning', 3), null).percent);
        SocialSyncController.RunRow metrics = SocialSyncController.toRow(run('Metrics', 0), job);
        System.assertEquals(43, metrics.percent);
        System.assertEquals(4, metrics.batchItemsTotal);
        System.assertEquals(77, SocialSyncController.toRow(run('Comments', 0), job).percent);
        System.assertEquals(100, SocialSyncController.toRow(run('Completed', 0), null).percent);
    }

    @isTest
    static void runHistoryReadsBatchProgress() {
        Social_Account__c account = ContentTestDataFactory.createAccount('API');
        Social_Sync_Run__c active = ContentTestDataFactory.createRun(account.Id, 'Metrics');

        Test.startTest();
        Id jobId = Database.executeBatch(new SocialMetricsBatch(new List<Id>()), 1);
        active.Batch_Job_Id__c = jobId;
        Database.update(active, AccessLevel.SYSTEM_MODE);
        List<SocialSyncController.RunRow> rows = SocialSyncController.getSyncStatus(account.Id).recentRuns;
        Test.stopTest();

        System.assertEquals(1, rows.size());
        System.assertEquals(true, rows[0].isActive);
    }

    @isTest
    static void syncGuardsExplainWhySyncIsBlocked() {
        Social_Account__c inactive = ContentTestDataFactory.createAccount('API');
        inactive.Is_Active__c = false;
        Database.update(inactive, AccessLevel.SYSTEM_MODE);
        Social_Account__c unknownPlatform = ContentTestDataFactory.createAccount('Manual');
        unknownPlatform.Sync_Mode__c = 'API';
        unknownPlatform.Platform_Config__c = 'Not_A_Platform';
        Database.update(unknownPlatform, AccessLevel.SYSTEM_MODE);
        Id deletedId = deletedAccountId();

        System.assertEquals('This account is inactive.', SocialSyncController.getSyncStatus(inactive.Id).blockedReason);
        System.assert(SocialSyncController.getSyncStatus(unknownPlatform.Id).blockedReason.contains('metadata'));
        System.assertEquals(3, countErrors(new List<Id>{ null, deletedId, null }));
    }

    @isTest
    static void youTubeClientHandlesOddResponses() {
        SocialSyncModels.ClientContext context = new SocialSyncModels.ClientContext();
        context.namedCredential = 'YouTube_Data';
        context.accountExternalId = 'UCmissing';
        context.uploadsPlaylistId = 'UUlist';
        YouTubeClient client = new YouTubeClient();
        Integer errors = 0;

        Test.startTest();
        Test.setMock(HttpCalloutMock.class, new StaticMock(200, '{"items":[]}'));
        try {
            client.getAccountStats(context);
        } catch (SocialSyncModels.SyncException ex) {
            errors++;
        }
        Test.setMock(HttpCalloutMock.class, new StaticMock(500, 'not json'));
        try {
            client.getPostPage(context, 'PAGE2');
        } catch (SocialSyncModels.SyncException ex) {
            errors++;
        }
        Test.setMock(HttpCalloutMock.class, new StaticMock(503, ''));
        try {
            client.getPostStats(context, new List<String>{ 'VID1' });
        } catch (SocialSyncModels.SyncException ex) {
            errors++;
        }
        context.namedCredential = null;
        try {
            client.getThreads(context, new List<String>{ 'T1' });
        } catch (SocialSyncModels.SyncException ex) {
            errors++;
        }
        System.assertEquals(4, errors);

        context.namedCredential = 'YouTube_Data';
        Test.setMock(HttpCalloutMock.class, new StaticMock(200,
            '{"nextPageToken":"NEXT","items":[{"id":"V9","snippet":{"title":"Untitled"},"statistics":{"viewCount":"abc"},'
            + '"contentDetails":{"videoId":"V9"}}]}'));
        List<SocialSyncModels.PostStats> stats = client.getPostStats(context, new List<String>{ 'V9' });
        System.assertEquals(null, stats[0].views, 'Unreadable numbers become blank');
        System.assertEquals(null, stats[0].likes);
        SocialSyncModels.PostPage page = client.getPostPage(context, null);
        System.assertEquals(null, page.posts[0].thumbnailUrl);
        System.assertEquals('NEXT', page.nextPageToken);

        Test.setMock(HttpCalloutMock.class, new StaticMock(200,
            '{"nextPageToken":"NEXT","items":[{"id":"T9","snippet":{"topLevelComment":{"id":"C9","snippet":{"textDisplay":"Hello"}}}}]}'));
        List<SocialSyncModels.CommentData> comments = client.getComments(context, 'V9', Datetime.newInstance(2000, 1, 1));
        System.assertEquals(3, comments.size(), 'Paging stops after the page limit');
        System.assertEquals('Hello', comments[0].text);
        System.assertEquals(null, comments[0].publishedAt);
        System.assertEquals(1, client.getThreads(context, new List<String>{ 'T9' }).size());

        Test.setMock(HttpCalloutMock.class, new StaticMock(403, '{"error":{"errors":[{"reason":"commentsDisabled"}]}}'));
        System.assertEquals(0, client.getThreads(context, new List<String>{ 'T9' }).size());
        Test.stopTest();
    }

    @isTest
    static void controllerGuardsRejectMissingRecords() {
        Id deletedId = deletedAccountId();
        Integer errors = 0;
        try {
            PostedContentController.getMetrics(null);
        } catch (AuraHandledException ex) {
            errors++;
        }
        try {
            PostedContentController.linkPost(deletedId, null);
        } catch (AuraHandledException ex) {
            errors++;
        }
        try {
            SocialLoggerController.logAccountSnapshot(null);
        } catch (AuraHandledException ex) {
            errors++;
        }
        try {
            SocialLoggerController.logManualPost(null);
        } catch (AuraHandledException ex) {
            errors++;
        }
        SocialLoggerController.AccountSnapshotInput snapshot = new SocialLoggerController.AccountSnapshotInput();
        snapshot.accountId = deletedId;
        snapshot.followers = 10;
        try {
            SocialLoggerController.logAccountSnapshot(snapshot);
        } catch (AuraHandledException ex) {
            errors++;
        }
        try {
            ContentIdeaController.getIdeaDetail(null);
        } catch (AuraHandledException ex) {
            errors++;
        }
        try {
            ContentIdeaController.getIdeaDetail(deletedId);
        } catch (AuraHandledException ex) {
            errors++;
        }
        try {
            ContentIdeaController.convertCommentToIdea(deletedId);
        } catch (AuraHandledException ex) {
            errors++;
        }
        System.assertEquals(8, errors);
    }

    @isTest
    static void ideaDetailListsPostsAndCompletedTasks() {
        Social_Account__c account = ContentTestDataFactory.createAccount('API');
        Content_Idea__c idea = ContentTestDataFactory.createIdea('Bali vlog', 'Short');
        Posted_Content__c post = ContentTestDataFactory.createPost(account.Id, 'VID1', 2, 'Live');
        PostedContentController.linkPost(post.Id, idea.Id);
        ContentIdeaController.setPriority(idea.Id, true);
        To_Do__c task = [SELECT Id FROM To_Do__c WHERE Content_Idea__c = :idea.Id WITH SYSTEM_MODE LIMIT 1];
        Database.update(new To_Do__c(Id = task.Id, Status__c = ToDoConstants.STATUS_COMPLETED), AccessLevel.SYSTEM_MODE);

        Test.startTest();
        ContentIdeaController.IdeaDetail detail = ContentIdeaController.getIdeaDetail(idea.Id);
        ContentIdeaController.Pipeline pipeline = ContentIdeaController.getPipeline(true);
        PostedContentController.linkPost(post.Id, null);
        Test.stopTest();

        System.assertEquals(1, detail.posts.size());
        System.assertEquals(1, detail.completedCount);
        System.assert(!pipeline.columns.isEmpty());
        System.assertEquals(null, [SELECT Content_Idea__c FROM Posted_Content__c WHERE Id = :post.Id WITH SYSTEM_MODE].Content_Idea__c);
    }

    @isTest
    static void inboxBuildsRowsWithoutUrlsAndSkipsReadComments() {
        Social_Account__c account = ContentTestDataFactory.createAccount('API');
        Posted_Content__c post = ContentTestDataFactory.createPost(account.Id, 'VID1', 2, 'Live');
        post.Post_Url__c = null;
        Database.update(post, AccessLevel.SYSTEM_MODE);
        Content_Comment__c comment = ContentTestDataFactory.createComment(post.Id, 'C1', 'Where is this?', false);
        comment.Status__c = 'Reviewed';
        Database.update(comment, AccessLevel.SYSTEM_MODE);

        ContentCommentController.markReviewed(new List<Id>{ comment.Id });
        ContentCommentController.Inbox inbox = ContentCommentController.getInbox('all', null, null);

        System.assertEquals(1, inbox.comments.size());
        System.assertEquals(null, inbox.comments[0].replyUrl);
        System.assertEquals('Reviewed', inbox.comments[0].status);
    }

    private static Integer countErrors(List<Id> accountIds) {
        Integer errors = 0;
        try {
            SocialSyncController.getSyncStatus(accountIds[0]);
        } catch (AuraHandledException ex) {
            errors++;
        }
        try {
            SocialSyncController.startSync(accountIds[1]);
        } catch (AuraHandledException ex) {
            errors++;
        }
        try {
            SocialSyncController.getSyncStatus(accountIds[2]);
        } catch (AuraHandledException ex) {
            errors++;
        }
        return errors;
    }

    private static Id deletedAccountId() {
        Social_Account__c account = new Social_Account__c(Name = 'Gone', Platform__c = 'YouTube', Sync_Mode__c = 'Manual');
        Database.insert(account, AccessLevel.SYSTEM_MODE);
        Database.delete(account, AccessLevel.SYSTEM_MODE);
        return account.Id;
    }

    private static Social_Sync_Run__c run(String status, Integer pages) {
        return new Social_Sync_Run__c(Status__c = status, Pages_Scanned__c = pages, Started_At__c = System.now().addMinutes(-2));
    }

    private class StaticMock implements HttpCalloutMock {
        private final Integer status;
        private final String body;

        StaticMock(Integer status, String body) {
            this.status = status;
            this.body = body;
        }

        public HttpResponse respond(HttpRequest request) {
            HttpResponse response = new HttpResponse();
            response.setStatusCode(status);
            response.setBody(body);
            return response;
        }
    }
}