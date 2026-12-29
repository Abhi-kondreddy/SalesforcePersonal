/**
 * Test data and a YouTube Data API mock for Content Studio tests.
 */
@isTest
public class ContentTestDataFactory {
    public static final String CHANNEL_ID = 'UCtestchannel';

    /**
     * Gives the running user Content Studio and Main app access during tests.
     */
    public static void grantAccess() {
        Id userId = UserInfo.getUserId();
        Set<Id> assigned = new Set<Id>();
        for (PermissionSetAssignment row : [SELECT PermissionSetId FROM PermissionSetAssignment WHERE AssigneeId = :userId]) {
            assigned.add(row.PermissionSetId);
        }
        List<PermissionSetAssignment> inserts = new List<PermissionSetAssignment>();
        for (PermissionSet accessSet : [SELECT Id FROM PermissionSet WHERE Name IN ('Content_Studio_User', 'Main_App_User')]) {
            if (!assigned.contains(accessSet.Id)) {
                inserts.add(new PermissionSetAssignment(AssigneeId = userId, PermissionSetId = accessSet.Id));
            }
        }
        if (!inserts.isEmpty()) {
            insert inserts;
        }
    }

    /**
     * Replaces the platform metadata with a known active YouTube row, so tests do not depend on org settings.
     */
    public static void useTestPlatform() {
        SocialPlatformConfig.cached = new Map<String, Social_Platform__mdt>{
            'YouTube' => new Social_Platform__mdt(
                DeveloperName = 'YouTube',
                MasterLabel = 'YouTube',
                Is_Active__c = true,
                Platform_Type__c = 'YouTube',
                Named_Credential__c = 'YouTube_Data',
                Account_External_Id__c = CHANNEL_ID,
                API_Version__c = 'v3',
                Provider_Class__c = 'YouTubeClient',
                Daily_Tracking_Days__c = 30,
                Weekly_Tracking_Days__c = 90,
                Sync_Comments__c = true,
                Comment_Sync_Days__c = 90,
                Batch_Size__c = 50,
                Max_Pages_Per_Run__c = 5,
                Sort_Order__c = 1
            )
        };
    }

    public static Social_Account__c createAccount(String syncMode) {
        Social_Account__c account = new Social_Account__c(
            Name = 'My Channel',
            Platform__c = 'YouTube',
            Sync_Mode__c = syncMode,
            Platform_Config__c = 'YouTube',
            External_Id__c = syncMode == 'API' ? CHANNEL_ID : null,
            Uploads_Playlist_Id__c = syncMode == 'API' ? 'UUtestchannel' : null,
            Is_Active__c = true,
            Followers_Goal__c = 1000,
            Posting_Goal_Per_Week__c = 2
        );
        Database.insert(account, AccessLevel.SYSTEM_MODE);
        return account;
    }

    public static Posted_Content__c createPost(Id accountId, String externalId, Integer daysAgo, String availability) {
        Posted_Content__c post = new Posted_Content__c(
            Name = 'Video ' + externalId,
            Title__c = 'Video ' + externalId,
            Social_Account__c = accountId,
            External_Post_Id__c = externalId,
            Published_At__c = System.now().addDays(-daysAgo),
            Post_Url__c = 'https://www.youtube.com/watch?v=' + externalId,
            Availability__c = availability,
            Tracking_Status__c = 'Daily',
            Views__c = 100,
            Likes__c = 10,
            Comments__c = 2
        );
        Database.insert(post, AccessLevel.SYSTEM_MODE);
        return post;
    }

    public static Content_Comment__c createComment(Id postId, String externalId, String text, Boolean isOwner) {
        Content_Comment__c comment = new Content_Comment__c(
            Posted_Content__c = postId,
            External_Comment_Id__c = externalId,
            Thread_Id__c = externalId,
            Author_Name__c = isOwner ? 'Me' : 'Viewer',
            Comment_Text__c = text,
            Published_At__c = System.now().addHours(-2),
            Is_Owner_Reply__c = isOwner,
            Status__c = 'New'
        );
        Database.insert(comment, AccessLevel.SYSTEM_MODE);
        return comment;
    }

    public static Social_Sync_Run__c createRun(Id accountId, String status) {
        Social_Sync_Run__c run = SocialSyncRunService.createRuns(new List<Id>{ accountId }, 'Manual')[0];
        run.Status__c = status;
        Database.update(run, AccessLevel.SYSTEM_MODE);
        return run;
    }

    public static Content_Idea__c createIdea(String name, String format) {
        Content_Idea__c idea = new Content_Idea__c(Name = name, Format__c = format, Stage__c = 'Idea');
        Database.insert(idea, AccessLevel.SYSTEM_MODE);
        return idea;
    }

