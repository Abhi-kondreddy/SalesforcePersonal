/**
 * Platform-neutral shapes passed between SocialPlatformClient implementations and the sync jobs.
 */
public class SocialSyncModels {
    public class ClientContext {
        public String namedCredential;
        public String accountExternalId;
        public String uploadsPlaylistId;
        public String apiVersion;
        /** Posts whose format is already settled, so the client can skip any extra format lookups. */
        public Set<String> classifiedPostIds = new Set<String>();
    }

    public class AccountStats {
        public String title;
        public String handle;
        public String profileUrl;
        public String uploadsPlaylistId;
        public Decimal followers;
        public Decimal totalViews;
        public Decimal totalPosts;
    }

    public class PostSummary {
        public String externalId;
        public String title;
        public String url;
        public String thumbnailUrl;
        public Datetime publishedAt;
    }

    public class PostPage {
        public List<PostSummary> posts = new List<PostSummary>();
        public String nextPageToken;
    }

    public class PostStats {
        public String externalId;
        public String title;
        public Decimal views;
        public Decimal likes;
        public Decimal comments;
        public Decimal durationSeconds;
        /** Content_Type__c value such as Video, Short, or Live; null leaves the stored value unchanged. */
        public String contentType;
    }

    public class CommentData {
        public String externalId;
        public String threadId;
        public String parentId;
        public String authorName;
        public String authorChannelId;
        public String authorUrl;
        public String text;
        public Datetime publishedAt;
        public Decimal likeCount;
        public Decimal replyCount;
    }

    public class SyncException extends Exception {
    }
}