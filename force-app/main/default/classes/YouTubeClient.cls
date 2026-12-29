/**
 * YouTube Data API v3 client. Uses an API key held by the Named Credential, so it only reads public data.
 * Quota: each list call costs 1 unit.
 */
public with sharing class YouTubeClient implements SocialPlatformClient {
    private static final Integer MAX_COMMENT_PAGES = 3;
    private static final Set<String> HIDDEN_TITLES = new Set<String>{ 'Private video', 'Deleted video' };
    private static final Integer SHORT_MAX_SECONDS = 180;
    private static final Integer LEGACY_SHORT_MAX_SECONDS = 60;
    private static final String SHORTS_URL = 'https://www.youtube.com/shorts/';

    public SocialSyncModels.AccountStats getAccountStats(SocialSyncModels.ClientContext context) {
        if (String.isBlank(context.accountExternalId)) {
            throw new SocialSyncModels.SyncException('Add the YouTube channel Id to the Social Account or the platform metadata.');
        }
        Map<String, Object> body = get(context, '/youtube/v3/channels?part=snippet,statistics,contentDetails&id=' + enc(context.accountExternalId));
        List<Object> items = asList(body.get('items'));
        if (items.isEmpty()) {
            throw new SocialSyncModels.SyncException('YouTube did not find channel ' + context.accountExternalId + '.');
        }
        Map<String, Object> channel = asMap(items[0]);
        Map<String, Object> snippet = asMap(channel.get('snippet'));
        Map<String, Object> statistics = asMap(channel.get('statistics'));
        Map<String, Object> related = asMap(asMap(channel.get('contentDetails')).get('relatedPlaylists'));

        SocialSyncModels.AccountStats stats = new SocialSyncModels.AccountStats();
        stats.title = str(snippet.get('title'));
        stats.handle = str(snippet.get('customUrl'));
        stats.profileUrl = 'https://www.youtube.com/channel/' + context.accountExternalId;
        stats.uploadsPlaylistId = str(related.get('uploads'));
        stats.followers = num(statistics.get('subscriberCount'));
        stats.totalViews = num(statistics.get('viewCount'));
        stats.totalPosts = num(statistics.get('videoCount'));
        return stats;
    }

    public SocialSyncModels.PostPage getPostPage(SocialSyncModels.ClientContext context, String pageToken) {
        if (String.isBlank(context.uploadsPlaylistId)) {
            throw new SocialSyncModels.SyncException('The channel uploads playlist is not known yet.');
        }
        String path = '/youtube/v3/playlistItems?part=snippet,contentDetails&maxResults=50&playlistId=' + enc(context.uploadsPlaylistId);
        if (String.isNotBlank(pageToken)) {
            path += '&pageToken=' + enc(pageToken);
        }
        Map<String, Object> body = get(context, path);
        SocialSyncModels.PostPage page = new SocialSyncModels.PostPage();
        page.nextPageToken = str(body.get('nextPageToken'));
        for (Object item : asList(body.get('items'))) {
            Map<String, Object> row = asMap(item);
            Map<String, Object> snippet = asMap(row.get('snippet'));
            Map<String, Object> details = asMap(row.get('contentDetails'));
            String videoId = str(details.get('videoId'));
            String title = str(snippet.get('title'));
            if (String.isBlank(videoId) || HIDDEN_TITLES.contains(title)) {
                continue;
            }
            SocialSyncModels.PostSummary post = new SocialSyncModels.PostSummary();
            post.externalId = videoId;
            post.title = title;
            post.url = 'https://www.youtube.com/watch?v=' + videoId;
            post.thumbnailUrl = thumbnail(asMap(snippet.get('thumbnails')));
            String published = str(details.get('videoPublishedAt'));
            post.publishedAt = parseDatetime(String.isBlank(published) ? str(snippet.get('publishedAt')) : published);
            page.posts.add(post);
        }
        return page;
    }

    public List<SocialSyncModels.PostStats> getPostStats(SocialSyncModels.ClientContext context, List<String> postIds) {
        List<SocialSyncModels.PostStats> results = new List<SocialSyncModels.PostStats>();
        if (postIds == null || postIds.isEmpty()) {
            return results;
        }
        Map<String, Object> body = get(
            context,
            '/youtube/v3/videos?part=snippet,statistics,contentDetails,liveStreamingDetails&maxResults=50&id=' + enc(String.join(postIds, ','))
        );
        for (Object item : asList(body.get('items'))) {
            Map<String, Object> row = asMap(item);
            Map<String, Object> statistics = asMap(row.get('statistics'));
            SocialSyncModels.PostStats stats = new SocialSyncModels.PostStats();
            stats.externalId = str(row.get('id'));
            stats.title = str(asMap(row.get('snippet')).get('title'));
            stats.views = num(statistics.get('viewCount'));
            stats.likes = num(statistics.get('likeCount'));
            stats.comments = num(statistics.get('commentCount'));
            stats.durationSeconds = parseDuration(str(asMap(row.get('contentDetails')).get('duration')));
            stats.contentType = contentType(stats, row.containsKey('liveStreamingDetails'), context.classifiedPostIds);
            results.add(stats);
        }
        return results;
    }

    /**
     * The Data API has no Shorts flag, so short uploads are checked against the Shorts URL once: YouTube serves a
     * Short there and redirects anything else to the watch page.
     *
     * @return Live, Short, or Video; null when the stored value should stay.
     */
    private static String contentType(SocialSyncModels.PostStats stats, Boolean isLive, Set<String> classified) {
        if (isLive) {
            return 'Live';
        }
        if ((classified != null && classified.contains(stats.externalId)) || stats.durationSeconds == null) {
            return null;
        }
        if (stats.durationSeconds > SHORT_MAX_SECONDS) {
            return 'Video';
        }
        Integer status = shortsPageStatus(stats.externalId);
        if (status == 200) {
            return 'Short';
        }
        if (status != null && status >= 300 && status < 400) {
            return 'Video';
        }
        return stats.durationSeconds <= LEGACY_SHORT_MAX_SECONDS ? 'Short' : 'Video';
    }

    private static Integer shortsPageStatus(String videoId) {
        try {
            HttpRequest request = new HttpRequest();
            request.setEndpoint(SHORTS_URL + enc(videoId));
            request.setMethod('HEAD');
            request.setTimeout(5000);
            return new Http().send(request).getStatusCode();
        } catch (Exception ex) {
            return null;
        }
    }

    public List<SocialSyncModels.CommentData> getComments(SocialSyncModels.ClientContext context, String postId, Datetime since) {
        List<SocialSyncModels.CommentData> results = new List<SocialSyncModels.CommentData>();
        String pageToken;
        for (Integer page = 0; page < MAX_COMMENT_PAGES; page++) {
            String path = '/youtube/v3/commentThreads?part=snippet,replies&order=time&maxResults=100&textFormat=plainText&videoId=' + enc(postId);
            if (String.isNotBlank(pageToken)) {
                path += '&pageToken=' + enc(pageToken);
            }
            Map<String, Object> body;
            try {
                body = get(context, path);
            } catch (CommentsDisabledException ex) {
                return results;
            }
            Datetime oldest = readThreads(asList(body.get('items')), results);
            pageToken = str(body.get('nextPageToken'));
            if (String.isBlank(pageToken) || (since != null && oldest != null && oldest < since)) {
                break;
            }
        }
        return results;
    }

    public List<SocialSyncModels.CommentData> getThreads(SocialSyncModels.ClientContext context, List<String> threadIds) {
        List<SocialSyncModels.CommentData> results = new List<SocialSyncModels.CommentData>();
        if (threadIds == null || threadIds.isEmpty()) {
            return results;
        }
        Map<String, Object> body;
        try {
            body = get(context, '/youtube/v3/commentThreads?part=snippet,replies&maxResults=100&textFormat=plainText&id=' + enc(String.join(threadIds, ',')));
        } catch (CommentsDisabledException ex) {
            return results;
        }
        readThreads(asList(body.get('items')), results);
        return results;
    }

    private Datetime readThreads(List<Object> threads, List<SocialSyncModels.CommentData> results) {
        Datetime oldest;
        for (Object item : threads) {
            Map<String, Object> thread = asMap(item);
            Map<String, Object> threadSnippet = asMap(thread.get('snippet'));
            Map<String, Object> top = asMap(threadSnippet.get('topLevelComment'));
            String threadId = str(thread.get('id'));
            SocialSyncModels.CommentData topComment = toComment(top, threadId, null);
            topComment.replyCount = num(threadSnippet.get('totalReplyCount'));
            results.add(topComment);
            if (topComment.publishedAt != null && (oldest == null || topComment.publishedAt < oldest)) {
                oldest = topComment.publishedAt;
            }
            for (Object reply : asList(asMap(thread.get('replies')).get('comments'))) {
                results.add(toComment(asMap(reply), threadId, topComment.externalId));
            }
        }
        return oldest;
    }

    private SocialSyncModels.CommentData toComment(Map<String, Object> source, String threadId, String parentId) {
        Map<String, Object> snippet = asMap(source.get('snippet'));
        SocialSyncModels.CommentData comment = new SocialSyncModels.CommentData();
        comment.externalId = str(source.get('id'));
        comment.threadId = threadId;
        comment.parentId = parentId;
        comment.authorName = str(snippet.get('authorDisplayName'));
        comment.authorChannelId = str(asMap(snippet.get('authorChannelId')).get('value'));
        comment.authorUrl = str(snippet.get('authorChannelUrl'));
        String text = str(snippet.get('textOriginal'));
        comment.text = String.isBlank(text) ? str(snippet.get('textDisplay')) : text;
        comment.publishedAt = parseDatetime(str(snippet.get('publishedAt')));
        comment.likeCount = num(snippet.get('likeCount'));
        comment.replyCount = 0;
        return comment;
    }

    private Map<String, Object> get(SocialSyncModels.ClientContext context, String path) {
        if (String.isBlank(context.namedCredential)) {
            throw new SocialSyncModels.SyncException('The platform metadata has no Named Credential.');
        }
        HttpRequest request = new HttpRequest();
        request.setEndpoint('callout:' + context.namedCredential + path);
        request.setMethod('GET');
        request.setTimeout(20000);
        HttpResponse response = new Http().send(request);
        Integer status = response.getStatusCode();
        String body = response.getBody();
        if (status == 200) {
            return String.isBlank(body) ? new Map<String, Object>() : (Map<String, Object>) JSON.deserializeUntyped(body);
        }
        String message = errorMessage(body);
        if (status == 403 && message != null && message.containsIgnoreCase('disabled comments')) {
            throw new CommentsDisabledException(message);
        }
        throw new SocialSyncModels.SyncException('YouTube returned ' + status + ': ' + (message == null ? response.getStatus() : message));
    }

    private static String errorMessage(String body) {
        if (String.isBlank(body)) {
            return null;
        }
        try {
            Map<String, Object> parsed = (Map<String, Object>) JSON.deserializeUntyped(body);
            Map<String, Object> error = asMap(parsed.get('error'));
            for (Object detail : asList(error.get('errors'))) {
                if (str(asMap(detail).get('reason')) == 'commentsDisabled') {
                    return 'The video has disabled comments.';
                }
            }
            return str(error.get('message'));
        } catch (Exception ex) {
            return body.left(200);
        }
    }

    private static String thumbnail(Map<String, Object> thumbnails) {
        for (String size : new List<String>{ 'medium', 'high', 'default' }) {
            String url = str(asMap(thumbnails.get(size)).get('url'));
            if (String.isNotBlank(url)) {
                return url;
            }
        }
        return null;
    }

    /**
     * @param value ISO 8601 duration such as PT1H2M3S or P1DT2H.
     * @return Total seconds, or null.
     */
    @TestVisible
    private static Decimal parseDuration(String value) {
        if (String.isBlank(value)) {
            return null;
        }
        Matcher matcher = Pattern.compile('P(?:(\\d+)D)?(?:T(?:(\\d+)H)?(?:(\\d+)M)?(?:(\\d+)S)?)?').matcher(value);
        if (!matcher.matches()) {
            return null;
        }
        Decimal total = 0;
        List<Integer> multipliers = new List<Integer>{ 86400, 3600, 60, 1 };
        for (Integer index = 0; index < 4; index++) {
            String part = matcher.group(index + 1);
            if (part != null) {
                total += Decimal.valueOf(part) * multipliers[index];
            }
        }
        return total;
    }

    @TestVisible
    private static Datetime parseDatetime(String value) {
        if (String.isBlank(value)) {
            return null;
        }
        try {
            return (Datetime) JSON.deserialize('"' + value + '"', Datetime.class);
        } catch (Exception ex) {
            return null;
        }
    }

    private static String enc(String value) {
        return EncodingUtil.urlEncode(value, 'UTF-8');
    }

    private static Map<String, Object> asMap(Object value) {
        return value instanceof Map<String, Object> ? (Map<String, Object>) value : new Map<String, Object>();
    }

    private static List<Object> asList(Object value) {
        return value instanceof List<Object> ? (List<Object>) value : new List<Object>();
    }

    private static String str(Object value) {
        return value == null ? null : String.valueOf(value);
    }

    private static Decimal num(Object value) {
        if (value == null) {
            return null;
        }
        try {
            return Decimal.valueOf(String.valueOf(value));
        } catch (Exception ex) {
            return null;
        }
    }

    private class CommentsDisabledException extends Exception {
    }
}