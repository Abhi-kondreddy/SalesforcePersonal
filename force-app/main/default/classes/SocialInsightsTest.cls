/**
 * Covers post metrics, idea linking, manual logging, account snapshots, milestones, and the dashboard.
 */
@isTest
private class SocialInsightsTest {
    @TestSetup
    static void setupAccess() {
        ContentTestDataFactory.grantAccess();
    }

    @isTest
    static void metricsCompareCheckpointsWithTheChannel() {
        Social_Account__c account = ContentTestDataFactory.createAccount('API');
        Posted_Content__c post = ContentTestDataFactory.createPost(account.Id, 'VID1', 10, 'Live');
        post.Views__c = 1000;
        post.Views_24h__c = 300;
        post.Views_7d__c = 800;
        Database.update(post, AccessLevel.SYSTEM_MODE);
        Posted_Content__c other = ContentTestDataFactory.createPost(account.Id, 'VID2', 40, 'Live');
        other.Views__c = 500;
        other.Views_24h__c = 100;
        Database.update(other, AccessLevel.SYSTEM_MODE);
        Database.insert(
            new List<Content_Metric_Snapshot__c>{
                snapshot(post.Id, 'VID1', -2, 900),
                snapshot(post.Id, 'VID1', -1, 1000)
            },
            AccessLevel.SYSTEM_MODE
        );
        ContentTestDataFactory.createComment(post.Id, 'C1', 'Where is this?', false);
        CommentTriageService.triage(new Set<Id>{ post.Id });

        Test.startTest();
        PostedContentController.MetricsView view = PostedContentController.getMetrics(post.Id);
        Test.stopTest();

        System.assertEquals(1000, view.post.views);
        System.assertEquals(2, view.snapshots.size());
        System.assert(view.snapshots[0].snapshotDate < view.snapshots[1].snapshotDate, 'Snapshots are oldest first for the chart');
        System.assertEquals(4, view.checkpoints.size());
        System.assertEquals(true, view.checkpoints[0].isAbove, '300 first-day views beat the 100 average');
        System.assertEquals(200, view.checkpoints[0].deltaPercent);
        System.assertEquals(1, view.unrepliedComments);
    }

    @isTest
    static void postsLinkToIdeasAndRollUp() {
        Social_Account__c account = ContentTestDataFactory.createAccount('API');
        Posted_Content__c post = ContentTestDataFactory.createPost(account.Id, 'VID1', 2, 'Live');
        Content_Idea__c idea = ContentTestDataFactory.createIdea('Bali vlog', 'Long Video');

        Test.startTest();
        System.assertEquals(1, PostedContentController.getUnlinkedPosts().size());
        System.assertEquals(1, PostedContentController.getLinkableIdeas().size());
        PostedContentController.linkPost(post.Id, idea.Id);
        Test.stopTest();

        System.assertEquals(0, PostedContentController.getUnlinkedPosts().size());
        System.assertEquals(1, [SELECT Posted_Count__c FROM Content_Idea__c WHERE Id = :idea.Id WITH SYSTEM_MODE].Posted_Count__c);
        String message;
        try {
            PostedContentController.linkPost(post.Id, account.Id);
        } catch (AuraHandledException ex) {
            message = ex.getMessage();
        }
        System.assertNotEquals(null, message);
    }

