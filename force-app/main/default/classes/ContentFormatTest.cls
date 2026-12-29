@isTest
private class ContentFormatTest {
    @TestSetup
    static void setupAccess() {
        ContentTestDataFactory.grantAccess();
    }

    @isTest
    static void clientTellsVideosShortsAndLiveApart() {
        ContentTestDataFactory.YouTubeMock mock = new ContentTestDataFactory.YouTubeMock();
        mock.statsIds = new List<String>{ 'SHORT1', 'LONGSHORT', 'CLIP', 'LIVE1', 'LONG1', 'KNOWN1', 'OLD1', 'OLD2' };
        mock.durations = new Map<String, String>{ 'LONGSHORT' => 'PT2M30S', 'CLIP' => 'PT1M40S', 'LIVE1' => 'PT1H', 'LONG1' => 'PT12M', 'OLD2' => 'PT2M' };
        mock.liveIds = new Set<String>{ 'LIVE1' };
        mock.shortsStatus = new Map<String, Integer>{ 'SHORT1' => 200, 'LONGSHORT' => 200, 'CLIP' => 303 };
        Test.setMock(HttpCalloutMock.class, mock);
        SocialSyncModels.ClientContext context = new SocialSyncModels.ClientContext();
        context.namedCredential = 'YouTube_Data';
        context.classifiedPostIds.add('KNOWN1');

        Test.startTest();
        List<SocialSyncModels.PostStats> stats = new YouTubeClient().getPostStats(context, mock.statsIds);
        Test.stopTest();

        Map<String, String> typeById = new Map<String, String>();
        for (SocialSyncModels.PostStats row : stats) {
            typeById.put(row.externalId, row.contentType);
        }
        System.assertEquals('Short', typeById.get('SHORT1'));
        System.assertEquals('Short', typeById.get('LONGSHORT'), 'Shorts can run up to three minutes');
        System.assertEquals('Video', typeById.get('CLIP'), 'A redirect away from the Shorts page means a regular video');
        System.assertEquals('Live', typeById.get('LIVE1'));
        System.assertEquals('Video', typeById.get('LONG1'));
        System.assertEquals(null, typeById.get('KNOWN1'), 'Already classified posts keep their stored type');
        System.assertEquals('Short', typeById.get('OLD1'), 'Without an answer from YouTube, a minute or less counts as a Short');
        System.assertEquals('Video', typeById.get('OLD2'));
        System.assertEquals(5, mock.shortsCalls, 'Long, live, and known posts skip the Shorts page');
    }

    @isTest
    static void metricsBatchClassifiesNewPostsOnly() {
        Social_Account__c account = ContentTestDataFactory.createAccount('API');
        Posted_Content__c fresh = ContentTestDataFactory.createPost(account.Id, 'VID1', 2, 'Live');
        Posted_Content__c known = ContentTestDataFactory.createPost(account.Id, 'VID2', 2, 'Live');
        known.Content_Type__c = 'Short';
        known.Last_Synced__c = System.now().addDays(-1);
        Database.update(known, AccessLevel.SYSTEM_MODE);
        Social_Sync_Run__c run = ContentTestDataFactory.createRun(account.Id, 'Scanning');
        ContentTestDataFactory.YouTubeMock mock = new ContentTestDataFactory.YouTubeMock();
        mock.durations = new Map<String, String>{ 'VID1' => 'PT2M' };
        mock.shortsStatus = new Map<String, Integer>{ 'VID1' => 200, 'VID2' => 303 };
        Test.setMock(HttpCalloutMock.class, mock);

        Test.startTest();
        Database.executeBatch(new SocialMetricsBatch(new List<Id>{ run.Id }), SocialMetricsBatch.SCOPE_SIZE);
        Test.stopTest();

        System.assertEquals('Short', [SELECT Content_Type__c FROM Posted_Content__c WHERE Id = :fresh.Id WITH SYSTEM_MODE].Content_Type__c);
        System.assertEquals('Short', [SELECT Content_Type__c FROM Posted_Content__c WHERE Id = :known.Id WITH SYSTEM_MODE].Content_Type__c);
    }

    @isTest
    static void accountPostsAreFilteredByType() {
        Social_Account__c account = ContentTestDataFactory.createAccount('Manual');
        List<Posted_Content__c> posts = new List<Posted_Content__c>{
            ContentTestDataFactory.createPost(account.Id, 'V1', 3, 'Live'),
            ContentTestDataFactory.createPost(account.Id, 'S1', 2, 'Live'),
            ContentTestDataFactory.createPost(account.Id, 'L1', 1, 'Absent')
        };
        posts[0].Content_Type__c = 'Video';
        posts[1].Content_Type__c = 'Short';
        posts[2].Content_Type__c = 'Live';
        Database.update(posts, AccessLevel.SYSTEM_MODE);

        Test.startTest();
        List<PostedContentController.PostRow> videos = PostedContentController.getAccountPosts(account.Id, new List<String>{ 'Video' });
        List<PostedContentController.PostRow> shortsAndLive = PostedContentController.getAccountPosts(account.Id, new List<String>{ 'Short', 'Live' });
        Boolean rejected = false;
        try {
            PostedContentController.getAccountPosts(account.Id, new List<String>());
        } catch (AuraHandledException ex) {
            rejected = true;
        }
        Test.stopTest();

        System.assertEquals(1, videos.size());
        System.assertEquals(posts[0].Id, videos[0].recordId);
        System.assertEquals(10, videos[0].likes);
        System.assertEquals(2, shortsAndLive.size());
        System.assertEquals(posts[2].Id, shortsAndLive[0].recordId, 'Newest first, Absent posts included');
        System.assert(rejected, 'An empty type list is rejected');
    }
}