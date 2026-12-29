/**
 * Scans every upload on each account's channel, one account at a time.
 * A post seen for the first time is created, a known post is updated, and after a complete scan every Live post
 * that was not seen is marked Absent. A failed scan marks nothing Absent.
 * Each job fetches up to Max_Pages_Per_Run__c pages and chains itself with the next page token.
 */
public without sharing class SocialChannelScanQueueable implements Queueable, Database.AllowsCallouts {
    private final List<Id> runIds;
    private final Integer index;
    private final String pageToken;
    private final Datetime runStamp;

    public SocialChannelScanQueueable(List<Id> runIds) {
        this(runIds, 0, null, System.now());
    }

    public SocialChannelScanQueueable(List<Id> runIds, Integer index, String pageToken, Datetime runStamp) {
        this.runIds = runIds == null ? new List<Id>() : runIds;
        this.index = index == null ? 0 : index;
        this.pageToken = pageToken;
        this.runStamp = runStamp == null ? System.now() : runStamp;
    }

    public void execute(QueueableContext context) {
        if (index < runIds.size() && !Test.isRunningTest()) {
            System.attachFinalizer(new ScanFinalizer(runIds, index, runStamp));
        }
        if (index >= runIds.size()) {
            SocialSyncChain.startBatch(new SocialMetricsBatch(runIds), SocialMetricsBatch.SCOPE_SIZE);
            return;
        }
        Social_Sync_Run__c run = SocialSyncRunService.load(new List<Id>{ runIds[index] }).get(runIds[index]);
        if (run == null || run.Status__c == SocialSyncRunService.STATUS_FAILED) {
            SocialSyncChain.enqueue(new SocialChannelScanQueueable(runIds, index + 1, null, runStamp));
            return;
        }
        Social_Account__c account = new Social_Account__c(
            Id = run.Social_Account__c,
            External_Id__c = run.Social_Account__r.External_Id__c,
            Uploads_Playlist_Id__c = run.Social_Account__r.Uploads_Playlist_Id__c
        );
        String nextToken;
        try {
            Social_Platform__mdt config = SocialPlatformConfig.get(run.Social_Account__r.Platform_Config__c);
            SocialPlatformClient client = SocialPlatformConfig.clientFor(config);
            SocialSyncModels.ClientContext clientContext = SocialPlatformConfig.contextFor(account, config);

            SocialSyncModels.AccountStats stats;
            if (pageToken == null) {
                stats = client.getAccountStats(clientContext);
                clientContext.uploadsPlaylistId = stats.uploadsPlaylistId;
            }
            List<SocialSyncModels.PostSummary> found = new List<SocialSyncModels.PostSummary>();
            String token = pageToken;
            Integer pages = 0;
            Integer maxPages = SocialPlatformConfig.maxPages(config);
            do {
                SocialSyncModels.PostPage page = client.getPostPage(clientContext, token);
                found.addAll(page.posts);
                token = page.nextPageToken;
                pages++;
            } while (String.isNotBlank(token) && pages < maxPages);
            nextToken = String.isBlank(token) ? null : token;

            if (stats != null) {
                saveAccountStats(run, stats);
            }
            savePosts(run, found);
            SocialSyncRunService.add(run, 'Pages_Scanned__c', pages);
            run.Status__c = SocialSyncRunService.STATUS_SCANNING;
            if (nextToken != null) {
                run.Current_Step__c = 'Scanned ' + run.Pages_Scanned__c + ' pages, ' + run.Videos_Found__c + ' videos so far';
            } else {
                markAbsent(run);
                run.Current_Step__c = 'Scan complete: ' + run.Videos_Found__c + ' videos';
                Database.update(new Social_Account__c(Id = run.Social_Account__c, Last_Full_Scan__c = System.now()), AccessLevel.SYSTEM_MODE);
            }
        } catch (Exception ex) {
            nextToken = null;
            SocialSyncRunService.fail(run, 'Scan failed: ' + ex.getMessage());
            SocialSyncRunService.failAccounts(new List<Social_Sync_Run__c>{ run });
        }
        SocialSyncRunService.save(new List<Social_Sync_Run__c>{ run });
        if (nextToken != null) {
            SocialSyncChain.enqueue(new SocialChannelScanQueueable(runIds, index, nextToken, runStamp));
        } else {
            SocialSyncChain.enqueue(new SocialChannelScanQueueable(runIds, index + 1, null, runStamp));
        }
    }

    private void saveAccountStats(Social_Sync_Run__c run, SocialSyncModels.AccountStats stats) {
        Social_Account__c accountUpdate = new Social_Account__c(
            Id = run.Social_Account__c,
            Uploads_Playlist_Id__c = stats.uploadsPlaylistId,
            Current_Followers__c = stats.followers,
            Current_Total_Views__c = stats.totalViews
        );
        if (String.isBlank(run.Social_Account__r.Handle__c) && String.isNotBlank(stats.handle)) {
            accountUpdate.Handle__c = stats.handle.left(80);
        }
        if (String.isBlank(run.Social_Account__r.Profile_Url__c) && String.isNotBlank(stats.profileUrl)) {
            accountUpdate.Profile_Url__c = stats.profileUrl;
        }
        Database.update(accountUpdate, AccessLevel.SYSTEM_MODE);
        Account_Snapshot__c snapshot = new Account_Snapshot__c(
            Social_Account__c = run.Social_Account__c,
            Snapshot_Date__c = Date.today(),
            Unique_Key__c = AccountSnapshotTriggerHandler.snapshotKey(run.Social_Account__c, Date.today()),
            Followers__c = stats.followers,
            Total_Views__c = stats.totalViews,
            Total_Posts__c = stats.totalPosts,
            Source__c = 'API'
        );
        Database.upsert(snapshot, Account_Snapshot__c.Unique_Key__c, true, AccessLevel.SYSTEM_MODE);
    }

    private void savePosts(Social_Sync_Run__c run, List<SocialSyncModels.PostSummary> found) {
        if (found.isEmpty()) {
            return;
        }
        Map<String, SocialSyncModels.PostSummary> byId = new Map<String, SocialSyncModels.PostSummary>();
        for (SocialSyncModels.PostSummary post : found) {
            byId.put(post.externalId, post);
        }
        Map<String, Posted_Content__c> existing = new Map<String, Posted_Content__c>();
        for (Posted_Content__c post : [
            SELECT Id, External_Post_Id__c, Availability__c
            FROM Posted_Content__c
            WHERE External_Post_Id__c IN :byId.keySet()
            WITH SYSTEM_MODE
        ]) {
            existing.put(post.External_Post_Id__c, post);
        }
        List<Posted_Content__c> inserts = new List<Posted_Content__c>();
        List<Posted_Content__c> updates = new List<Posted_Content__c>();
        Set<Id> restored = new Set<Id>();
        for (SocialSyncModels.PostSummary post : byId.values()) {
            Posted_Content__c row = new Posted_Content__c(
                Name = String.isBlank(post.title) ? post.externalId : post.title.left(80),
                Title__c = post.title == null ? null : post.title.left(255),
                Post_Url__c = post.url,
                Thumbnail_Url__c = post.thumbnailUrl,
                Published_At__c = post.publishedAt,
                Availability__c = 'Live',
                Absent_Since__c = null,
                Last_Seen__c = runStamp
            );
            Posted_Content__c known = existing.get(post.externalId);
            if (known == null) {
                row.Social_Account__c = run.Social_Account__c;
                row.External_Post_Id__c = post.externalId;
                row.First_Seen__c = runStamp;
                row.Tracking_Status__c = 'Daily';
                row.Content_Type__c = 'Video';
                inserts.add(row);
            } else {
                row.Id = known.Id;
                if (known.Availability__c == 'Absent') {
                    restored.add(known.Id);
                }
                updates.add(row);
            }
        }
        if (!inserts.isEmpty()) {
            Database.insert(inserts, AccessLevel.SYSTEM_MODE);
        }
        if (!updates.isEmpty()) {
            Database.update(updates, AccessLevel.SYSTEM_MODE);
        }
        CommentTriageService.triage(restored);
        SocialSyncRunService.add(run, 'Videos_Found__c', byId.size());
        SocialSyncRunService.add(run, 'Videos_Created__c', inserts.size());
        SocialSyncRunService.add(run, 'Videos_Updated__c', updates.size());
        SocialSyncRunService.add(run, 'Videos_Restored__c', restored.size());
    }

    private void markAbsent(Social_Sync_Run__c run) {
        List<Posted_Content__c> missing = new List<Posted_Content__c>();
        for (Posted_Content__c post : [
            SELECT Id
            FROM Posted_Content__c
            WHERE Social_Account__c = :run.Social_Account__c
                AND Availability__c = 'Live'
                AND Is_Manual__c = FALSE
                AND (Last_Seen__c = NULL OR Last_Seen__c < :runStamp)
            WITH SYSTEM_MODE
        ]) {
            missing.add(new Posted_Content__c(Id = post.Id, Availability__c = 'Absent', Absent_Since__c = Date.today()));
        }
        if (!missing.isEmpty()) {
            Database.update(missing, AccessLevel.SYSTEM_MODE);
            CommentTriageService.triage(new Map<Id, Posted_Content__c>(missing).keySet());
        }
        SocialSyncRunService.add(run, 'Videos_Marked_Absent__c', missing.size());
    }

    /**
     * Fails the account's run and moves on to the next account when the scan dies on a governor limit, which the
     * scan's own error handling cannot catch.
     */
    public class ScanFinalizer implements Finalizer {
        private final List<Id> runIds;
        private final Integer index;
        private final Datetime runStamp;

        public ScanFinalizer(List<Id> runIds, Integer index, Datetime runStamp) {
            this.runIds = runIds;
            this.index = index;
            this.runStamp = runStamp;
        }

        public void execute(FinalizerContext context) {
            if (context.getResult() != ParentJobResult.UNHANDLED_EXCEPTION) {
                return;
            }
            handleCrash(runIds, index, runStamp, context.getException()?.getMessage());
        }
    }

    @TestVisible
    private static void handleCrash(List<Id> runIds, Integer index, Datetime runStamp, String message) {
        Social_Sync_Run__c run = SocialSyncRunService.load(new List<Id>{ runIds[index] }).get(runIds[index]);
        if (run != null && run.Status__c != SocialSyncRunService.STATUS_FAILED) {
            SocialSyncRunService.fail(run, 'Scan stopped: ' + (String.isBlank(message) ? 'a platform limit was hit.' : message));
            SocialSyncRunService.save(new List<Social_Sync_Run__c>{ run });
            SocialSyncRunService.failAccounts(new List<Social_Sync_Run__c>{ run });
        }
        SocialSyncChain.enqueue(new SocialChannelScanQueueable(runIds, index + 1, null, runStamp));
    }
}