    @isTest
    static void manualLoggingCreatesSnapshotsAndUpdatesPosts() {
        Social_Account__c account = ContentTestDataFactory.createAccount('Manual');
        account.Platform__c = 'Instagram';
        Database.update(account, AccessLevel.SYSTEM_MODE);
        Content_Idea__c idea = ContentTestDataFactory.createIdea('Reel idea', 'Reel');

        Test.startTest();
        System.assertEquals(1, SocialLoggerController.getAccounts().size());
        SocialLoggerController.AccountSnapshotInput followers = new SocialLoggerController.AccountSnapshotInput();
        followers.accountId = account.Id;
        followers.followers = 850;
        followers.reach = 4000;
        Id snapshotId = SocialLoggerController.logAccountSnapshot(followers);
        followers.followers = 860;
        System.assertEquals(snapshotId, SocialLoggerController.logAccountSnapshot(followers), 'Logging the same day overwrites the snapshot');

        SocialLoggerController.ManualPostInput input = new SocialLoggerController.ManualPostInput();
        input.accountId = account.Id;
        input.title = 'Sunset reel';
        input.url = 'https://instagram.com/p/abc';
        input.contentType = 'Reel';
        input.publishedDate = Date.today().addDays(-1);
        input.views = 2000;
        input.likes = 150;
        input.ideaId = idea.Id;
        Id postId = SocialLoggerController.logManualPost(input);

        SocialLoggerController.ManualPostInput refresh = new SocialLoggerController.ManualPostInput();
        refresh.accountId = account.Id;
        refresh.postId = postId;
        refresh.views = 2600;
        SocialLoggerController.logManualPost(refresh);
        Test.stopTest();

        System.assertEquals(860, [SELECT Current_Followers__c FROM Social_Account__c WHERE Id = :account.Id WITH SYSTEM_MODE].Current_Followers__c);
        Posted_Content__c post = [SELECT Views__c, Likes__c, Is_Manual__c, External_Post_Id__c, Tracking_Status__c FROM Posted_Content__c WHERE Id = :postId WITH SYSTEM_MODE];
        System.assertEquals(2600, post.Views__c);
        System.assertEquals(150, post.Likes__c, 'Metrics left blank on an update are kept');
        System.assertEquals(true, post.Is_Manual__c);
        System.assert(post.External_Post_Id__c.startsWith('MANUAL-'));
        System.assertEquals(1, [SELECT COUNT() FROM Content_Metric_Snapshot__c WHERE Posted_Content__c = :postId WITH SYSTEM_MODE]);
        System.assertEquals(1, SocialLoggerController.getManualPosts(account.Id).size());
        System.assertEquals(1, [SELECT Posted_Count__c FROM Content_Idea__c WHERE Id = :idea.Id WITH SYSTEM_MODE].Posted_Count__c);
    }

    @isTest
    static void manualLoggingRejectsBadInput() {
        Social_Account__c account = ContentTestDataFactory.createAccount('API');
        Posted_Content__c synced = ContentTestDataFactory.createPost(account.Id, 'VID1', 2, 'Live');
        Integer errors = 0;
        SocialLoggerController.AccountSnapshotInput empty = new SocialLoggerController.AccountSnapshotInput();
        empty.accountId = account.Id;
        try {
            SocialLoggerController.logAccountSnapshot(empty);
        } catch (AuraHandledException ex) {
            errors++;
        }
        empty.followers = 10;
        empty.snapshotDate = Date.today().addDays(2);
        try {
            SocialLoggerController.logAccountSnapshot(empty);
        } catch (AuraHandledException ex) {
            errors++;
        }
        SocialLoggerController.ManualPostInput input = new SocialLoggerController.ManualPostInput();
        input.accountId = account.Id;
        try {
            SocialLoggerController.logManualPost(input);
        } catch (AuraHandledException ex) {
            errors++;
        }
        input.postId = synced.Id;
        try {
            SocialLoggerController.logManualPost(input);
        } catch (AuraHandledException ex) {
            errors++;
        }
        System.assertEquals(4, errors);
    }