    /**
     * Answers YouTube Data API calls by endpoint. Set the public fields to shape responses.
     */
    public class YouTubeMock implements HttpCalloutMock {
        public List<String> uploadIds = new List<String>{ 'VID1', 'VID2' };
        public List<String> statsIds = new List<String>{ 'VID1', 'VID2' };
        public Integer channelStatus = 200;
        public Boolean commentsDisabled = false;
        public Integer calls = 0;
        /** ISO 8601 duration per video Id; anything missing is PT45S. */
        public Map<String, String> durations = new Map<String, String>();
        public Set<String> liveIds = new Set<String>();
        /** Status for youtube.com/shorts/{id}; anything missing is 404. */
        public Map<String, Integer> shortsStatus = new Map<String, Integer>();
        public Integer shortsCalls = 0;

        public HttpResponse respond(HttpRequest request) {
            calls++;
            String endpoint = request.getEndpoint();
            HttpResponse response = new HttpResponse();
            response.setHeader('Content-Type', 'application/json');
            response.setStatusCode(200);
            if (endpoint.contains('youtube.com/shorts/')) {
                shortsCalls++;
                Integer status = shortsStatus.get(endpoint.substringAfterLast('/'));
                response.setStatusCode(status == null ? 404 : status);
                response.setBody('');
                return response;
            }
            if (endpoint.contains('/channels')) {
                if (channelStatus != 200) {
                    response.setStatusCode(channelStatus);
                    response.setBody('{"error":{"message":"API key not valid."}}');
                    return response;
                }
                response.setBody(
                    '{"items":[{"id":"' + CHANNEL_ID + '","snippet":{"title":"My Channel","customUrl":"@mychannel"},'
                    + '"statistics":{"subscriberCount":"1200","viewCount":"50000","videoCount":"2"},'
                    + '"contentDetails":{"relatedPlaylists":{"uploads":"UUtestchannel"}}}]}'
                );
            } else if (endpoint.contains('/playlistItems')) {
                List<String> items = new List<String>();
                for (String videoId : uploadIds) {
                    items.add(
                        '{"snippet":{"title":"Video ' + videoId + '","publishedAt":"2026-12-01T10:00:00Z","thumbnails":{"medium":{"url":"https://img/' + videoId + '.jpg"}}},'
                        + '"contentDetails":{"videoId":"' + videoId + '","videoPublishedAt":"2026-12-01T10:00:00Z"}}'
                    );
                }
                items.add('{"snippet":{"title":"Private video"},"contentDetails":{"videoId":"PRIVATE1"}}');
                response.setBody('{"items":[' + String.join(items, ',') + ']}');
            } else if (endpoint.contains('/videos')) {
                List<String> items = new List<String>();
                for (String videoId : statsIds) {
                    String duration = durations.containsKey(videoId) ? durations.get(videoId) : 'PT45S';
                    String live = liveIds.contains(videoId) ? ',"liveStreamingDetails":{"actualStartTime":"2026-12-01T10:00:00Z"}' : '';
                    items.add(
                        '{"id":"' + videoId + '","snippet":{"title":"Video ' + videoId + '"},'
                        + '"statistics":{"viewCount":"500","likeCount":"40","commentCount":"3"},'
                        + '"contentDetails":{"duration":"' + duration + '"}' + live + '}'
                    );
                }
                response.setBody('{"items":[' + String.join(items, ',') + ']}');
            } else if (endpoint.contains('/commentThreads')) {
                if (commentsDisabled) {
                    response.setStatusCode(403);
                    response.setBody('{"error":{"message":"disabled","errors":[{"reason":"commentsDisabled"}]}}');
                    return response;
                }
                response.setBody(
                    '{"items":[{"id":"T1","snippet":{"totalReplyCount":1,"topLevelComment":{"id":"C1","snippet":{'
                    + '"authorDisplayName":"Viewer","authorChannelId":{"value":"UCviewer"},"textOriginal":"How did you film this?",'
                    + '"publishedAt":"2026-12-20T10:00:00Z","likeCount":2}}},'
                    + '"replies":{"comments":[{"id":"C1.R1","snippet":{"authorDisplayName":"Me","authorChannelId":{"value":"' + CHANNEL_ID + '"},'
                    + '"textOriginal":"With a gimbal!","publishedAt":"2026-12-20T12:00:00Z","likeCount":0}}]}},'
                    + '{"id":"T2","snippet":{"totalReplyCount":0,"topLevelComment":{"id":"C2","snippet":{'
                    + '"authorDisplayName":"Fan","authorChannelId":{"value":"UCfan"},"textOriginal":"Can you make a video on Bali?",'
                    + '"publishedAt":"2026-12-21T10:00:00Z","likeCount":5}}}}]}'
                );
            } else {
                response.setStatusCode(404);
                response.setBody('{}');
            }
            return response;
        }
    }
}