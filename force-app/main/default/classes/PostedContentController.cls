/**
 * Backs the posted video record page (metrics chart and checkpoints) and the list of posts not linked to an idea.
 */
public with sharing class PostedContentController {
    private static final Integer MAX_SNAPSHOTS = 120;
    private static final Integer MAX_UNLINKED = 50;
    private static final Integer MAX_ACCOUNT_POSTS = 200;

    /**
     * @param postId Posted_Content__c Id.
     * @return Current totals, snapshot history, and checkpoints against the channel average.
     */
    @AuraEnabled
    public static MetricsView getMetrics(Id postId) {
        try {
            Posted_Content__c post = requirePost(postId);
            MetricsView view = new MetricsView();
            view.post = toRow(post);
            view.likes = post.Likes__c;
            view.comments = post.Comments__c;
            view.engagementRate = post.Engagement_Rate__c;
            view.durationSeconds = post.Duration_Seconds__c;
            view.trackingStatus = post.Tracking_Status__c;
            view.lastSynced = post.Last_Synced__c;
            view.unreadComments = toInt(post.Unread_Comments__c);
            view.unrepliedComments = toInt(post.Unreplied_Comments__c);
            view.daysSincePosted = toInt(post.Days_Since_Posted__c);
            view.ideaId = post.Content_Idea__c;
            view.ideaName = post.Content_Idea__r?.Name;

            List<Content_Metric_Snapshot__c> snapshots = [
                SELECT Snapshot_Date__c, Days_Since_Post__c, Views__c, Likes__c, Comments__c, Views_Delta__c, Likes_Delta__c, Comments_Delta__c
                FROM Content_Metric_Snapshot__c
                WHERE Posted_Content__c = :post.Id
                WITH SYSTEM_MODE
                ORDER BY Snapshot_Date__c DESC
                LIMIT :MAX_SNAPSHOTS
            ];
            for (Integer index = snapshots.size() - 1; index >= 0; index--) {
                Content_Metric_Snapshot__c snapshot = snapshots[index];
                SnapshotPoint point = new SnapshotPoint();
                point.snapshotDate = snapshot.Snapshot_Date__c;
                point.daysSincePost = toInt(snapshot.Days_Since_Post__c);
                point.views = snapshot.Views__c;
                point.likes = snapshot.Likes__c;
                point.comments = snapshot.Comments__c;
                point.viewsDelta = snapshot.Views_Delta__c;
                point.likesDelta = snapshot.Likes_Delta__c;
                point.commentsDelta = snapshot.Comments_Delta__c;
                view.snapshots.add(point);
            }

            AggregateResult averages = [
                SELECT AVG(Views_24h__c) avg24, AVG(Views_7d__c) avg7, AVG(Views_30d__c) avg30, AVG(Views__c) avgViews
                FROM Posted_Content__c
                WHERE Social_Account__c = :post.Social_Account__c AND Id != :post.Id AND Availability__c = 'Live'
                WITH SYSTEM_MODE
            ];
            view.checkpoints.add(checkpoint('First 24 hours', post.Views_24h__c, (Decimal) averages.get('avg24')));
            view.checkpoints.add(checkpoint('First 7 days', post.Views_7d__c, (Decimal) averages.get('avg7')));
            view.checkpoints.add(checkpoint('First 30 days', post.Views_30d__c, (Decimal) averages.get('avg30')));
            view.checkpoints.add(checkpoint('Lifetime', post.Views__c, (Decimal) averages.get('avgViews')));
            return view;
        } catch (AuraHandledException ex) {
            throw ex;
        } catch (Exception ex) {
            throw handled('Unable to load the metrics: ' + messageFor(ex));
        }
    }

    /**
     * @return Live posts not linked to an idea, newest first.
     */
    @AuraEnabled
    public static List<PostRow> getUnlinkedPosts() {
        try {
            List<PostRow> rows = new List<PostRow>();
            for (Posted_Content__c post : [
                SELECT Id, Name, Title__c, Post_Url__c, Platform__c, Availability__c, Views__c, Published_At__c, Thumbnail_Url__c, Content_Type__c
                FROM Posted_Content__c
                WHERE Content_Idea__c = NULL AND Availability__c = 'Live'
                WITH SYSTEM_MODE
                ORDER BY Published_At__c DESC NULLS LAST
                LIMIT :MAX_UNLINKED
            ]) {
                rows.add(toRow(post));
            }
            return rows;
        } catch (Exception ex) {
            throw handled('Unable to load the posts: ' + messageFor(ex));
        }
    }

    /**
     * @param accountId Social_Account__c Id.
     * @param contentTypes Content_Type__c values to include, such as Video, Short, or Live.
     * @return The account's posts of those types, newest first.
     */
    @AuraEnabled
    public static List<PostRow> getAccountPosts(Id accountId, List<String> contentTypes) {
        try {
            if (accountId == null || contentTypes == null || contentTypes.isEmpty()) {
                throw handled('Choose an account and at least one content type.');
            }
            List<PostRow> rows = new List<PostRow>();
            for (Posted_Content__c post : [
                SELECT Id, Name, Title__c, Post_Url__c, Platform__c, Availability__c, Views__c, Likes__c, Comments__c, Published_At__c, Content_Type__c
                FROM Posted_Content__c
                WHERE Social_Account__c = :accountId AND Content_Type__c IN :contentTypes
                WITH SYSTEM_MODE
                ORDER BY Published_At__c DESC NULLS LAST
                LIMIT :MAX_ACCOUNT_POSTS
            ]) {
                rows.add(toRow(post));
            }
            return rows;
        } catch (AuraHandledException ex) {
            throw ex;
        } catch (Exception ex) {
            throw handled('Unable to load the posts: ' + messageFor(ex));
        }
    }

    /**
     * @return Ideas a post can be linked to: everything except Archived and Dropped, most recently changed first.
     */
    @AuraEnabled
    public static List<ContentIdeaController.Option> getLinkableIdeas() {
        try {
            List<ContentIdeaController.Option> options = new List<ContentIdeaController.Option>();
            for (Content_Idea__c idea : [
                SELECT Id, Name, Stage__c
                FROM Content_Idea__c
                WHERE Stage__c NOT IN ('Archived', 'Dropped')
                WITH SYSTEM_MODE
                ORDER BY LastModifiedDate DESC
                LIMIT 200
            ]) {
                options.add(new ContentIdeaController.Option(idea.Name + ' (' + idea.Stage__c + ')', idea.Id));
            }
            return options;
        } catch (Exception ex) {
            throw handled('Unable to load the ideas: ' + messageFor(ex));
        }
    }

    /**
     * Links a posted video to an idea. The idea's stage is not changed; the user marks it Posted when ready.
     *
     * @param postId Posted_Content__c Id.
     * @param ideaId Content_Idea__c Id, or null to unlink.
     */
    @AuraEnabled
    public static void linkPost(Id postId, Id ideaId) {
        try {
            Posted_Content__c post = requirePost(postId);
            Set<Id> ideaIds = new Set<Id>();
            if (post.Content_Idea__c != null) {
                ideaIds.add(post.Content_Idea__c);
            }
            if (ideaId != null) {
                if ([SELECT COUNT() FROM Content_Idea__c WHERE Id = :ideaId WITH SYSTEM_MODE] == 0) {
                    throw handled('That idea could not be found.');
                }
                ideaIds.add(ideaId);
            }
            Database.update(new Posted_Content__c(Id = post.Id, Content_Idea__c = ideaId), AccessLevel.SYSTEM_MODE);
            ContentIdeaRollupService.recalculate(ideaIds);
        } catch (AuraHandledException ex) {
            throw ex;
        } catch (Exception ex) {
            throw handled('Unable to link the post: ' + messageFor(ex));
        }
    }

    /**
     * Builds a row from whichever fields the caller queried.
     *
     * @param post Posted_Content__c with at least Id and Name.
     * @return Row for the UI.
     */
    public static PostRow toRow(Posted_Content__c post) {
        Map<String, Object> fields = post.getPopulatedFieldsAsMap();
        PostRow row = new PostRow();
        row.recordId = post.Id;
        row.name = (String) fields.get('Name');
        row.title = fields.containsKey('Title__c') && fields.get('Title__c') != null ? (String) fields.get('Title__c') : row.name;
        row.url = (String) fields.get('Post_Url__c');
        row.platform = (String) fields.get('Platform__c');
        row.availability = (String) fields.get('Availability__c');
        row.views = (Decimal) fields.get('Views__c');
        row.likes = (Decimal) fields.get('Likes__c');
        row.comments = (Decimal) fields.get('Comments__c');
        row.publishedAt = (Datetime) fields.get('Published_At__c');
        row.thumbnailUrl = (String) fields.get('Thumbnail_Url__c');
        row.contentType = (String) fields.get('Content_Type__c');
        row.isAbsent = row.availability == 'Absent';
        return row;
    }

    private static Checkpoint checkpoint(String label, Decimal value, Decimal average) {
        Checkpoint item = new Checkpoint();
        item.label = label;
        item.value = value;
        item.channelAverage = average == null ? null : average.setScale(0);
        if (value != null && average != null && average > 0) {
            item.deltaPercent = ((value - average) / average * 100).setScale(0);
            item.isAbove = value >= average;
        }
        return item;
    }

    private static Posted_Content__c requirePost(Id postId) {
        if (postId == null) {
            throw handled('Choose a post.');
        }
        List<Posted_Content__c> rows = [
            SELECT
                Id, Name, Title__c, Post_Url__c, Platform__c, Availability__c, Views__c, Likes__c, Comments__c, Published_At__c,
                Thumbnail_Url__c, Content_Type__c, Engagement_Rate__c, Duration_Seconds__c, Tracking_Status__c, Last_Synced__c,
                Unread_Comments__c, Unreplied_Comments__c, Days_Since_Posted__c, Views_24h__c, Views_7d__c, Views_30d__c,
                Social_Account__c, Content_Idea__c, Content_Idea__r.Name
            FROM Posted_Content__c
            WHERE Id = :postId
            WITH SYSTEM_MODE
            LIMIT 1
        ];
        if (rows.isEmpty()) {
            throw handled('That post could not be found.');
        }
        return rows[0];
    }

    private static Integer toInt(Decimal value) {
        return value == null ? 0 : value.intValue();
    }

    private static String messageFor(Exception ex) {
        if (ex instanceof DmlException && ((DmlException) ex).getNumDml() > 0) {
            return ((DmlException) ex).getDmlMessage(0);
        }
        return ex.getMessage();
    }

    private static AuraHandledException handled(String message) {
        AuraHandledException error = new AuraHandledException(message);
        error.setMessage(message);
        return error;
    }

    public class PostRow {
        @AuraEnabled public Id recordId;
        @AuraEnabled public String name;
        @AuraEnabled public String title;
        @AuraEnabled public String url;
        @AuraEnabled public String platform;
        @AuraEnabled public String availability;
        @AuraEnabled public Boolean isAbsent;
        @AuraEnabled public Decimal views;
        @AuraEnabled public Decimal likes;
        @AuraEnabled public Decimal comments;
        @AuraEnabled public Datetime publishedAt;
        @AuraEnabled public String thumbnailUrl;
        @AuraEnabled public String contentType;
    }

    public class MetricsView {
        @AuraEnabled public PostRow post;
        @AuraEnabled public Decimal likes;
        @AuraEnabled public Decimal comments;
        @AuraEnabled public Decimal engagementRate;
        @AuraEnabled public Decimal durationSeconds;
        @AuraEnabled public String trackingStatus;
        @AuraEnabled public Datetime lastSynced;
        @AuraEnabled public Integer unreadComments;
        @AuraEnabled public Integer unrepliedComments;
        @AuraEnabled public Integer daysSincePosted;
        @AuraEnabled public Id ideaId;
        @AuraEnabled public String ideaName;
        @AuraEnabled public List<SnapshotPoint> snapshots = new List<SnapshotPoint>();
        @AuraEnabled public List<Checkpoint> checkpoints = new List<Checkpoint>();
    }

    public class SnapshotPoint {
        @AuraEnabled public Date snapshotDate;
        @AuraEnabled public Integer daysSincePost;
        @AuraEnabled public Decimal views;
        @AuraEnabled public Decimal likes;
        @AuraEnabled public Decimal comments;
        @AuraEnabled public Decimal viewsDelta;
        @AuraEnabled public Decimal likesDelta;
        @AuraEnabled public Decimal commentsDelta;
    }

    public class Checkpoint {
        @AuraEnabled public String label;
        @AuraEnabled public Decimal value;
        @AuraEnabled public Decimal channelAverage;
        @AuraEnabled public Decimal deltaPercent;
        @AuraEnabled public Boolean isAbove = false;
    }
}