    @isTest
    static void snapshotsFillDeltasAndReachMilestones() {
        Social_Account__c account = ContentTestDataFactory.createAccount('API');
        Database.insert(new Social_Milestone__c(Name = '1K subscribers', Social_Account__c = account.Id, Metric__c = 'Followers', Target_Value__c = 1000), AccessLevel.SYSTEM_MODE);
        Database.insert(new Social_Milestone__c(Name = '100K views', Social_Account__c = account.Id, Metric__c = 'Total Views', Target_Value__c = 100000), AccessLevel.SYSTEM_MODE);

        Test.startTest();
        Database.insert(new Account_Snapshot__c(Social_Account__c = account.Id, Snapshot_Date__c = Date.today().addDays(-1), Followers__c = 950, Total_Views__c = 40000), AccessLevel.SYSTEM_MODE);
        Database.insert(new Account_Snapshot__c(Social_Account__c = account.Id, Snapshot_Date__c = Date.today(), Followers__c = 1010, Total_Views__c = 42000), AccessLevel.SYSTEM_MODE);
        Database.insert(new Account_Snapshot__c(Social_Account__c = account.Id, Snapshot_Date__c = Date.today().addDays(-5), Followers__c = 900), AccessLevel.SYSTEM_MODE);
        Test.stopTest();

        Account_Snapshot__c today = [SELECT Followers_Delta__c, Views_Delta__c, Unique_Key__c FROM Account_Snapshot__c WHERE Snapshot_Date__c = TODAY WITH SYSTEM_MODE];
        System.assertEquals(60, today.Followers_Delta__c);
        System.assertEquals(2000, today.Views_Delta__c);
        System.assertEquals(AccountSnapshotTriggerHandler.snapshotKey(account.Id, Date.today()), today.Unique_Key__c);
        System.assertEquals(1010, [SELECT Current_Followers__c FROM Social_Account__c WHERE Id = :account.Id WITH SYSTEM_MODE].Current_Followers__c,
            'An older snapshot does not overwrite the current value');
        Social_Milestone__c reached = [SELECT Is_Achieved__c, Achieved_Date__c FROM Social_Milestone__c WHERE Metric__c = 'Followers' WITH SYSTEM_MODE];
        System.assertEquals(true, reached.Is_Achieved__c);
        System.assertEquals(Date.today(), reached.Achieved_Date__c);
        System.assertEquals(false, [SELECT Is_Achieved__c FROM Social_Milestone__c WHERE Metric__c = 'Total Views' WITH SYSTEM_MODE].Is_Achieved__c);
    }

