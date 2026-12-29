/**
 * Backs the comments inbox. Replies are written on the platform; this only tracks read, ignored, and waiting state.
 */
public with sharing class ContentCommentController {
    public static final String FILTER_NEEDS_REPLY = 'needsReply';
    public static final String FILTER_UNREAD = 'unread';
    public static final String FILTER_IDEAS = 'ideas';
    public static final String FILTER_ALL = 'all';
    private static final Integer MAX_ROWS = 200;

    /**
     * @param filter needsReply (default), unread, ideas, or all.
     * @param category Category__c value to narrow by. Optional.
     * @param postId Posted_Content__c to narrow by. Optional.
     * @return Counts for each filter and the matching comments, newest first.
     */
    @AuraEnabled
    public static Inbox getInbox(String filter, String category, Id postId) {
        try {
            String activeFilter = String.isBlank(filter) ? FILTER_NEEDS_REPLY : filter;
            Inbox inbox = new Inbox();
            inbox.filter = activeFilter;
            String scope = postId == null ? '' : ' AND Posted_Content__c = :postId';
            Map<String, Object> countBinds = new Map<String, Object>{ 'postId' => postId };
            inbox.needsReplyCount = Database.countQueryWithBinds(
                'SELECT COUNT() FROM Content_Comment__c WHERE Needs_Reply__c = TRUE' + scope, countBinds, AccessLevel.SYSTEM_MODE
            );
            inbox.unreadCount = Database.countQueryWithBinds(
                'SELECT COUNT() FROM Content_Comment__c WHERE Status__c = \'New\' AND Is_Owner_Reply__c = FALSE' + scope,
                countBinds,
                AccessLevel.SYSTEM_MODE
            );
            inbox.ideaCount = Database.countQueryWithBinds(
                'SELECT COUNT() FROM Content_Comment__c WHERE Category__c = \'Idea\' AND Converted_To_Idea__c = FALSE '
                    + 'AND Status__c != \'Ignored\' AND Is_Owner_Reply__c = FALSE' + scope,
                countBinds,
                AccessLevel.SYSTEM_MODE
            );

            String query =
                'SELECT Id, Author_Name__c, Author_Url__c, Comment_Text__c, Published_At__c, Like_Count__c, Reply_Count__c, '
                + 'Category__c, Status__c, Needs_Reply__c, Is_Owner_Reply__c, Has_Owner_Reply__c, Converted_To_Idea__c, '
                + 'External_Comment_Id__c, Parent_Comment__c, Parent_Comment__r.Comment_Text__c, '
                + 'Posted_Content__c, Posted_Content__r.Name, Posted_Content__r.Title__c, Posted_Content__r.Post_Url__c '
                + 'FROM Content_Comment__c';
            List<String> conditions = new List<String>();
            if (activeFilter == FILTER_NEEDS_REPLY) {
                conditions.add('Needs_Reply__c = TRUE');
            } else if (activeFilter == FILTER_UNREAD) {
                conditions.add('Status__c = \'New\' AND Is_Owner_Reply__c = FALSE');
            } else if (activeFilter == FILTER_IDEAS) {
                conditions.add('Category__c = \'Idea\' AND Converted_To_Idea__c = FALSE AND Status__c != \'Ignored\' AND Is_Owner_Reply__c = FALSE');
            }
            // All (and any other value) shows every synced comment, including the owner's own.
            if (String.isNotBlank(category)) {
                conditions.add('Category__c = :category');
            }
            if (postId != null) {
                conditions.add('Posted_Content__c = :postId');
            }
            if (!conditions.isEmpty()) {
                query += ' WHERE ' + String.join(conditions, ' AND ');
            }
            query += ' ORDER BY Published_At__c DESC NULLS LAST LIMIT ' + MAX_ROWS;
            Map<String, Object> binds = new Map<String, Object>{ 'category' => category, 'postId' => postId };
            List<Content_Comment__c> rows = Database.queryWithBinds(query, binds, AccessLevel.SYSTEM_MODE);
            for (Content_Comment__c comment : rows) {
                inbox.comments.add(toRow(comment));
            }
            return inbox;
        } catch (Exception ex) {
            throw handled('Unable to load comments: ' + messageFor(ex));
        }
    }

    /**
     * @param commentIds Comments to mark as read. They still need a reply until one is found on the platform.
     */
    @AuraEnabled
    public static void markReviewed(List<Id> commentIds) {
        setStatus(commentIds, CommentTriageService.STATUS_REVIEWED, 'Unable to mark comments as read: ');
    }

    /**
     * @param commentIds Comments that need no reply.
     */
    @AuraEnabled
    public static void ignore(List<Id> commentIds) {
        setStatus(commentIds, CommentTriageService.STATUS_IGNORED, 'Unable to ignore comments: ');
    }

    private static void setStatus(List<Id> commentIds, String status, String errorPrefix) {
        try {
            if (commentIds == null || commentIds.isEmpty()) {
                throw handled('Choose at least one comment.');
            }
            List<Content_Comment__c> updates = new List<Content_Comment__c>();
            Set<Id> accountIds = new Set<Id>();
            for (Content_Comment__c comment : [
                SELECT Id, Status__c, Posted_Content__r.Social_Account__c
                FROM Content_Comment__c
                WHERE Id IN :commentIds
                WITH SYSTEM_MODE
            ]) {
                accountIds.add(comment.Posted_Content__r.Social_Account__c);
                if (status == CommentTriageService.STATUS_REVIEWED && comment.Status__c != CommentTriageService.STATUS_NEW) {
                    continue;
                }
                Content_Comment__c row = new Content_Comment__c(Id = comment.Id, Status__c = status);
                if (status == CommentTriageService.STATUS_IGNORED) {
                    row.Needs_Reply__c = false;
                }
                updates.add(row);
            }
            if (!updates.isEmpty()) {
                Database.update(updates, AccessLevel.SYSTEM_MODE);
            }
            CommentTriageService.refreshReplyToDos(accountIds);
        } catch (AuraHandledException ex) {
            throw ex;
        } catch (Exception ex) {
            throw handled(errorPrefix + messageFor(ex));
        }
    }

    @TestVisible
    private static CommentRow toRow(Content_Comment__c comment) {
        CommentRow row = new CommentRow();
        row.recordId = comment.Id;
        row.author = comment.Author_Name__c;
        row.authorUrl = comment.Author_Url__c;
        row.text = comment.Comment_Text__c;
        row.publishedAt = comment.Published_At__c;
        row.likeCount = comment.Like_Count__c == null ? 0 : comment.Like_Count__c.intValue();
        row.replyCount = comment.Reply_Count__c == null ? 0 : comment.Reply_Count__c.intValue();
        row.category = comment.Category__c;
        row.status = comment.Status__c;
        row.needsReply = comment.Needs_Reply__c;
        row.isUnread = comment.Status__c == CommentTriageService.STATUS_NEW;
        row.isConverted = comment.Converted_To_Idea__c;
        row.isOwnerReply = comment.Is_Owner_Reply__c == true;
        row.isReply = comment.Parent_Comment__c != null;
        row.parentText = comment.Parent_Comment__r?.Comment_Text__c;
        row.postId = comment.Posted_Content__c;
        row.postTitle = String.isBlank(comment.Posted_Content__r.Title__c) ? comment.Posted_Content__r.Name : comment.Posted_Content__r.Title__c;
        String postUrl = comment.Posted_Content__r.Post_Url__c;
        row.replyUrl = String.isBlank(postUrl) || String.isBlank(comment.External_Comment_Id__c)
            ? postUrl
            : postUrl + (postUrl.contains('?') ? '&' : '?') + 'lc=' + EncodingUtil.urlEncode(comment.External_Comment_Id__c, 'UTF-8');
        return row;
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

    public class Inbox {
        @AuraEnabled public String filter;
        @AuraEnabled public Integer needsReplyCount = 0;
        @AuraEnabled public Integer unreadCount = 0;
        @AuraEnabled public Integer ideaCount = 0;
        @AuraEnabled public List<CommentRow> comments = new List<CommentRow>();
    }

    public class CommentRow {
        @AuraEnabled public Id recordId;
        @AuraEnabled public String author;
        @AuraEnabled public String authorUrl;
        @AuraEnabled public String text;
        @AuraEnabled public Datetime publishedAt;
        @AuraEnabled public Integer likeCount;
        @AuraEnabled public Integer replyCount;
        @AuraEnabled public String category;
        @AuraEnabled public String status;
        @AuraEnabled public Boolean needsReply;
        @AuraEnabled public Boolean isUnread;
        @AuraEnabled public Boolean isConverted;
        @AuraEnabled public Boolean isOwnerReply;
        @AuraEnabled public Boolean isReply;
        @AuraEnabled public String parentText;
        @AuraEnabled public Id postId;
        @AuraEnabled public String postTitle;
        @AuraEnabled public String replyUrl;
    }
}