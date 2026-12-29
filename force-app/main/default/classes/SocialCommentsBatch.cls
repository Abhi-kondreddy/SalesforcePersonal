/**
 * Pulls new comments for recent posts and re-reads threads that are still waiting for a reply, so a reply made on
 * the platform clears the comment from the inbox. It finishes the sync runs and refreshes the reply to-dos.
 */
public without sharing class SocialCommentsBatch implements Database.Batchable<SObject>, Database.AllowsCallouts, Database.Stateful {
    public static final Integer SCOPE_SIZE = 20;
    private static final Integer MAX_WAITING_THREADS = 50;

    private final List<Id> runIds;
    private Map<Id, Id> runByAccount = new Map<Id, Id>();

    public SocialCommentsBatch(List<Id> runIds) {
        this.runIds = runIds == null ? new List<Id>() : runIds;
    }

    public Database.QueryLocator start(Database.BatchableContext context) {
        List<Social_Sync_Run__c> runs = new List<Social_Sync_Run__c>();
        Integer windowDays = 0;
        for (Social_Sync_Run__c run : SocialSyncRunService.load(runIds).values()) {
            if (run.Status__c == SocialSyncRunService.STATUS_FAILED) {
                continue;
            }
            Social_Platform__mdt config = SocialPlatformConfig.get(run.Social_Account__r.Platform_Config__c);
            run.Status__c = SocialSyncRunService.STATUS_COMMENTS;
            run.Batch_Job_Id__c = context == null ? null : context.getJobId();
            runs.add(run);
            if (config == null || config.Sync_Comments__c != true) {
                run.Current_Step__c = 'Comments are turned off for this platform';
                continue;
            }
            run.Current_Step__c = 'Reading comments';
            runByAccount.put(run.Social_Account__c, run.Id);
            windowDays = Math.max(windowDays, SocialPlatformConfig.commentDays(config));
        }
        SocialSyncRunService.save(runs);
        Set<Id> accountIds = runByAccount.keySet();
        Datetime cutoff = System.now().addDays(-windowDays);
        Set<Id> waitingPostIds = new Set<Id>();
        for (AggregateResult row : [
            SELECT Posted_Content__c postId
            FROM Content_Comment__c
            WHERE Needs_Reply__c = TRUE AND Posted_Content__r.Social_Account__c IN :accountIds
            WITH SYSTEM_MODE
            GROUP BY Posted_Content__c
        ]) {
            waitingPostIds.add((Id) row.get('postId'));
        }
        return Database.getQueryLocator([
            SELECT
                Id, Social_Account__c, External_Post_Id__c, Published_At__c, Last_Comment_Sync__c, Comments__c,
                Social_Account__r.Platform_Config__c, Social_Account__r.External_Id__c, Social_Account__r.Uploads_Playlist_Id__c
            FROM Posted_Content__c
            WHERE Social_Account__c IN :accountIds AND Availability__c = 'Live' AND Is_Manual__c = FALSE
                AND (Published_At__c >= :cutoff OR Id IN :waitingPostIds)
            WITH SYSTEM_MODE
            ORDER BY Published_At__c DESC
        ]);
    }

    public void execute(Database.BatchableContext context, List<Posted_Content__c> scope) {
        Map<Id, List<String>> waitingThreads = waitingThreadsByPost(new Map<Id, Posted_Content__c>(scope).keySet());
        Map<Id, List<SocialSyncModels.CommentData>> fetched = new Map<Id, List<SocialSyncModels.CommentData>>();
        Map<Id, String> errorsByAccount = new Map<Id, String>();
        Datetime syncedAt = System.now();
        for (Posted_Content__c post : scope) {
            if (errorsByAccount.containsKey(post.Social_Account__c)) {
                continue;
            }
            Social_Platform__mdt config = SocialPlatformConfig.get(post.Social_Account__r.Platform_Config__c);
            try {
                SocialPlatformClient client = SocialPlatformConfig.clientFor(config);
                SocialSyncModels.ClientContext clientContext = SocialPlatformConfig.contextFor(post.Social_Account__r, config);
                List<SocialSyncModels.CommentData> comments = new List<SocialSyncModels.CommentData>();
                Integer windowDays = SocialPlatformConfig.commentDays(config);
                Boolean inWindow = post.Published_At__c != null && post.Published_At__c >= syncedAt.addDays(-windowDays);
                Boolean hasComments = post.Comments__c == null || post.Comments__c > 0;
                if (inWindow && hasComments) {
                    comments.addAll(client.getComments(clientContext, post.External_Post_Id__c, post.Last_Comment_Sync__c));
                }
                if (waitingThreads.containsKey(post.Id)) {
                    comments.addAll(client.getThreads(clientContext, waitingThreads.get(post.Id)));
                }
                fetched.put(post.Id, comments);
            } catch (Exception ex) {
                errorsByAccount.put(post.Social_Account__c, 'Comments failed: ' + ex.getMessage());
            }
        }

        Map<Id, Posted_Content__c> postsById = new Map<Id, Posted_Content__c>(scope);
        Map<Id, Integer> syncedByAccount = new Map<Id, Integer>();
        Map<Id, Integer> unreadByAccount = new Map<Id, Integer>();
        saveComments(fetched, postsById, syncedByAccount, unreadByAccount);

        List<Posted_Content__c> postUpdates = new List<Posted_Content__c>();
        for (Id postId : fetched.keySet()) {
            postUpdates.add(new Posted_Content__c(Id = postId, Last_Comment_Sync__c = syncedAt));
        }
        if (!postUpdates.isEmpty()) {
            Database.update(postUpdates, AccessLevel.SYSTEM_MODE);
        }
        CommentTriageService.triage(fetched.keySet());
        updateRuns(postsById.values(), syncedByAccount, unreadByAccount, errorsByAccount);
    }

    public void finish(Database.BatchableContext context) {
        Map<Id, Social_Sync_Run__c> runs = SocialSyncRunService.load(runIds);
        String errors = SocialSyncRunService.jobErrors(context?.getJobId());
        if (errors != null) {
            for (Social_Sync_Run__c run : runs.values()) {
                SocialSyncRunService.warn(run, 'Some comments did not sync. ' + errors);
            }
        }
        Set<Id> accountIds = new Set<Id>();
        for (Social_Sync_Run__c run : runs.values()) {
            accountIds.add(run.Social_Account__c);
        }
        CommentTriageService.refreshReplyToDos(accountIds);

        Map<Id, Integer> waitingByAccount = new Map<Id, Integer>();
        for (AggregateResult row : [
            SELECT Posted_Content__r.Social_Account__c accountId, COUNT(Id) total
            FROM Content_Comment__c
            WHERE Needs_Reply__c = TRUE AND Posted_Content__r.Social_Account__c IN :accountIds
            WITH SYSTEM_MODE
            GROUP BY Posted_Content__r.Social_Account__c
        ]) {
            waitingByAccount.put((Id) row.get('accountId'), (Integer) row.get('total'));
        }

        List<Social_Account__c> accountUpdates = new List<Social_Account__c>();
        List<Social_Sync_Run__c> finished = new List<Social_Sync_Run__c>();
        for (Social_Sync_Run__c run : runs.values()) {
            if (run.Status__c == SocialSyncRunService.STATUS_FAILED) {
                continue;
            }
            Boolean partial = String.isNotBlank(run.Error_Message__c);
            run.Status__c = SocialSyncRunService.STATUS_COMPLETED;
            run.Finished_At__c = System.now();
            run.Current_Step__c = 'Done: ' + run.Videos_Found__c + ' videos, ' + run.New_Unread_Comments__c + ' new comments';
            finished.add(run);
            accountUpdates.add(new Social_Account__c(
                Id = run.Social_Account__c,
                Last_Synced__c = System.now(),
                Last_Sync_Status__c = partial ? 'Partial' : 'Success',
                Last_Sync_Error__c = partial ? run.Error_Message__c.left(32000) : null
            ));
            Integer newComments = run.New_Unread_Comments__c == null ? 0 : run.New_Unread_Comments__c.intValue();
            Integer waiting = waitingByAccount.containsKey(run.Social_Account__c) ? waitingByAccount.get(run.Social_Account__c) : 0;
            if (newComments > 0 || run.Trigger__c == 'Manual' || partial) {
                SocialNotificationService.notifyOwner(
                    run.Social_Account__r.Name + (partial ? ' sync finished with problems' : ' sync finished'),
                    newComments + ' new comment(s), ' + waiting + ' waiting for a reply. '
                        + run.Videos_Created__c + ' new video(s), ' + run.Videos_Marked_Absent__c + ' marked absent.',
                    run.Social_Account__c
                );
            }
        }
        SocialSyncRunService.save(finished);
        if (!accountUpdates.isEmpty()) {
            Database.update(accountUpdates, AccessLevel.SYSTEM_MODE);
        }
    }

    private static Map<Id, List<String>> waitingThreadsByPost(Set<Id> postIds) {
        Map<Id, Set<String>> threads = new Map<Id, Set<String>>();
        for (Content_Comment__c comment : [
            SELECT Posted_Content__c, Thread_Id__c
            FROM Content_Comment__c
            WHERE Posted_Content__c IN :postIds AND Needs_Reply__c = TRUE AND Thread_Id__c != NULL
            WITH SYSTEM_MODE
            ORDER BY Published_At__c DESC
        ]) {
            if (!threads.containsKey(comment.Posted_Content__c)) {
                threads.put(comment.Posted_Content__c, new Set<String>());
            }
            Set<String> ids = threads.get(comment.Posted_Content__c);
            if (ids.size() < MAX_WAITING_THREADS) {
                ids.add(comment.Thread_Id__c);
            }
        }
        Map<Id, List<String>> result = new Map<Id, List<String>>();
        for (Id postId : threads.keySet()) {
            result.put(postId, new List<String>(threads.get(postId)));
        }
        return result;
    }

    private static void saveComments(
        Map<Id, List<SocialSyncModels.CommentData>> fetched,
        Map<Id, Posted_Content__c> postsById,
        Map<Id, Integer> syncedByAccount,
        Map<Id, Integer> unreadByAccount
    ) {
        Map<String, SocialSyncModels.CommentData> byExternalId = new Map<String, SocialSyncModels.CommentData>();
        Map<String, Id> postByExternalId = new Map<String, Id>();
        for (Id postId : fetched.keySet()) {
            for (SocialSyncModels.CommentData comment : fetched.get(postId)) {
                if (String.isBlank(comment.externalId)) {
                    continue;
                }
                byExternalId.put(comment.externalId, comment);
                postByExternalId.put(comment.externalId, postId);
            }
        }
        if (byExternalId.isEmpty()) {
            return;
        }
        Map<String, Id> idByExternalId = new Map<String, Id>();
        for (Content_Comment__c existing : [
            SELECT Id, External_Comment_Id__c
            FROM Content_Comment__c
            WHERE External_Comment_Id__c IN :byExternalId.keySet()
            WITH SYSTEM_MODE
        ]) {
            idByExternalId.put(existing.External_Comment_Id__c, existing.Id);
        }
        List<Content_Comment__c> inserts = new List<Content_Comment__c>();
        List<Content_Comment__c> updates = new List<Content_Comment__c>();
        for (String externalId : byExternalId.keySet()) {
            SocialSyncModels.CommentData data = byExternalId.get(externalId);
            Posted_Content__c post = postsById.get(postByExternalId.get(externalId));
            Boolean isOwner = String.isNotBlank(data.authorChannelId) && data.authorChannelId == post.Social_Account__r.External_Id__c;
            Content_Comment__c row = new Content_Comment__c(
                Thread_Id__c = data.threadId,
                Author_Name__c = data.authorName == null ? null : data.authorName.left(255),
                Author_Channel_Id__c = data.authorChannelId,
                Author_Url__c = data.authorUrl,
                Comment_Text__c = data.text == null ? null : data.text.left(32000),
                Published_At__c = data.publishedAt,
                Like_Count__c = data.likeCount,
                Reply_Count__c = data.replyCount,
                Is_Owner_Reply__c = isOwner
            );
            Id existingId = idByExternalId.get(externalId);
            if (existingId == null) {
                row.Posted_Content__c = post.Id;
                row.External_Comment_Id__c = externalId;
                row.Status__c = isOwner ? CommentTriageService.STATUS_REVIEWED : CommentTriageService.STATUS_NEW;
                inserts.add(row);
                increment(syncedByAccount, post.Social_Account__c);
                if (!isOwner) {
                    increment(unreadByAccount, post.Social_Account__c);
                }
            } else {
                row.Id = existingId;
                updates.add(row);
            }
        }
        if (!inserts.isEmpty()) {
            Database.insert(inserts, AccessLevel.SYSTEM_MODE);
            for (Content_Comment__c row : inserts) {
                idByExternalId.put(row.External_Comment_Id__c, row.Id);
            }
        }
        if (!updates.isEmpty()) {
            Database.update(updates, AccessLevel.SYSTEM_MODE);
        }
        List<Content_Comment__c> parents = new List<Content_Comment__c>();
        for (Content_Comment__c row : inserts) {
            SocialSyncModels.CommentData data = byExternalId.get(row.External_Comment_Id__c);
            if (String.isNotBlank(data.parentId) && idByExternalId.containsKey(data.parentId)) {
                parents.add(new Content_Comment__c(Id = row.Id, Parent_Comment__c = idByExternalId.get(data.parentId)));
            }
        }
        if (!parents.isEmpty()) {
            Database.update(parents, AccessLevel.SYSTEM_MODE);
        }
    }

    private void updateRuns(List<Posted_Content__c> posts, Map<Id, Integer> synced, Map<Id, Integer> unread, Map<Id, String> errors) {
        Set<Id> ids = new Set<Id>();
        for (Posted_Content__c post : posts) {
            if (runByAccount.containsKey(post.Social_Account__c)) {
                ids.add(runByAccount.get(post.Social_Account__c));
            }
        }
        if (ids.isEmpty()) {
            return;
        }
        List<Social_Sync_Run__c> runs = SocialSyncRunService.load(ids).values();
        for (Social_Sync_Run__c run : runs) {
            Id accountId = run.Social_Account__c;
            SocialSyncRunService.add(run, 'Comments_Synced__c', synced.get(accountId));
            SocialSyncRunService.add(run, 'New_Unread_Comments__c', unread.get(accountId));
            if (errors.containsKey(accountId)) {
                SocialSyncRunService.warn(run, errors.get(accountId));
            }
            run.Current_Step__c = 'Reading comments: ' + run.Comments_Synced__c + ' new so far';
        }
        SocialSyncRunService.save(runs);
    }

    private static void increment(Map<Id, Integer> counts, Id key) {
        counts.put(key, (counts.containsKey(key) ? counts.get(key) : 0) + 1);
    }
}