/**
 * Refreshes stats for every Live post on the synced accounts. Totals update on every run. Tracking_Status__c only
 * decides when a daily or weekly snapshot is written. A post the platform no longer returns is marked Absent.
 */
public without sharing class SocialMetricsBatch implements Database.Batchable<SObject>, Database.AllowsCallouts, Database.Stateful {
    public static final Integer SCOPE_SIZE = 50;

    private final List<Id> runIds;
    private Map<Id, Id> runByAccount = new Map<Id, Id>();

    public SocialMetricsBatch(List<Id> runIds) {
        this.runIds = runIds == null ? new List<Id>() : runIds;
    }

    public Database.QueryLocator start(Database.BatchableContext context) {
        List<Social_Sync_Run__c> runs = new List<Social_Sync_Run__c>();
        for (Social_Sync_Run__c run : SocialSyncRunService.load(runIds).values()) {
            if (run.Status__c == SocialSyncRunService.STATUS_FAILED) {
                continue;
            }
            runByAccount.put(run.Social_Account__c, run.Id);
            run.Status__c = SocialSyncRunService.STATUS_METRICS;
            run.Current_Step__c = 'Updating video stats';
            run.Batch_Job_Id__c = context == null ? null : context.getJobId();
            runs.add(run);
        }
        SocialSyncRunService.save(runs);
        Set<Id> accountIds = runByAccount.keySet();
        return Database.getQueryLocator([
            SELECT
                Id, Social_Account__c, External_Post_Id__c, Published_At__c, Tracking_Status__c, Tracking_Manual__c, Last_Snapshot_Date__c,
                Views__c, Likes__c, Comments__c, Views_24h__c, Views_7d__c, Views_30d__c, Title__c, Content_Type__c, Last_Synced__c,
                Social_Account__r.Platform_Config__c, Social_Account__r.External_Id__c, Social_Account__r.Uploads_Playlist_Id__c
            FROM Posted_Content__c
            WHERE Social_Account__c IN :accountIds AND Availability__c = 'Live' AND Is_Manual__c = FALSE
            WITH SYSTEM_MODE
            ORDER BY Social_Account__c, Published_At__c DESC
        ]);
    }

    public void execute(Database.BatchableContext context, List<Posted_Content__c> scope) {
        Map<Id, List<Posted_Content__c>> postsByAccount = new Map<Id, List<Posted_Content__c>>();
        for (Posted_Content__c post : scope) {
            if (!postsByAccount.containsKey(post.Social_Account__c)) {
                postsByAccount.put(post.Social_Account__c, new List<Posted_Content__c>());
            }
            postsByAccount.get(post.Social_Account__c).add(post);
        }

        Map<String, SocialSyncModels.PostStats> statsById = new Map<String, SocialSyncModels.PostStats>();
        Map<Id, String> errorsByAccount = new Map<Id, String>();
        Map<Id, Social_Platform__mdt> configByAccount = new Map<Id, Social_Platform__mdt>();
        for (Id accountId : postsByAccount.keySet()) {
            List<Posted_Content__c> posts = postsByAccount.get(accountId);
            Social_Platform__mdt config = SocialPlatformConfig.get(posts[0].Social_Account__r.Platform_Config__c);
            configByAccount.put(accountId, config);
            try {
                SocialPlatformClient client = SocialPlatformConfig.clientFor(config);
                List<String> ids = new List<String>();
                SocialSyncModels.ClientContext clientContext = SocialPlatformConfig.contextFor(posts[0].Social_Account__r, config);
                for (Posted_Content__c post : posts) {
                    ids.add(post.External_Post_Id__c);
                    if (post.Last_Synced__c != null && String.isNotBlank(post.Content_Type__c)) {
                        clientContext.classifiedPostIds.add(post.External_Post_Id__c);
                    }
                }
                for (SocialSyncModels.PostStats stats : client.getPostStats(clientContext, ids)) {
                    statsById.put(stats.externalId, stats);
                }
            } catch (Exception ex) {
                errorsByAccount.put(accountId, 'Stats failed: ' + ex.getMessage());
            }
        }

        Map<Id, Content_Metric_Snapshot__c> previousByPost = previousSnapshots(scope);
        Date today = Date.today();
        List<Posted_Content__c> updates = new List<Posted_Content__c>();
        List<Content_Metric_Snapshot__c> snapshots = new List<Content_Metric_Snapshot__c>();
        Map<Id, Integer> absentByAccount = new Map<Id, Integer>();
        Set<Id> absentIds = new Set<Id>();
        Map<Id, Integer> snapshotsByAccount = new Map<Id, Integer>();
        for (Posted_Content__c post : scope) {
            if (errorsByAccount.containsKey(post.Social_Account__c)) {
                continue;
            }
            SocialSyncModels.PostStats stats = statsById.get(post.External_Post_Id__c);
            if (stats == null) {
                updates.add(new Posted_Content__c(Id = post.Id, Availability__c = 'Absent', Absent_Since__c = today));
                absentIds.add(post.Id);
                increment(absentByAccount, post.Social_Account__c);
                continue;
            }
            Social_Platform__mdt config = configByAccount.get(post.Social_Account__c);
            Integer days = post.Published_At__c == null ? 0 : post.Published_At__c.date().daysBetween(today);
            String tracking = post.Tracking_Manual__c == true && String.isNotBlank(post.Tracking_Status__c)
                ? post.Tracking_Status__c
                : trackingStatus(days, config);
            Posted_Content__c row = new Posted_Content__c(
                Id = post.Id,
                Views__c = stats.views,
                Likes__c = stats.likes,
                Comments__c = stats.comments,
                Duration_Seconds__c = stats.durationSeconds,
                Tracking_Status__c = tracking,
                Last_Synced__c = System.now()
            );
            if (String.isNotBlank(stats.contentType)) {
                row.Content_Type__c = stats.contentType;
            }
            if (String.isNotBlank(stats.title) && stats.title != post.Title__c) {
                row.Title__c = stats.title.left(255);
                row.Name = stats.title.left(80);
            }
            freezeCheckpoints(post, row, days, stats.views);
            if (snapshotDue(tracking, post.Last_Snapshot_Date__c, today)) {
                Content_Metric_Snapshot__c previous = previousByPost.get(post.Id);
                snapshots.add(new Content_Metric_Snapshot__c(
                    Posted_Content__c = post.Id,
                    Snapshot_Date__c = today,
                    Unique_Key__c = snapshotKey(post.External_Post_Id__c, today),
                    Days_Since_Post__c = days,
                    Views__c = stats.views,
                    Likes__c = stats.likes,
                    Comments__c = stats.comments,
                    Views_Delta__c = delta(stats.views, previous == null ? null : previous.Views__c),
                    Likes_Delta__c = delta(stats.likes, previous == null ? null : previous.Likes__c),
                    Comments_Delta__c = delta(stats.comments, previous == null ? null : previous.Comments__c)
                ));
                row.Last_Snapshot_Date__c = today;
                increment(snapshotsByAccount, post.Social_Account__c);
            }
            updates.add(row);
        }
        if (!snapshots.isEmpty()) {
            Database.upsert(snapshots, Content_Metric_Snapshot__c.Unique_Key__c, true, AccessLevel.SYSTEM_MODE);
        }
        if (!updates.isEmpty()) {
            Database.update(updates, AccessLevel.SYSTEM_MODE);
        }
        CommentTriageService.triage(absentIds);
        updateRuns(postsByAccount.keySet(), absentByAccount, snapshotsByAccount, errorsByAccount);
    }

    public void finish(Database.BatchableContext context) {
        String errors = SocialSyncRunService.jobErrors(context?.getJobId());
        if (errors != null) {
            SocialSyncRunService.warnAll(runIds, 'Some video stats did not update. ' + errors);
        }
        SocialSyncChain.startBatch(new SocialCommentsBatch(runIds), SocialCommentsBatch.SCOPE_SIZE);
    }

    /**
     * @param days Days since the post was published.
     * @param config Platform row with the tracking windows.
     * @return Daily, Weekly, or Stopped.
     */
    public static String trackingStatus(Integer days, Social_Platform__mdt config) {
        if (days < SocialPlatformConfig.dailyDays(config)) {
            return 'Daily';
        }
        if (days < SocialPlatformConfig.weeklyDays(config)) {
            return 'Weekly';
        }
        return 'Stopped';
    }

    public static Boolean snapshotDue(String tracking, Date lastSnapshot, Date today) {
        if (tracking == 'Daily') {
            return true;
        }
        if (tracking == 'Weekly') {
            return lastSnapshot == null || lastSnapshot.daysBetween(today) >= 7;
        }
        return false;
    }

    public static String snapshotKey(String externalPostId, Date snapshotDate) {
        return externalPostId + '-' + String.valueOf(snapshotDate);
    }

    /**
     * Records views at the first nightly run after a post has been live for 24 hours, 7 days, and 30 days. Each
     * window allows two missed runs before the checkpoint is skipped.
     */
    private static void freezeCheckpoints(Posted_Content__c post, Posted_Content__c row, Integer days, Decimal views) {
        if (views == null || post.Published_At__c == null) {
            return;
        }
        Long hours = (System.now().getTime() - post.Published_At__c.getTime()) / 3600000L;
        if (post.Views_24h__c == null && hours >= 24 && hours < 72) {
            row.Views_24h__c = views;
        }
        if (post.Views_7d__c == null && hours >= 168 && hours < 216) {
            row.Views_7d__c = views;
        }
        if (post.Views_30d__c == null && hours >= 720 && hours < 768) {
            row.Views_30d__c = views;
        }
    }

    private static Map<Id, Content_Metric_Snapshot__c> previousSnapshots(List<Posted_Content__c> scope) {
        Map<Id, Content_Metric_Snapshot__c> previous = new Map<Id, Content_Metric_Snapshot__c>();
        Set<Id> postIds = new Map<Id, Posted_Content__c>(scope).keySet();
        Date today = Date.today();
        for (Content_Metric_Snapshot__c snapshot : [
            SELECT Posted_Content__c, Views__c, Likes__c, Comments__c, Snapshot_Date__c
            FROM Content_Metric_Snapshot__c
            WHERE Posted_Content__c IN :postIds AND Snapshot_Date__c < :today
            WITH SYSTEM_MODE
            ORDER BY Snapshot_Date__c DESC
            LIMIT 10000
        ]) {
            if (!previous.containsKey(snapshot.Posted_Content__c)) {
                previous.put(snapshot.Posted_Content__c, snapshot);
            }
        }
        return previous;
    }

    private void updateRuns(Set<Id> accountIds, Map<Id, Integer> absent, Map<Id, Integer> written, Map<Id, String> errors) {
        Set<Id> ids = new Set<Id>();
        for (Id accountId : accountIds) {
            if (runByAccount.containsKey(accountId)) {
                ids.add(runByAccount.get(accountId));
            }
        }
        if (ids.isEmpty()) {
            return;
        }
        List<Social_Sync_Run__c> runs = SocialSyncRunService.load(ids).values();
        for (Social_Sync_Run__c run : runs) {
            Id accountId = run.Social_Account__c;
            SocialSyncRunService.add(run, 'Videos_Marked_Absent__c', absent.get(accountId));
            SocialSyncRunService.add(run, 'Snapshots_Written__c', written.get(accountId));
            if (errors.containsKey(accountId)) {
                SocialSyncRunService.warn(run, errors.get(accountId));
            }
            run.Current_Step__c = 'Updating video stats: ' + run.Snapshots_Written__c + ' snapshots written';
        }
        SocialSyncRunService.save(runs);
    }

    private static Decimal delta(Decimal current, Decimal previous) {
        return current == null || previous == null ? null : current - previous;
    }

    private static void increment(Map<Id, Integer> counts, Id key) {
        counts.put(key, (counts.containsKey(key) ? counts.get(key) : 0) + 1);
    }
}