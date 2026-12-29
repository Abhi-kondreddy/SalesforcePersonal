/**
 * Evening reminders for Content Studio: ideas due to publish soon, and manual posts due for fresh numbers.
 */
public with sharing class ContentReminderService {
    public static final List<Integer> PUBLISH_WARNING_DAYS = new List<Integer>{ 1, 3 };
    public static final List<Integer> RELOG_DAYS = new List<Integer>{ 1, 7, 30 };
    private static final Integer MAX_PER_KIND = 5;

    /**
     * @param today Day being processed.
     * @return Number of notifications sent.
     */
    public static Integer sendReminders(Date today) {
        return remindPublishDates(today) + remindRelogs(today);
    }

    /**
     * @param today Day being processed.
     * @return Number of notifications sent.
     */
    public static Integer remindPublishDates(Date today) {
        Set<String> closedStages = ContentStageConfig.terminalStages();
        List<Date> targets = new List<Date>();
        for (Integer days : PUBLISH_WARNING_DAYS) {
            targets.add(today.addDays(days));
        }
        Integer sent = 0;
        for (Content_Idea__c idea : [
            SELECT Id, Name, Stage__c, Target_Publish_Date__c, Open_Tasks__c
            FROM Content_Idea__c
            WHERE Target_Publish_Date__c IN :targets AND Stage__c NOT IN :closedStages
            WITH SYSTEM_MODE
            ORDER BY Target_Publish_Date__c ASC
            LIMIT :MAX_PER_KIND
        ]) {
            Integer days = today.daysBetween(idea.Target_Publish_Date__c);
            Integer openTasks = idea.Open_Tasks__c == null ? 0 : idea.Open_Tasks__c.intValue();
            String tasks = openTasks == 0 ? '' : ' with ' + openTasks + ' open task' + (openTasks == 1 ? '' : 's');
            SocialNotificationService.notifyOwner(
                idea.Name + (days == 1 ? ' publishes tomorrow' : ' publishes in ' + days + ' days'),
                'It is still in ' + idea.Stage__c + tasks + '. Move the date on the publishing calendar if it will slip.',
                idea.Id
            );
            sent++;
        }
        return sent;
    }

    /**
     * Manual posts get no sync, so prompt for numbers on day 1, 7, and 30 after publishing.
     *
     * @param today Day being processed.
     * @return Number of notifications sent.
     */
    public static Integer remindRelogs(Date today) {
        Map<Date, Integer> dayByPublishDate = new Map<Date, Integer>();
        for (Integer days : RELOG_DAYS) {
            dayByPublishDate.put(today.addDays(-days), days);
        }
        List<Date> publishDates = new List<Date>(dayByPublishDate.keySet());
        Datetime windowStart = Datetime.newInstance(today.addDays(-RELOG_DAYS[RELOG_DAYS.size() - 1]), Time.newInstance(0, 0, 0, 0));
        Integer sent = 0;
        for (Posted_Content__c post : [
            SELECT Id, Name, Title__c, Platform__c, Published_At__c, Last_Snapshot_Date__c
            FROM Posted_Content__c
            WHERE Is_Manual__c = TRUE AND Availability__c = 'Live' AND Published_At__c >= :windowStart
            WITH SYSTEM_MODE
            ORDER BY Published_At__c DESC
            LIMIT 200
        ]) {
            Integer day = dayByPublishDate.get(post.Published_At__c.date());
            if (day == null || post.Last_Snapshot_Date__c == today || sent >= MAX_PER_KIND) {
                continue;
            }
            String platform = String.isBlank(post.Platform__c) ? '' : post.Platform__c + ' ';
            SocialNotificationService.notifyOwner(
                'Log day-' + day + ' ' + platform + 'numbers',
                (String.isBlank(post.Title__c) ? post.Name : post.Title__c) + ': add views, likes, saves, and reach in Quick Social Log.',
                post.Id
            );
            sent++;
        }
        return sent;
    }
}