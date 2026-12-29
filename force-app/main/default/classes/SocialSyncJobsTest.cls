/**
 * Covers the channel scan, metrics batch, and comments batch against a mocked YouTube Data API.
 */
@isTest
private class SocialSyncJobsTest {
    @TestSetup
    static void setupAccess() {
        ContentTestDataFactory.grantAccess();
    }

    @isTest
    static void scanCreatesUpdatesRestoresAndMarksAbsent() {
        Social_Account__c account = ContentTestDataFactory.createAccount('API');
        Posted_Content__c restored = ContentTestDataFactory.createPost(account.Id, 'VID1', 20, 'Absent');
        Posted_Content__c deleted = ContentTestDataFactory.createPost(account.Id, 'OLD1', 40, 'Live');
        Posted_Content__c manual = ContentTestDataFactory.createPost(account.Id, 'MANUAL-1', 5, 'Live');
        manual.Is_Manual__c = true;
        Database.update(manual, AccessLevel.SYSTEM_MODE);
        Social_Sync_Run__c run = ContentTestDataFactory.createRun(account.Id, 'Queued');
        Test.setMock(HttpCalloutMock.class, new ContentTestDataFactory.YouTubeMock());

        Test.startTest();
        System.enqueueJob(new SocialChannelScanQueueable(new List<Id>{ run.Id }));
        Test.stopTest();

        Map<String, Posted_Content__c> posts = new Map<String, Posted_Content__c>();
        for (Posted_Content__c post : [SELECT External_Post_Id__c, Availability__c, First_Seen__c, Absent_Since__c, Thumbnail_Url__c FROM Posted_Content__c WITH SYSTEM_MODE]) {
            posts.put(post.External_Post_Id__c, post);
        }
        System.assertEquals('Live', posts.get('VID1').Availability__c, 'A video found again is restored');
        System.assertEquals('Live', posts.get('VID2').Availability__c, 'A new video is created');
        System.assertNotEquals(null, posts.get('VID2').First_Seen__c);
        System.assertEquals('https://img/VID2.jpg', posts.get('VID2').Thumbnail_Url__c);
        System.assertEquals('Absent', posts.get('OLD1').Availability__c, 'A video missing from a full scan is marked absent');
        System.assertEquals(Date.today(), posts.get('OLD1').Absent_Since__c);
        System.assertEquals('Live', posts.get('MANUAL-1').Availability__c, 'Manual posts are never marked absent');
        System.assertEquals(false, posts.containsKey('PRIVATE1'), 'Private videos are skipped');

        Social_Sync_Run__c finished = [
            SELECT Status__c, Videos_Found__c, Videos_Created__c, Videos_Updated__c, Videos_Restored__c, Videos_Marked_Absent__c, Pages_Scanned__c
            FROM Social_Sync_Run__c WHERE Id = :run.Id WITH SYSTEM_MODE
        ];
        System.assertEquals('Scanning', finished.Status__c);
        System.assertEquals(2, finished.Videos_Found__c);
        System.assertEquals(1, finished.Videos_Created__c);
        System.assertEquals(1, finished.Videos_Updated__c);
        System.assertEquals(1, finished.Videos_Restored__c);
        System.assertEquals(1, finished.Videos_Marked_Absent__c);
        System.assertEquals(1, finished.Pages_Scanned__c);

        Social_Account__c synced = [SELECT Current_Followers__c, Current_Total_Views__c, Handle__c, Last_Full_Scan__c FROM Social_Account__c WHERE Id = :account.Id WITH SYSTEM_MODE];
        System.assertEquals(1200, synced.Current_Followers__c);
        System.assertEquals(50000, synced.Current_Total_Views__c);
        System.assertEquals('@mychannel', synced.Handle__c);
        System.assertNotEquals(null, synced.Last_Full_Scan__c);
        System.assertEquals(1, [SELECT COUNT() FROM Account_Snapshot__c WHERE Social_Account__c = :account.Id WITH SYSTEM_MODE]);
    }

