/**
 * Decides which synced comments still need a reply and keeps one running reply to-do per account.
 * Replies are written on the platform. A comment counts as answered once the sync finds a later owner reply
 * in the same thread.
 */
public without sharing class CommentTriageService {
    public static final String STATUS_NEW = 'New';
    public static final String STATUS_REVIEWED = 'Reviewed';
    public static final String STATUS_REPLIED = 'Replied';
    public static final String STATUS_IGNORED = 'Ignored';
    public static final String REPLY_KEY_PREFIX = 'REPLY-';

    private static final List<String> SPAM_WORDS = new List<String>{
        'subscribe to my', 'check my channel', 'sub4sub', 'whatsapp', 'telegram', 'crypto', 'bitcoin', 'giveaway', 'dm me', 'onlyfans'
    };
    private static final List<String> IDEA_WORDS = new List<String>{
        'make a video', 'next video', 'can you do', 'could you do', 'please do', 'you should', 'video on', 'video about', 'part 2', 'suggest'
    };
    private static final List<String> QUESTION_WORDS = new List<String>{
        'how ', 'what ', 'where ', 'when ', 'which ', 'why ', 'who ', 'can you', 'could you', 'do you', 'is it', 'are you', 'cost', 'price'
    };
    private static final List<String> PRAISE_WORDS = new List<String>{
        'love', 'great', 'awesome', 'amazing', 'beautiful', 'thank', 'nice', 'best', 'wonderful', 'excellent', 'superb', 'helpful'
    };
    private static final List<String> CRITICISM_WORDS = new List<String>{
        'bad', 'boring', 'worst', 'hate', 'too long', 'audio', 'dislike', 'misleading', 'clickbait', 'wrong', 'poor'
    };

    /**
     * @param text Comment text.
     * @return Question, Idea, Praise, Criticism, Spam, or Other.
     */
    public static String categorize(String text) {
        if (String.isBlank(text)) {
            return 'Other';
        }
        String value = ' ' + text.toLowerCase().normalizeSpace() + ' ';
        if (containsAny(value, SPAM_WORDS) || value.countMatches('http') > 1) {
            return 'Spam';
        }
        if (containsAny(value, IDEA_WORDS)) {
            return 'Idea';
        }
        if (value.contains('?') || containsAny(value, QUESTION_WORDS)) {
            return 'Question';
        }
        if (containsAny(value, CRITICISM_WORDS)) {
            return 'Criticism';
        }
        if (containsAny(value, PRAISE_WORDS)) {
            return 'Praise';
        }
        return 'Other';
    }

    /**
     * Recalculates category, owner-reply, and needs-reply flags for every comment on the given posts. Comments on
     * posts that are no longer on the platform never need a reply.
     *
     * @param postIds Posts whose comments changed.
     */
    public static void triage(Set<Id> postIds) {
        if (postIds == null || postIds.isEmpty()) {
            return;
        }
        List<Content_Comment__c> comments = [
            SELECT
                Id, Thread_Id__c, Is_Owner_Reply__c, Comment_Text__c, Category__c, Status__c, Needs_Reply__c,
                Has_Owner_Reply__c, Published_At__c, Posted_Content__r.Availability__c
            FROM Content_Comment__c
            WHERE Posted_Content__c IN :postIds
            WITH SYSTEM_MODE
        ];
        Map<String, Datetime> latestOwnerReplyByThread = new Map<String, Datetime>();
        for (Content_Comment__c comment : comments) {
            if (comment.Is_Owner_Reply__c && String.isNotBlank(comment.Thread_Id__c)) {
                Datetime current = latestOwnerReplyByThread.get(comment.Thread_Id__c);
                Datetime published = comment.Published_At__c == null ? Datetime.newInstance(0) : comment.Published_At__c;
                if (current == null || published > current) {
                    latestOwnerReplyByThread.put(comment.Thread_Id__c, published);
                }
            }
        }
        List<Content_Comment__c> updates = new List<Content_Comment__c>();
        for (Content_Comment__c comment : comments) {
            Content_Comment__c next = evaluate(comment, latestOwnerReplyByThread.get(comment.Thread_Id__c));
            if (next != null) {
                updates.add(next);
            }
        }
        if (!updates.isEmpty()) {
            Database.update(updates, AccessLevel.SYSTEM_MODE);
        }
    }

    /**
     * @param comment Comment to check.
     * @param latestOwnerReply Latest owner reply in the same thread, or null.
     * @return Changed fields, or null when nothing changed.
     */
    @TestVisible
    private static Content_Comment__c evaluate(Content_Comment__c comment, Datetime latestOwnerReply) {
        String category = String.isBlank(comment.Category__c) ? categorize(comment.Comment_Text__c) : comment.Category__c;
        String status = String.isBlank(comment.Status__c) ? STATUS_NEW : comment.Status__c;
        Boolean hasOwnerReply = false;
        Boolean needsReply = false;
        if (comment.Is_Owner_Reply__c) {
            if (status == STATUS_NEW) {
                status = STATUS_REVIEWED;
            }
        } else {
            hasOwnerReply = latestOwnerReply != null && (comment.Published_At__c == null || latestOwnerReply > comment.Published_At__c);
            if (hasOwnerReply && status != STATUS_IGNORED) {
                status = STATUS_REPLIED;
            }
            needsReply = !hasOwnerReply && category != 'Spam' && status != STATUS_IGNORED && status != STATUS_REPLIED
                && comment.Posted_Content__r?.Availability__c != 'Absent';
        }
        if (category == comment.Category__c && status == comment.Status__c && hasOwnerReply == comment.Has_Owner_Reply__c
            && needsReply == comment.Needs_Reply__c) {
            return null;
        }
        return new Content_Comment__c(
            Id = comment.Id,
            Category__c = category,
            Status__c = status,
            Has_Owner_Reply__c = hasOwnerReply,
            Needs_Reply__c = needsReply
        );
    }

    /**
     * Keeps one to-do per account that counts the comments waiting for a reply. It is completed when nothing is
     * waiting and reopened on the priority list when new comments arrive.
     *
     * @param accountIds Accounts to refresh.
     */
    public static void refreshReplyToDos(Set<Id> accountIds) {
        if (accountIds == null) {
            return;
        }
        accountIds = accountIds.clone();
        accountIds.remove(null);
        if (accountIds.isEmpty()) {
            return;
        }
        Map<Id, Integer> waiting = new Map<Id, Integer>();
        Map<Id, Integer> unread = new Map<Id, Integer>();
        for (AggregateResult row : [
            SELECT Posted_Content__r.Social_Account__c accountId, Status__c status, COUNT(Id) total
            FROM Content_Comment__c
            WHERE Posted_Content__r.Social_Account__c IN :accountIds AND Needs_Reply__c = TRUE
            WITH SYSTEM_MODE
            GROUP BY Posted_Content__r.Social_Account__c, Status__c
        ]) {
            Id accountId = (Id) row.get('accountId');
            Integer total = (Integer) row.get('total');
            waiting.put(accountId, (waiting.containsKey(accountId) ? waiting.get(accountId) : 0) + total);
            if ((String) row.get('status') == STATUS_NEW) {
                unread.put(accountId, (unread.containsKey(accountId) ? unread.get(accountId) : 0) + total);
            }
        }
        Map<String, To_Do__c> existing = new Map<String, To_Do__c>();
        Set<String> keys = new Set<String>();
        for (Id accountId : accountIds) {
            keys.add(replyKey(accountId));
        }
        for (To_Do__c row : [
            SELECT Id, Name, Status__c, Is_Priority__c, Priority_Since__c, Completed_Date__c, Content_Task_Key__c
            FROM To_Do__c
            WHERE Content_Task_Key__c IN :keys
            WITH SYSTEM_MODE
        ]) {
            existing.put(row.Content_Task_Key__c, row);
        }
        Map<Id, Social_Account__c> accounts = new Map<Id, Social_Account__c>([
            SELECT Id, Name, Platform__c FROM Social_Account__c WHERE Id IN :accountIds WITH SYSTEM_MODE
        ]);
        List<To_Do__c> inserts = new List<To_Do__c>();
        List<To_Do__c> updates = new List<To_Do__c>();
        for (Id accountId : accountIds) {
            Social_Account__c account = accounts.get(accountId);
            if (account == null) {
                continue;
            }
            Integer waitingCount = waiting.containsKey(accountId) ? waiting.get(accountId) : 0;
            Integer unreadCount = unread.containsKey(accountId) ? unread.get(accountId) : 0;
            To_Do__c current = existing.get(replyKey(accountId));
            if (waitingCount == 0) {
                if (current != null && !ToDoConstants.CLOSED_STATUSES.contains(current.Status__c)) {
                    updates.add(new To_Do__c(Id = current.Id, Status__c = ToDoConstants.STATUS_COMPLETED, Completed_Date__c = Date.today()));
                }
                continue;
            }
            String title = replyTitle(account, waitingCount, unreadCount);
            String description = waitingCount + ' comment(s) are waiting for your reply on ' + account.Name
                + '. Reply on the platform; the next sync clears them.';
            if (current == null) {
                To_Do__c row = new To_Do__c(
                    Name = title,
                    Description__c = description,
                    Type__c = ToDoConstants.TYPE_CONTENT,
                    Sub_Type__c = ToDoConstants.SUBTYPE_REPLY,
                    Source__c = ToDoConstants.SOURCE_CONTENT_COMMENT,
                    Status__c = ToDoConstants.STATUS_NEW,
                    Priority_Level__c = 'Medium',
                    Due_Date__c = Date.today(),
                    Content_Task_Key__c = replyKey(accountId)
                );
                ToDoController.applyPriority(row, Date.today());
                inserts.add(row);
            } else {
                To_Do__c row = new To_Do__c(Id = current.Id, Name = title, Description__c = description);
                if (ToDoConstants.CLOSED_STATUSES.contains(current.Status__c)) {
                    row.Status__c = ToDoConstants.STATUS_NEW;
                    row.Completed_Date__c = null;
                    row.Due_Date__c = Date.today();
                    row.Priority_Since__c = null;
                    ToDoController.applyPriority(row, Date.today());
                } else if (current.Name == title) {
                    continue;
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
    }

    public static String replyKey(Id accountId) {
        return REPLY_KEY_PREFIX + accountId;
    }

    private static String replyTitle(Social_Account__c account, Integer waitingCount, Integer unreadCount) {
        String platform = String.isBlank(account.Platform__c) ? '' : account.Platform__c + ' ';
        String title = 'Reply to ' + waitingCount + ' ' + platform + (waitingCount == 1 ? 'comment' : 'comments');
        if (unreadCount > 0) {
            title += ' (' + unreadCount + ' unread)';
        }
        return title.left(80);
    }

    private static Boolean containsAny(String value, List<String> words) {
        for (String word : words) {
            if (value.contains(word)) {
                return true;
            }
        }
        return false;
    }
}