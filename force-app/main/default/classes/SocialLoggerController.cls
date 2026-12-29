/**
 * Manual logging for accounts without API sync, such as Instagram: follower snapshots and post stats.
 */
public with sharing class SocialLoggerController {
    public static final String MANUAL_PREFIX = 'MANUAL-';

    /**
     * @return Active accounts with their latest values.
     */
    @AuraEnabled
    public static List<AccountOption> getAccounts() {
        try {
            List<AccountOption> options = new List<AccountOption>();
            for (Social_Account__c account : [
                SELECT Id, Name, Platform__c, Sync_Mode__c, Current_Followers__c, Current_Total_Views__c, Handle__c
                FROM Social_Account__c
                WHERE Is_Active__c = TRUE
                WITH SYSTEM_MODE
                ORDER BY Sync_Mode__c DESC, Name
            ]) {
                AccountOption option = new AccountOption();
                option.recordId = account.Id;
                option.name = account.Name;
                option.platform = account.Platform__c;
                option.isManual = account.Sync_Mode__c != 'API';
                option.currentFollowers = account.Current_Followers__c;
                option.currentTotalViews = account.Current_Total_Views__c;
                option.handle = account.Handle__c;
                options.add(option);
            }
            return options;
        } catch (Exception ex) {
            throw handled('Unable to load accounts: ' + messageFor(ex));
        }
    }

    /**
     * @param accountId Account whose manual posts to list.
     * @return Recent manual posts, newest first.
     */
    @AuraEnabled
    public static List<PostedContentController.PostRow> getManualPosts(Id accountId) {
        try {
            List<PostedContentController.PostRow> rows = new List<PostedContentController.PostRow>();
            for (Posted_Content__c post : [
                SELECT Id, Name, Title__c, Post_Url__c, Platform__c, Availability__c, Views__c, Published_At__c, Content_Type__c
                FROM Posted_Content__c
                WHERE Social_Account__c = :accountId AND Is_Manual__c = TRUE
                WITH SYSTEM_MODE
                ORDER BY Published_At__c DESC NULLS LAST
                LIMIT 50
            ]) {
                rows.add(PostedContentController.toRow(post));
            }
            return rows;
        } catch (Exception ex) {
            throw handled('Unable to load posts: ' + messageFor(ex));
        }
    }

    /**
     * Saves one snapshot per account per day. Logging the same day again overwrites it.
     *
     * @param input Snapshot values.
     * @return Id of the snapshot.
     */
    @AuraEnabled
    public static Id logAccountSnapshot(AccountSnapshotInput input) {
        try {
            if (input == null || input.accountId == null) {
                throw handled('Choose an account.');
            }
            if (input.followers == null && input.totalViews == null && input.reach == null && input.profileViews == null) {
                throw handled('Enter at least followers, views, reach, or profile views.');
            }
            requireAccount(input.accountId);
            Date snapshotDate = input.snapshotDate == null ? Date.today() : input.snapshotDate;
            if (snapshotDate > Date.today()) {
                throw handled('The snapshot date cannot be in the future.');
            }
            Account_Snapshot__c snapshot = new Account_Snapshot__c(
                Social_Account__c = input.accountId,
                Snapshot_Date__c = snapshotDate,
                Unique_Key__c = AccountSnapshotTriggerHandler.snapshotKey(input.accountId, snapshotDate),
                Followers__c = input.followers,
                Following__c = input.following,
                Total_Posts__c = input.totalPosts,
                Total_Views__c = input.totalViews,
                Reach__c = input.reach,
                Impressions__c = input.impressions,
                Profile_Views__c = input.profileViews,
                Website_Clicks__c = input.websiteClicks,
                Source__c = 'Manual'
            );
            Database.upsert(snapshot, Account_Snapshot__c.Unique_Key__c, true, AccessLevel.SYSTEM_MODE);
            return snapshot.Id;
        } catch (AuraHandledException ex) {
            throw ex;
        } catch (Exception ex) {
            throw handled('Unable to save the snapshot: ' + messageFor(ex));
        }
    }

    /**
     * Creates a manual post, or updates one when postId is set, and writes today's metric snapshot.
     *
     * @param input Post values.
     * @return Id of the post.
     */
    @AuraEnabled
    public static Id logManualPost(ManualPostInput input) {
        try {
            if (input == null || input.accountId == null) {
                throw handled('Choose an account.');
            }
            requireAccount(input.accountId);
            Posted_Content__c post;
            if (input.postId != null) {
                List<Posted_Content__c> existing = [
                    SELECT Id, External_Post_Id__c, Social_Account__c, Is_Manual__c
                    FROM Posted_Content__c
                    WHERE Id = :input.postId
                    WITH SYSTEM_MODE
                    LIMIT 1
                ];
                if (existing.isEmpty() || !existing[0].Is_Manual__c) {
                    throw handled('Only manually logged posts can be updated here.');
                }
                post = new Posted_Content__c(Id = existing[0].Id);
            } else {
                if (String.isBlank(input.title)) {
                    throw handled('Add a title or caption.');
                }
                post = new Posted_Content__c(
                    Social_Account__c = input.accountId,
                    External_Post_Id__c = MANUAL_PREFIX + EncodingUtil.convertToHex(Crypto.generateAesKey(128)).left(24),
                    Is_Manual__c = true,
                    Availability__c = 'Live',
                    Tracking_Status__c = 'Stopped',
                    First_Seen__c = System.now()
                );
            }
            if (String.isNotBlank(input.title)) {
                post.Name = input.title.trim().left(80);
                post.Title__c = input.title.trim().left(255);
            }
            if (String.isNotBlank(input.url)) {
                post.Post_Url__c = input.url.trim();
            }
            if (String.isNotBlank(input.contentType)) {
                post.Content_Type__c = input.contentType;
            }
            if (input.publishedDate != null) {
                post.Published_At__c = Datetime.newInstance(input.publishedDate, Time.newInstance(12, 0, 0, 0));
            }
            if (input.ideaId != null) {
                post.Content_Idea__c = input.ideaId;
            }
            Map<String, Decimal> metrics = new Map<String, Decimal>{
                'Views__c' => input.views,
                'Likes__c' => input.likes,
                'Comments__c' => input.comments,
                'Shares__c' => input.shares,
                'Saves__c' => input.saves,
                'Reach__c' => input.reach
            };
            for (String field : metrics.keySet()) {
                if (metrics.get(field) != null) {
                    post.put(field, metrics.get(field));
                }
            }
            post.Last_Synced__c = System.now();
            post.Last_Snapshot_Date__c = Date.today();
            if (post.Id == null) {
                Database.insert(post, AccessLevel.SYSTEM_MODE);
            } else {
                Database.update(post, AccessLevel.SYSTEM_MODE);
            }
            Posted_Content__c saved = [
                SELECT Id, External_Post_Id__c, Published_At__c, Content_Idea__c FROM Posted_Content__c WHERE Id = :post.Id WITH SYSTEM_MODE
            ];
            Content_Metric_Snapshot__c previous = latestSnapshot(saved.Id);
            Content_Metric_Snapshot__c snapshot = new Content_Metric_Snapshot__c(
                Posted_Content__c = saved.Id,
                Snapshot_Date__c = Date.today(),
                Unique_Key__c = SocialMetricsBatch.snapshotKey(saved.External_Post_Id__c, Date.today()),
                Days_Since_Post__c = saved.Published_At__c == null ? null : saved.Published_At__c.date().daysBetween(Date.today()),
                Views__c = input.views,
                Likes__c = input.likes,
                Comments__c = input.comments,
                Shares__c = input.shares,
                Saves__c = input.saves,
                Reach__c = input.reach,
                Views_Delta__c = delta(input.views, previous?.Views__c),
                Likes_Delta__c = delta(input.likes, previous?.Likes__c),
                Comments_Delta__c = delta(input.comments, previous?.Comments__c)
            );
            Database.upsert(snapshot, Content_Metric_Snapshot__c.Unique_Key__c, true, AccessLevel.SYSTEM_MODE);
            if (saved.Content_Idea__c != null) {
                ContentIdeaRollupService.recalculate(new Set<Id>{ saved.Content_Idea__c });
            }
            return saved.Id;
        } catch (AuraHandledException ex) {
            throw ex;
        } catch (Exception ex) {
            throw handled('Unable to save the post: ' + messageFor(ex));
        }
    }

    private static Content_Metric_Snapshot__c latestSnapshot(Id postId) {
        Date today = Date.today();
        List<Content_Metric_Snapshot__c> rows = [
            SELECT Views__c, Likes__c, Comments__c
            FROM Content_Metric_Snapshot__c
            WHERE Posted_Content__c = :postId AND Snapshot_Date__c < :today
            WITH SYSTEM_MODE
            ORDER BY Snapshot_Date__c DESC
            LIMIT 1
        ];
        return rows.isEmpty() ? null : rows[0];
    }

    private static void requireAccount(Id accountId) {
        if ([SELECT COUNT() FROM Social_Account__c WHERE Id = :accountId WITH SYSTEM_MODE] == 0) {
            throw handled('That account could not be found.');
        }
    }

    private static Decimal delta(Decimal current, Decimal previous) {
        return current == null || previous == null ? null : current - previous;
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

    public class AccountOption {
        @AuraEnabled public Id recordId;
        @AuraEnabled public String name;
        @AuraEnabled public String platform;
        @AuraEnabled public String handle;
        @AuraEnabled public Boolean isManual;
        @AuraEnabled public Decimal currentFollowers;
        @AuraEnabled public Decimal currentTotalViews;
    }

    public class AccountSnapshotInput {
        @AuraEnabled public Id accountId;
        @AuraEnabled public Date snapshotDate;
        @AuraEnabled public Decimal followers;
        @AuraEnabled public Decimal following;
        @AuraEnabled public Decimal totalPosts;
        @AuraEnabled public Decimal totalViews;
        @AuraEnabled public Decimal reach;
        @AuraEnabled public Decimal impressions;
        @AuraEnabled public Decimal profileViews;
        @AuraEnabled public Decimal websiteClicks;
    }

    public class ManualPostInput {
        @AuraEnabled public Id accountId;
        @AuraEnabled public Id postId;
        @AuraEnabled public Id ideaId;
        @AuraEnabled public String title;
        @AuraEnabled public String url;
        @AuraEnabled public String contentType;
        @AuraEnabled public Date publishedDate;
        @AuraEnabled public Decimal views;
        @AuraEnabled public Decimal likes;
        @AuraEnabled public Decimal comments;
        @AuraEnabled public Decimal shares;
        @AuraEnabled public Decimal saves;
        @AuraEnabled public Decimal reach;
    }
}