    @isTest
    static void failedScanMarksNothingAbsent() {
        Social_Account__c account = ContentTestDataFactory.createAccount('API');
        ContentTestDataFactory.createPost(account.Id, 'OLD1', 40, 'Live');
        Social_Sync_Run__c run = ContentTestDataFactory.createRun(account.Id, 'Queued');
        ContentTestDataFactory.YouTubeMock mock = new ContentTestDataFactory.YouTubeMock();
        mock.channelStatus = 403;
        Test.setMock(HttpCalloutMock.class, mock);

        Test.startTest();
        System.enqueueJob(new SocialChannelScanQueueable(new List<Id>{ run.Id }));
        Test.stopTest();

        Social_Sync_Run__c failed = [SELECT Status__c, Error_Message__c FROM Social_Sync_Run__c WHERE Id = :run.Id WITH SYSTEM_MODE];
        System.assertEquals('Failed', failed.Status__c);
        System.assert(failed.Error_Message__c.contains('API key not valid'), failed.Error_Message__c);
        System.assertEquals('Failed', [SELECT Last_Sync_Status__c FROM Social_Account__c WHERE Id = :account.Id WITH SYSTEM_MODE].Last_Sync_Status__c);
        System.assertEquals('Live', [SELECT Availability__c FROM Posted_Content__c WHERE External_Post_Id__c = 'OLD1' WITH SYSTEM_MODE].Availability__c);
    }

    @isTest
    static void metricsBatchUpdatesTotalsSnapshotsAndAbsence() {
        Social_Account__c account = ContentTestDataFactory.createAccount('API');
        Posted_Content__c fresh = ContentTestDataFactory.createPost(account.Id, 'VID1', 2, 'Live');
        Posted_Content__c older = ContentTestDataFactory.createPost(account.Id, 'VID2', 60, 'Live');
        ContentTestDataFactory.createPost(account.Id, 'GONE1', 10, 'Live');
        Database.insert(
            new Content_Metric_Snapshot__c(
                Posted_Content__c = fresh.Id,
                Snapshot_Date__c = Date.today().addDays(-1),
                Unique_Key__c = SocialMetricsBatch.snapshotKey('VID1', Date.today().addDays(-1)),
                Views__c = 300,
                Likes__c = 30,
                Comments__c = 1
            ),
            AccessLevel.SYSTEM_MODE
        );
        Social_Sync_Run__c run = ContentTestDataFactory.createRun(account.Id, 'Scanning');
        Test.setMock(HttpCalloutMock.class, new ContentTestDataFactory.YouTubeMock());

        Test.startTest();
        Database.executeBatch(new SocialMetricsBatch(new List<Id>{ run.Id }), SocialMetricsBatch.SCOPE_SIZE);
        Test.stopTest();

        Posted_Content__c updated = [
            SELECT Views__c, Likes__c, Content_Type__c, Duration_Seconds__c, Tracking_Status__c, Views_24h__c, Last_Snapshot_Date__c
            FROM Posted_Content__c WHERE Id = :fresh.Id WITH SYSTEM_MODE
        ];
        System.assertEquals(500, updated.Views__c);
        System.assertEquals('Short', updated.Content_Type__c, 'Videos up to a minute long are Shorts');
        System.assertEquals(45, updated.Duration_Seconds__c);
        System.assertEquals('Daily', updated.Tracking_Status__c);
        System.assertEquals(500, updated.Views_24h__c, 'The first-day checkpoint is frozen');
        Content_Metric_Snapshot__c today = [
            SELECT Views_Delta__c FROM Content_Metric_Snapshot__c WHERE Posted_Content__c = :fresh.Id AND Snapshot_Date__c = TODAY WITH SYSTEM_MODE
        ];
        System.assertEquals(200, today.Views_Delta__c);

        Posted_Content__c weekly = [SELECT Tracking_Status__c FROM Posted_Content__c WHERE Id = :older.Id WITH SYSTEM_MODE];
        System.assertEquals('Weekly', weekly.Tracking_Status__c);
        System.assertEquals('Absent', [SELECT Availability__c FROM Posted_Content__c WHERE External_Post_Id__c = 'GONE1' WITH SYSTEM_MODE].Availability__c,
            'A video the API no longer returns is marked absent');

        Social_Sync_Run__c progressed = [SELECT Status__c, Snapshots_Written__c, Videos_Marked_Absent__c FROM Social_Sync_Run__c WHERE Id = :run.Id WITH SYSTEM_MODE];
        System.assertEquals('Metrics', progressed.Status__c);
        System.assertEquals(2, progressed.Snapshots_Written__c);
        System.assertEquals(1, progressed.Videos_Marked_Absent__c);
    }

