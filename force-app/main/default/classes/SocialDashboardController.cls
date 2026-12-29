/**
 * Feeds the Content Studio social dashboard: one block per active channel with growth, platform-specific
 * metrics, content-type breakdown, recent posts, goals, and comments, plus totals across channels.
 */
public with sharing class SocialDashboardController {
    private static final Integer TREND_DAYS = 90;
    private static final Integer RECENT_POST_LIMIT = 10;
    private static final Integer CADENCE_SAMPLE = 10;
    private static final String FORMAT_NUMBER = 'number';
    private static final String FORMAT_PERCENT = 'percent';
    private static final String FORMAT_SECONDS = 'seconds';
    private static final String FORMAT_MINUTES = 'minutes';

    @AuraEnabled
    public static Dashboard getDashboard() {
        try {
            Dashboard dashboard = new Dashboard();
            Date today = Date.today();
            Date weekStart = WeeklySnapshotService.weekStartFor(today);
            Datetime weekStartTime = Datetime.newInstance(weekStart, Time.newInstance(0, 0, 0, 0));
            Datetime last30Time = Datetime.newInstance(today.addDays(-29), Time.newInstance(0, 0, 0, 0));

            Map<Id, Channel> channels = new Map<Id, Channel>();
            for (Social_Account__c account : [
                SELECT
                    Id, Name, Platform__c, Sync_Mode__c, Current_Followers__c, Current_Total_Views__c, Followers_Goal__c,
                    Posting_Goal_Per_Week__c, Last_Synced__c, Last_Sync_Status__c, Handle__c, Profile_Url__c
                FROM Social_Account__c
                WHERE Is_Active__c = TRUE
                WITH SYSTEM_MODE
                ORDER BY Name
            ]) {
                Channel channel = new Channel();
                channel.recordId = account.Id;
                channel.name = account.Name;
                channel.platform = account.Platform__c;
                channel.handle = account.Handle__c;
                channel.profileUrl = account.Profile_Url__c;
                channel.isManual = account.Sync_Mode__c != 'API';
                channel.followers = account.Current_Followers__c;
                channel.totalViews = account.Current_Total_Views__c;
                channel.followersGoal = account.Followers_Goal__c;
                channel.postingGoal = account.Posting_Goal_Per_Week__c;
                channel.lastSynced = account.Last_Synced__c;
                channel.lastSyncStatus = account.Last_Sync_Status__c;
                if (channel.followersGoal != null && channel.followersGoal > 0 && channel.followers != null) {
                    channel.goalPercent = Math.min(100, (channel.followers / channel.followersGoal * 100).intValue());
                }
                channels.put(account.Id, channel);
                dashboard.channels.add(channel);
            }
            if (channels.isEmpty()) {
                return dashboard;
            }

            collectTrend(channels, today);
            collectPosts(channels, today, weekStartTime, last30Time);
            collectComments(channels);
            collectMilestones(channels);

            for (Channel channel : channels.values()) {
                channel.metrics = platformMetrics(channel);
                dashboard.followers += value(channel.followers);
                dashboard.totalViews += value(channel.totalViews);
                dashboard.livePosts += channel.livePosts;
                dashboard.postsLast30 += channel.postsLast30;
                dashboard.waitingComments += channel.waitingComments;
                dashboard.unreadComments += channel.unreadComments;
                dashboard.engagements += channel.engagements;
                dashboard.postViews += channel.postViews;
            }
            dashboard.engagementRate = rate(dashboard.engagements, dashboard.postViews);
            return dashboard;
        } catch (Exception ex) {
            throw handled('Unable to load the dashboard: ' + messageFor(ex));
        }
    }

    private static void collectTrend(Map<Id, Channel> channels, Date today) {
        Set<Id> accountIds = channels.keySet();
        Date trendStart = today.addDays(-TREND_DAYS);
        Date last30 = today.addDays(-29);
        for (Account_Snapshot__c snapshot : [
            SELECT
                Social_Account__c, Snapshot_Date__c, Followers__c, Total_Views__c, Views_Delta__c, Followers_Delta__c,
                Reach__c, Impressions__c, Profile_Views__c, Website_Clicks__c
            FROM Account_Snapshot__c
            WHERE Social_Account__c IN :accountIds AND Snapshot_Date__c >= :trendStart
            WITH SYSTEM_MODE
            ORDER BY Snapshot_Date__c ASC
        ]) {
            Channel channel = channels.get(snapshot.Social_Account__c);
            TrendPoint point = new TrendPoint();
            point.snapshotDate = snapshot.Snapshot_Date__c;
            point.followers = snapshot.Followers__c;
            point.totalViews = snapshot.Total_Views__c;
            point.viewsDelta = snapshot.Views_Delta__c;
            point.followersDelta = snapshot.Followers_Delta__c;
            channel.trend.add(point);
            if (snapshot.Snapshot_Date__c >= last30) {
                channel.reach30 = add(channel.reach30, snapshot.Reach__c);
                channel.impressions30 = add(channel.impressions30, snapshot.Impressions__c);
                channel.profileViews30 = add(channel.profileViews30, snapshot.Profile_Views__c);
                channel.websiteClicks30 = add(channel.websiteClicks30, snapshot.Website_Clicks__c);
            }
        }
        for (Channel channel : channels.values()) {
            if (channel.trend.isEmpty()) {
                continue;
            }
            channel.historyStart = channel.trend[0].snapshotDate;
            channel.historyDays = channel.historyStart.daysBetween(today);
            channel.followersDelta7 = growthSince(channel.trend, channel.followers, today.addDays(-7), true);
            channel.followersDelta30 = growthSince(channel.trend, channel.followers, today.addDays(-30), true);
            channel.viewsDelta7 = growthSince(channel.trend, channel.totalViews, today.addDays(-7), false);
            channel.viewsDelta30 = growthSince(channel.trend, channel.totalViews, today.addDays(-30), false);
        }
    }

    private static void collectPosts(Map<Id, Channel> channels, Date today, Datetime weekStartTime, Datetime last30Time) {
        Set<Id> accountIds = channels.keySet();
        Map<Id, Map<String, TypeRow>> typesByChannel = new Map<Id, Map<String, TypeRow>>();
        Map<Id, List<Datetime>> publishTimes = new Map<Id, List<Datetime>>();
        Map<Id, Decimal> durationSums = new Map<Id, Decimal>();
        Map<Id, Integer> durationCounts = new Map<Id, Integer>();
        Map<Id, Decimal[]> checkpointSums = new Map<Id, Decimal[]>();
        Map<Id, Integer[]> checkpointCounts = new Map<Id, Integer[]>();

        for (Posted_Content__c post : [
            SELECT
                Id, Social_Account__c, Title__c, Post_Url__c, Content_Type__c, Availability__c, Published_At__c,
                Duration_Seconds__c, Views__c, Likes__c, Comments__c, Shares__c, Saves__c, Reach__c,
                Watch_Time_Minutes__c, Avg_View_Duration_Sec__c, CTR__c, Views_24h__c, Views_7d__c, Views_30d__c
            FROM Posted_Content__c
            WHERE Social_Account__c IN :accountIds
            WITH SYSTEM_MODE
            ORDER BY Published_At__c DESC NULLS LAST
        ]) {
            Channel channel = channels.get(post.Social_Account__c);
            if (post.Availability__c != 'Live') {
                channel.absentPosts++;
                continue;
            }
            channel.livePosts++;
            Decimal views = value(post.Views__c);
            Decimal engagements = value(post.Likes__c) + value(post.Comments__c) + value(post.Shares__c) + value(post.Saves__c);
            channel.postViews += views;
            channel.likes += value(post.Likes__c);
            channel.comments += value(post.Comments__c);
            channel.shares = add(channel.shares, post.Shares__c);
            channel.saves = add(channel.saves, post.Saves__c);
            channel.postReach = add(channel.postReach, post.Reach__c);
            channel.watchMinutes = add(channel.watchMinutes, post.Watch_Time_Minutes__c);
            channel.engagements += engagements;
            if (post.Avg_View_Duration_Sec__c != null) {
                channel.avgViewDurationSum += post.Avg_View_Duration_Sec__c;
                channel.avgViewDurationCount++;
            }
            if (post.CTR__c != null) {
                channel.ctrSum += post.CTR__c;
                channel.ctrCount++;
            }
            if (post.Duration_Seconds__c != null && post.Duration_Seconds__c > 0) {
                durationSums.put(channel.recordId, value(durationSums.get(channel.recordId)) + post.Duration_Seconds__c);
                durationCounts.put(channel.recordId, (durationCounts.containsKey(channel.recordId) ? durationCounts.get(channel.recordId) : 0) + 1);
            }
            Decimal[] sums = checkpointSums.containsKey(channel.recordId) ? checkpointSums.get(channel.recordId) : new Decimal[]{ 0, 0, 0 };
            Integer[] counts = checkpointCounts.containsKey(channel.recordId) ? checkpointCounts.get(channel.recordId) : new Integer[]{ 0, 0, 0 };
            Decimal[] marks = new Decimal[]{ post.Views_24h__c, post.Views_7d__c, post.Views_30d__c };
            for (Integer i = 0; i < 3; i++) {
                if (marks[i] != null) {
                    sums[i] += marks[i];
                    counts[i]++;
                }
            }
            checkpointSums.put(channel.recordId, sums);
            checkpointCounts.put(channel.recordId, counts);

            if (post.Published_At__c != null) {
                if (channel.lastPostAt == null) {
                    channel.lastPostAt = post.Published_At__c;
                    channel.daysSinceLastPost = post.Published_At__c.date().daysBetween(today);
                }
                if (post.Published_At__c >= weekStartTime) {
                    channel.postsThisWeek++;
                }
                if (post.Published_At__c >= last30Time) {
                    channel.postsLast30++;
                }
                if (!publishTimes.containsKey(channel.recordId)) {
                    publishTimes.put(channel.recordId, new List<Datetime>());
                }
                publishTimes.get(channel.recordId).add(post.Published_At__c);
            }

            String typeLabel = String.isBlank(post.Content_Type__c) ? 'Other' : post.Content_Type__c;
            if (!typesByChannel.containsKey(channel.recordId)) {
                typesByChannel.put(channel.recordId, new Map<String, TypeRow>());
            }
            Map<String, TypeRow> types = typesByChannel.get(channel.recordId);
            if (!types.containsKey(typeLabel)) {
                TypeRow row = new TypeRow();
                row.label = typeLabel;
                types.put(typeLabel, row);
            }
            TypeRow typeRow = types.get(typeLabel);
            typeRow.posts++;
            typeRow.views += views;
            typeRow.engagements += engagements;

            PostRow row = toPostRow(post, today, views, engagements);
            if (channel.recentPosts.size() < RECENT_POST_LIMIT) {
                channel.recentPosts.add(row);
            }
            if (channel.bestPost == null || views > value(channel.bestPost.views)) {
                channel.bestPost = row;
            }
            if (views > 0 && (channel.mostEngagingPost == null || row.engagementRate > channel.mostEngagingPost.engagementRate)) {
                channel.mostEngagingPost = row;
            }
        }

        for (Channel channel : channels.values()) {
            Id key = channel.recordId;
            channel.engagementRate = rate(channel.engagements, channel.postViews);
            if (channel.livePosts > 0) {
                channel.avgViewsPerPost = (channel.postViews / channel.livePosts).setScale(0, RoundingMode.HALF_UP);
            }
            if (durationCounts.containsKey(key)) {
                channel.avgDurationSec = (durationSums.get(key) / durationCounts.get(key)).setScale(0, RoundingMode.HALF_UP);
            }
            List<Datetime> times = publishTimes.get(key);
            if (times != null && times.size() > 1) {
                Integer sample = Math.min(times.size(), CADENCE_SAMPLE);
                Decimal spanDays = (times[0].getTime() - times[sample - 1].getTime()) / 86400000.0;
                channel.avgDaysBetweenPosts = (spanDays / (sample - 1)).setScale(1, RoundingMode.HALF_UP);
            }
            if (checkpointSums.containsKey(key)) {
                String[] labels = new String[]{ 'First 24 hours', 'First 7 days', 'First 30 days' };
                for (Integer i = 0; i < 3; i++) {
                    Integer count = checkpointCounts.get(key)[i];
                    if (count > 0) {
                        Checkpoint checkpoint = new Checkpoint();
                        checkpoint.label = labels[i];
                        checkpoint.avgViews = (checkpointSums.get(key)[i] / count).setScale(0, RoundingMode.HALF_UP);
                        checkpoint.posts = count;
                        channel.checkpoints.add(checkpoint);
                    }
                }
            }
            if (typesByChannel.containsKey(key)) {
                for (TypeRow row : typesByChannel.get(key).values()) {
                    row.avgViews = (row.views / row.posts).setScale(0, RoundingMode.HALF_UP);
                    row.engagementRate = rate(row.engagements, row.views);
                    channel.byType.add(row);
                }
            }
        }
    }

    private static PostRow toPostRow(Posted_Content__c post, Date today, Decimal views, Decimal engagements) {
        PostRow row = new PostRow();
        row.recordId = post.Id;
        row.title = String.isBlank(post.Title__c) ? 'Untitled post' : post.Title__c;
        row.postUrl = post.Post_Url__c;
        row.contentType = post.Content_Type__c;
        row.publishedAt = post.Published_At__c;
        row.views = views;
        row.likes = value(post.Likes__c);
        row.comments = value(post.Comments__c);
        row.engagementRate = rate(engagements, views);
        if (post.Published_At__c != null) {
            row.daysLive = Math.max(1, post.Published_At__c.date().daysBetween(today));
            row.viewsPerDay = (views / row.daysLive).setScale(1, RoundingMode.HALF_UP);
        }
        return row;
    }

    private static void collectComments(Map<Id, Channel> channels) {
        Set<Id> accountIds = channels.keySet();
        for (AggregateResult row : [
            SELECT Posted_Content__r.Social_Account__c accountId, COUNT(Id) total
            FROM Content_Comment__c
            WHERE Needs_Reply__c = TRUE AND Posted_Content__r.Social_Account__c IN :accountIds
            WITH SYSTEM_MODE
            GROUP BY Posted_Content__r.Social_Account__c
        ]) {
            channels.get((Id) row.get('accountId')).waitingComments = (Integer) row.get('total');
        }
        for (AggregateResult row : [
            SELECT Posted_Content__r.Social_Account__c accountId, COUNT(Id) total
            FROM Content_Comment__c
            WHERE Status__c = 'New' AND Is_Owner_Reply__c = FALSE AND Posted_Content__r.Social_Account__c IN :accountIds
            WITH SYSTEM_MODE
            GROUP BY Posted_Content__r.Social_Account__c
        ]) {
            channels.get((Id) row.get('accountId')).unreadComments = (Integer) row.get('total');
        }
    }

    private static void collectMilestones(Map<Id, Channel> channels) {
        Set<Id> accountIds = channels.keySet();
        for (Social_Milestone__c milestone : [
            SELECT
                Id, Name, Metric__c, Target_Value__c, Social_Account__c, Social_Account__r.Current_Followers__c,
                Social_Account__r.Current_Total_Views__c, Social_Account__r.Total_Posts__c
            FROM Social_Milestone__c
            WHERE Social_Account__c IN :accountIds AND Is_Achieved__c = FALSE
            WITH SYSTEM_MODE
            ORDER BY Target_Value__c ASC
        ]) {
            Channel channel = channels.get(milestone.Social_Account__c);
            if (channel.nextMilestone != null) {
                continue;
            }
            MilestoneView view = new MilestoneView();
            view.name = milestone.Name;
            view.metric = milestone.Metric__c;
            view.target = milestone.Target_Value__c;
            view.current = SocialMilestoneService.currentValue(milestone);
            if (view.current != null && view.target != null && view.target > 0) {
                view.percent = Math.min(100, (view.current / view.target * 100).intValue());
            }
            channel.nextMilestone = view;
        }
    }

    @TestVisible
    private static List<Metric> platformMetrics(Channel channel) {
        List<Metric> metrics = new List<Metric>();
        String platform = channel.platform;
        Boolean hasViews = channel.postViews > 0;
        if (platform == 'YouTube') {
            addMetric(metrics, 'avgViews', 'Views per video', channel.avgViewsPerPost, FORMAT_NUMBER, 'Average across live videos');
            addMetric(metrics, 'likeRate', 'Like rate', hasViews ? rate(channel.likes, channel.postViews) : null, FORMAT_PERCENT, 'Likes ÷ video views');
            addMetric(metrics, 'commentRate', 'Comment rate', hasViews ? rate(channel.comments, channel.postViews) : null, FORMAT_PERCENT, 'Comments ÷ video views');
            addMetric(metrics, 'subsPer1k', 'Subscribers per 1K views', perThousand(channel.followers, channel.totalViews), FORMAT_NUMBER, 'How well views convert to subscribers');
            addMetric(metrics, 'avgLength', 'Average video length', channel.avgDurationSec, FORMAT_SECONDS, null);
            addMetric(metrics, 'watchTime', 'Watch time', channel.watchMinutes, FORMAT_MINUTES, 'Across live videos');
            addMetric(metrics, 'avgViewDuration', 'Average view duration', average(channel.avgViewDurationSum, channel.avgViewDurationCount), FORMAT_SECONDS, null);
            addMetric(metrics, 'ctr', 'Thumbnail click-through', average(channel.ctrSum, channel.ctrCount), FORMAT_PERCENT, null);
        } else if (platform == 'Instagram' || platform == 'TikTok') {
            addMetric(metrics, 'avgViews', 'Views per post', channel.avgViewsPerPost, FORMAT_NUMBER, null);
            addMetric(metrics, 'avgReach', 'Reach per post', channel.postReach == null || channel.livePosts == 0 ? null : (channel.postReach / channel.livePosts).setScale(0, RoundingMode.HALF_UP), FORMAT_NUMBER, null);
            addMetric(metrics, 'saves', 'Saves', channel.saves, FORMAT_NUMBER, 'Across live posts');
            addMetric(metrics, 'shares', 'Shares', channel.shares, FORMAT_NUMBER, 'Across live posts');
            addMetric(metrics, 'reach30', 'Account reach (30 days)', channel.reach30, FORMAT_NUMBER, null);
            addMetric(metrics, 'profileViews30', 'Profile visits (30 days)', channel.profileViews30, FORMAT_NUMBER, null);
            addMetric(metrics, 'websiteClicks30', 'Link clicks (30 days)', channel.websiteClicks30, FORMAT_NUMBER, null);
            addMetric(metrics, 'followRate', 'Followers per 1K views', perThousand(channel.followers, channel.totalViews), FORMAT_NUMBER, null);
        } else {
            addMetric(metrics, 'impressions30', 'Impressions (30 days)', channel.impressions30, FORMAT_NUMBER, null);
            addMetric(metrics, 'avgViews', 'Views per post', channel.avgViewsPerPost, FORMAT_NUMBER, null);
            addMetric(metrics, 'commentsPerPost', 'Comments per post', channel.livePosts == 0 ? null : (channel.comments / channel.livePosts).setScale(1, RoundingMode.HALF_UP), FORMAT_NUMBER, null);
            addMetric(metrics, 'shares', 'Reposts', channel.shares, FORMAT_NUMBER, 'Across live posts');
            addMetric(metrics, 'profileViews30', 'Profile visits (30 days)', channel.profileViews30, FORMAT_NUMBER, null);
            addMetric(metrics, 'websiteClicks30', 'Link clicks (30 days)', channel.websiteClicks30, FORMAT_NUMBER, null);
        }
        return metrics;
    }

    private static void addMetric(List<Metric> metrics, String key, String label, Decimal amount, String format, String note) {
        if (amount == null) {
            return;
        }
        Metric metric = new Metric();
        metric.key = key;
        metric.label = label;
        metric.value = amount;
        metric.format = format;
        metric.note = note;
        metrics.add(metric);
    }

    /**
     * Growth against the last snapshot on or before {@code since}; when history is shorter than the window,
     * against the first snapshot, so the UI can label it "since <first date>" rather than inventing a full window.
     */
    @TestVisible
    private static Decimal growthSince(List<TrendPoint> trend, Decimal current, Date since, Boolean useFollowers) {
        if (current == null) {
            return null;
        }
        TrendPoint baseline;
        for (TrendPoint point : trend) {
            Decimal amount = useFollowers ? point.followers : point.totalViews;
            if (amount == null) {
                continue;
            }
            if (point.snapshotDate <= since || baseline == null) {
                baseline = point;
            }
            if (point.snapshotDate > since) {
                break;
            }
        }
        if (baseline == null) {
            return null;
        }
        return current - (useFollowers ? baseline.followers : baseline.totalViews);
    }

    private static Decimal rate(Decimal part, Decimal whole) {
        if (part == null || whole == null || whole == 0) {
            return null;
        }
        return (part / whole * 100).setScale(2, RoundingMode.HALF_UP);
    }

    private static Decimal perThousand(Decimal part, Decimal whole) {
        if (part == null || whole == null || whole == 0) {
            return null;
        }
        return (part / whole * 1000).setScale(1, RoundingMode.HALF_UP);
    }

    private static Decimal average(Decimal total, Integer count) {
        return count == null || count == 0 ? null : (total / count).setScale(1, RoundingMode.HALF_UP);
    }

    private static Decimal add(Decimal total, Decimal amount) {
        if (amount == null) {
            return total;
        }
        return value(total) + amount;
    }

    private static Decimal value(Decimal amount) {
        return amount == null ? 0 : amount;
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

    public class Dashboard {
        @AuraEnabled public List<Channel> channels = new List<Channel>();
        @AuraEnabled public Decimal followers = 0;
        @AuraEnabled public Decimal totalViews = 0;
        @AuraEnabled public Integer livePosts = 0;
        @AuraEnabled public Integer postsLast30 = 0;
        @AuraEnabled public Integer waitingComments = 0;
        @AuraEnabled public Integer unreadComments = 0;
        @AuraEnabled public Decimal engagementRate;
        public Decimal engagements = 0;
        public Decimal postViews = 0;
    }

    public class Channel {
        @AuraEnabled public Id recordId;
        @AuraEnabled public String name;
        @AuraEnabled public String platform;
        @AuraEnabled public String handle;
        @AuraEnabled public String profileUrl;
        @AuraEnabled public Boolean isManual;
        @AuraEnabled public Datetime lastSynced;
        @AuraEnabled public String lastSyncStatus;

        @AuraEnabled public Decimal followers;
        @AuraEnabled public Decimal totalViews;
        @AuraEnabled public Decimal followersDelta7;
        @AuraEnabled public Decimal followersDelta30;
        @AuraEnabled public Decimal viewsDelta7;
        @AuraEnabled public Decimal viewsDelta30;
        @AuraEnabled public Date historyStart;
        @AuraEnabled public Integer historyDays;
        @AuraEnabled public List<TrendPoint> trend = new List<TrendPoint>();

        @AuraEnabled public Integer livePosts = 0;
        @AuraEnabled public Integer absentPosts = 0;
        @AuraEnabled public Integer postsThisWeek = 0;
        @AuraEnabled public Integer postsLast30 = 0;
        @AuraEnabled public Datetime lastPostAt;
        @AuraEnabled public Integer daysSinceLastPost;
        @AuraEnabled public Decimal avgDaysBetweenPosts;
        @AuraEnabled public Decimal avgViewsPerPost;
        @AuraEnabled public Decimal avgDurationSec;
        @AuraEnabled public Decimal postViews = 0;
        @AuraEnabled public Decimal likes = 0;
        @AuraEnabled public Decimal comments = 0;
        @AuraEnabled public Decimal shares;
        @AuraEnabled public Decimal saves;
        @AuraEnabled public Decimal engagementRate;

        @AuraEnabled public List<Metric> metrics = new List<Metric>();
        @AuraEnabled public List<Checkpoint> checkpoints = new List<Checkpoint>();
        @AuraEnabled public List<TypeRow> byType = new List<TypeRow>();
        @AuraEnabled public List<PostRow> recentPosts = new List<PostRow>();
        @AuraEnabled public PostRow bestPost;
        @AuraEnabled public PostRow mostEngagingPost;

        @AuraEnabled public Decimal followersGoal;
        @AuraEnabled public Integer goalPercent;
        @AuraEnabled public Decimal postingGoal;
        @AuraEnabled public MilestoneView nextMilestone;
        @AuraEnabled public Integer waitingComments = 0;
        @AuraEnabled public Integer unreadComments = 0;

        public Decimal engagements = 0;
        public Decimal postReach;
        public Decimal watchMinutes;
        public Decimal avgViewDurationSum = 0;
        public Integer avgViewDurationCount = 0;
        public Decimal ctrSum = 0;
        public Integer ctrCount = 0;
        public Decimal reach30;
        public Decimal impressions30;
        public Decimal profileViews30;
        public Decimal websiteClicks30;
    }

    public class TrendPoint {
        @AuraEnabled public Date snapshotDate;
        @AuraEnabled public Decimal followers;
        @AuraEnabled public Decimal totalViews;
        @AuraEnabled public Decimal viewsDelta;
        @AuraEnabled public Decimal followersDelta;
    }

    public class Metric {
        @AuraEnabled public String key;
        @AuraEnabled public String label;
        @AuraEnabled public Decimal value;
        @AuraEnabled public String format;
        @AuraEnabled public String note;
    }

    public class Checkpoint {
        @AuraEnabled public String label;
        @AuraEnabled public Decimal avgViews;
        @AuraEnabled public Integer posts;
    }

    public class TypeRow {
        @AuraEnabled public String label;
        @AuraEnabled public Integer posts = 0;
        @AuraEnabled public Decimal views = 0;
        @AuraEnabled public Decimal avgViews;
        @AuraEnabled public Decimal engagementRate;
        public Decimal engagements = 0;
    }

    public class PostRow {
        @AuraEnabled public Id recordId;
        @AuraEnabled public String title;
        @AuraEnabled public String postUrl;
        @AuraEnabled public String contentType;
        @AuraEnabled public Datetime publishedAt;
        @AuraEnabled public Decimal views;
        @AuraEnabled public Decimal likes;
        @AuraEnabled public Decimal comments;
        @AuraEnabled public Decimal engagementRate;
        @AuraEnabled public Integer daysLive;
        @AuraEnabled public Decimal viewsPerDay;
    }

    public class MilestoneView {
        @AuraEnabled public String name;
        @AuraEnabled public String metric;
        @AuraEnabled public Decimal target;
        @AuraEnabled public Decimal current;
        @AuraEnabled public Integer percent;
    }
}