    @isTest
    static void dashboardSummarizesEverything() {
        Social_Account__c account = ContentTestDataFactory.createAccount('API');
        Database.insert(new Account_Snapshot__c(Social_Account__c = account.Id, Snapshot_Date__c = Date.today().addDays(-10), Followers__c = 400), AccessLevel.SYSTEM_MODE);
        Database.insert(new Account_Snapshot__c(Social_Account__c = account.Id, Snapshot_Date__c = Date.today(), Followers__c = 500), AccessLevel.SYSTEM_MODE);
        Database.insert(new Social_Milestone__c(Name = '1K subscribers', Social_Account__c = account.Id, Metric__c = 'Followers', Target_Value__c = 1000), AccessLevel.SYSTEM_MODE);
        Posted_Content__c post = ContentTestDataFactory.createPost(account.Id, 'VID1', 0, 'Live');
        Posted_Content__c older = ContentTestDataFactory.createPost(account.Id, 'VID2', 10, 'Live');
        older.Views__c = 300;
        older.Duration_Seconds__c = 600;
        older.Views_7d__c = 250;
        Database.update(older, AccessLevel.SYSTEM_MODE);
        ContentTestDataFactory.createPost(account.Id, 'OLD1', 50, 'Absent');
        ContentTestDataFactory.createComment(post.Id, 'C1', 'Which lens?', false);
        CommentTriageService.triage(new Set<Id>{ post.Id });

        Test.startTest();
        SocialDashboardController.Dashboard dashboard = SocialDashboardController.getDashboard();
        Test.stopTest();

        System.assertEquals(1, dashboard.channels.size());
        SocialDashboardController.Channel channel = dashboard.channels[0];
        System.assertEquals(500, channel.followers);
        System.assertEquals(100, channel.followersDelta7);
        System.assertEquals(100, channel.followersDelta30, 'Shorter history compares against the first snapshot');
        System.assertEquals(Date.today().addDays(-10), channel.historyStart);
        System.assertEquals(10, channel.historyDays);
        System.assertEquals(2, channel.trend.size());

        System.assertEquals(2, channel.livePosts);
        System.assertEquals(1, channel.absentPosts);
        System.assertEquals(2, channel.postsLast30);
        System.assertEquals(0, channel.daysSinceLastPost);
        System.assertEquals(10.0, channel.avgDaysBetweenPosts);
        System.assertEquals(200, channel.avgViewsPerPost);
        System.assertEquals(600, channel.avgDurationSec);
        System.assertEquals(6.00, channel.engagementRate);
        System.assertEquals(older.Id, channel.bestPost.recordId);
        System.assertEquals(post.Id, channel.mostEngagingPost.recordId);
        System.assertEquals(post.Id, channel.recentPosts[0].recordId, 'Newest post first');
        System.assertEquals(1, channel.byType.size());
        System.assertEquals(1, channel.checkpoints.size());
        System.assertEquals(250, channel.checkpoints[0].avgViews);

        Map<String, Decimal> metrics = new Map<String, Decimal>();
        for (SocialDashboardController.Metric metric : channel.metrics) {
            metrics.put(metric.key, metric.value);
        }
        System.assertEquals(200, metrics.get('avgViews'));
        System.assertEquals(5.00, metrics.get('likeRate'));
        System.assertEquals(1.00, metrics.get('commentRate'));
        System.assertEquals(600, metrics.get('avgLength'));
        System.assert(!metrics.containsKey('watchTime'), 'Metrics without data are left out');

        System.assertEquals(50, channel.goalPercent);
        System.assertEquals(50, channel.nextMilestone.percent);
        System.assertEquals(1, channel.waitingComments);
        System.assertEquals(500, dashboard.followers);
        System.assertEquals(2, dashboard.livePosts);
        System.assertEquals(1, dashboard.waitingComments);
        System.assertEquals(6.00, dashboard.engagementRate);
    }

    @isTest
    static void instagramChannelShowsReachSavesAndAccountMetrics() {
        SocialDashboardController.Channel channel = new SocialDashboardController.Channel();
        channel.platform = 'Instagram';
        channel.livePosts = 2;
        channel.postViews = 1000;
        channel.avgViewsPerPost = 500;
        channel.postReach = 800;
        channel.saves = 30;
        channel.profileViews30 = 45;
        channel.followers = 200;
        channel.totalViews = 10000;

        Map<String, Decimal> metrics = new Map<String, Decimal>();
        for (SocialDashboardController.Metric metric : SocialDashboardController.platformMetrics(channel)) {
            metrics.put(metric.key, metric.value);
        }
        System.assertEquals(500, metrics.get('avgViews'));
        System.assertEquals(400, metrics.get('avgReach'));
        System.assertEquals(30, metrics.get('saves'));
        System.assertEquals(45, metrics.get('profileViews30'));
        System.assertEquals(20.0, metrics.get('followRate'));
        System.assert(!metrics.containsKey('shares'));
        System.assert(!metrics.containsKey('likeRate'), 'YouTube-only metrics stay off Instagram');
    }

    @isTest
    static void dashboardIsEmptyWithoutActiveChannels() {
        SocialDashboardController.Dashboard dashboard = SocialDashboardController.getDashboard();
        System.assert(dashboard.channels.isEmpty());
        System.assertEquals(0, dashboard.livePosts);
    }

    private static Content_Metric_Snapshot__c snapshot(Id postId, String externalId, Integer dayOffset, Decimal views) {
        Date snapshotDate = Date.today().addDays(dayOffset);
        return new Content_Metric_Snapshot__c(
            Posted_Content__c = postId,
            Snapshot_Date__c = snapshotDate,
            Unique_Key__c = SocialMetricsBatch.snapshotKey(externalId, snapshotDate),
            Views__c = views
        );
    }
}