    @isTest
    static void metricsBatchKeepsManuallySetTracking() {
        Social_Account__c account = ContentTestDataFactory.createAccount('API');
        Posted_Content__c fresh = ContentTestDataFactory.createPost(account.Id, 'VID1', 2, 'Live');
        Posted_Content__c older = ContentTestDataFactory.createPost(account.Id, 'VID2', 60, 'Live');
        Database.update(new List<Posted_Content__c>{
            new Posted_Content__c(Id = fresh.Id, Tracking_Status__c = 'Stopped', Tracking_Manual__c = true),
            new Posted_Content__c(Id = older.Id, Tracking_Status__c = 'Daily', Tracking_Manual__c = true)
        }, AccessLevel.SYSTEM_MODE);
        Social_Sync_Run__c run = ContentTestDataFactory.createRun(account.Id, 'Scanning');
        Test.setMock(HttpCalloutMock.class, new ContentTestDataFactory.YouTubeMock());

        Test.startTest();
        Database.executeBatch(new SocialMetricsBatch(new List<Id>{ run.Id }), SocialMetricsBatch.SCOPE_SIZE);
        Test.stopTest();

        System.assertEquals('Stopped', [SELECT Tracking_Status__c FROM Posted_Content__c WHERE Id = :fresh.Id WITH SYSTEM_MODE].Tracking_Status__c);
        System.assertEquals('Daily', [SELECT Tracking_Status__c FROM Posted_Content__c WHERE Id = :older.Id WITH SYSTEM_MODE].Tracking_Status__c);
    }

    @isTest
    static void commentsBatchSyncsTriagesAndCompletesTheRun() {
        Social_Account__c account = ContentTestDataFactory.createAccount('API');
        Posted_Content__c post = ContentTestDataFactory.createPost(account.Id, 'VID1', 5, 'Live');
        Social_Sync_Run__c run = ContentTestDataFactory.createRun(account.Id, 'Metrics');
        Test.setMock(HttpCalloutMock.class, new ContentTestDataFactory.YouTubeMock());

        Test.startTest();
        Database.executeBatch(new SocialCommentsBatch(new List<Id>{ run.Id }), SocialCommentsBatch.SCOPE_SIZE);
        Test.stopTest();

        Map<String, Content_Comment__c> comments = new Map<String, Content_Comment__c>();
        for (Content_Comment__c comment : [
            SELECT External_Comment_Id__c, Status__c, Needs_Reply__c, Is_Owner_Reply__c, Has_Owner_Reply__c, Category__c, Parent_Comment__c
            FROM Content_Comment__c WITH SYSTEM_MODE
        ]) {
            comments.put(comment.External_Comment_Id__c, comment);
        }
        System.assertEquals(3, comments.size());
        System.assertEquals(true, comments.get('C1.R1').Is_Owner_Reply__c);
        System.assertNotEquals(null, comments.get('C1.R1').Parent_Comment__c, 'Replies link to their parent');
        System.assertEquals('Replied', comments.get('C1').Status__c, 'An owner reply on the platform marks the comment replied');
        System.assertEquals(false, comments.get('C1').Needs_Reply__c);
        System.assertEquals(true, comments.get('C2').Needs_Reply__c);
        System.assertEquals('Idea', comments.get('C2').Category__c);

        Social_Sync_Run__c finished = [SELECT Status__c, Comments_Synced__c, New_Unread_Comments__c, Finished_At__c FROM Social_Sync_Run__c WHERE Id = :run.Id WITH SYSTEM_MODE];
        System.assertEquals('Completed', finished.Status__c);
        System.assertEquals(3, finished.Comments_Synced__c);
        System.assertEquals(2, finished.New_Unread_Comments__c);
        System.assertNotEquals(null, finished.Finished_At__c);
        System.assertEquals('Success', [SELECT Last_Sync_Status__c FROM Social_Account__c WHERE Id = :account.Id WITH SYSTEM_MODE].Last_Sync_Status__c);
        System.assertNotEquals(null, [SELECT Last_Comment_Sync__c FROM Posted_Content__c WHERE Id = :post.Id WITH SYSTEM_MODE].Last_Comment_Sync__c);

        To_Do__c replyTodo = [SELECT Name, Status__c, Is_Priority__c, Source__c FROM To_Do__c WHERE Content_Task_Key__c = :CommentTriageService.replyKey(account.Id) WITH SYSTEM_MODE];
        System.assert(replyTodo.Name.startsWith('Reply to 1 YouTube comment'), replyTodo.Name);
        System.assertEquals(true, replyTodo.Is_Priority__c);
        System.assertEquals(ToDoConstants.SOURCE_CONTENT_COMMENT, replyTodo.Source__c);
    }

