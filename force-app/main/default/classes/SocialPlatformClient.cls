/**
 * Read-only access to one social platform. Social_Platform__mdt.Provider_Class__c names the implementation.
 */
public interface SocialPlatformClient {
    /**
     * @return Follower and view totals for the account, plus the id used to list its uploads.
     */
    SocialSyncModels.AccountStats getAccountStats(SocialSyncModels.ClientContext context);

    /**
     * @param pageToken Null for the first page.
     * @return One page of the account's uploads and the token for the next page, or a null token on the last page.
     */
    SocialSyncModels.PostPage getPostPage(SocialSyncModels.ClientContext context, String pageToken);

    /**
     * @param postIds Up to 50 post ids.
     * @return Stats for the posts that still exist. Missing ids are deleted or private.
     */
    List<SocialSyncModels.PostStats> getPostStats(SocialSyncModels.ClientContext context, List<String> postIds);

    /**
     * @param since Return comment threads active since this time. Null for the newest page only.
     * @return Top-level comments and their replies.
     */
    List<SocialSyncModels.CommentData> getComments(SocialSyncModels.ClientContext context, String postId, Datetime since);

    /**
     * @param threadIds Up to 50 thread ids to re-read, so replies on older threads are found.
     * @return Top-level comments and their replies.
     */
    List<SocialSyncModels.CommentData> getThreads(SocialSyncModels.ClientContext context, List<String> threadIds);
}