    @isTest
    static void disabledCommentsAreSkipped() {
        Social_Account__c account = ContentTestDataFactory.createAccount('API');
        ContentTestDataFactory.createPost(account.Id, 'VID1', 5, 'Live');
        Social_Sync_Run__c run = ContentTestDataFactory.createRun(account.Id, 'Metrics');
        ContentTestDataFactory.YouTubeMock mock = new ContentTestDataFactory.YouTubeMock();
        mock.commentsDisabled = true;
        Test.setMock(HttpCalloutMock.class, mock);

        Test.startTest();
        Database.executeBatch(new SocialCommentsBatch(new List<Id>{ run.Id }), SocialCommentsBatch.SCOPE_SIZE);
        Test.stopTest();

        System.assertEquals(0, [SELECT COUNT() FROM Content_Comment__c WITH SYSTEM_MODE]);
        System.assertEquals('Completed', [SELECT Status__c FROM Social_Sync_Run__c WHERE Id = :run.Id WITH SYSTEM_MODE].Status__c);
    }

    @isTest
    static void youTubeHelpersParseValues() {
        System.assertEquals(3723, YouTubeClient.parseDuration('PT1H2M3S'));
        System.assertEquals(86400 + 7200, YouTubeClient.parseDuration('P1DT2H'));
        System.assertEquals(null, YouTubeClient.parseDuration('bad'));
        System.assertEquals(null, YouTubeClient.parseDuration(null));
        Datetime parsed = YouTubeClient.parseDatetime('2026-12-01T10:00:00Z');
        System.assertEquals(2026, parsed.yearGmt());
        System.assertEquals(null, YouTubeClient.parseDatetime('nope'));
        System.assertEquals('Daily', SocialMetricsBatch.trackingStatus(3, null));
        System.assertEquals('Weekly', SocialMetricsBatch.trackingStatus(45, null));
        System.assertEquals('Stopped', SocialMetricsBatch.trackingStatus(120, null));
        System.assertEquals(true, SocialMetricsBatch.snapshotDue('Weekly', Date.today().addDays(-8), Date.today()));
        System.assertEquals(false, SocialMetricsBatch.snapshotDue('Weekly', Date.today().addDays(-2), Date.today()));
        System.assertEquals(false, SocialMetricsBatch.snapshotDue('Stopped', null, Date.today()));
    }

    @isTest
    static void youTubeClientReportsMissingSetup() {
        YouTubeClient client = new YouTubeClient();
        SocialSyncModels.ClientContext context = new SocialSyncModels.ClientContext();
        context.namedCredential = 'YouTube_Data';
        Integer errors = 0;
        try {
            client.getAccountStats(context);
        } catch (SocialSyncModels.SyncException ex) {
            errors++;
        }
        try {
            client.getPostPage(context, null);
        } catch (SocialSyncModels.SyncException ex) {
            errors++;
        }
        System.assertEquals(2, errors);
        System.assertEquals(0, client.getPostStats(context, new List<String>()).size());
        System.assertEquals(0, client.getThreads(context, null).size());
    }
}