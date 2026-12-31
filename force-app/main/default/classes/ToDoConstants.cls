/**
 * Shared status, source, and key values for personal to-dos.
 */
public class ToDoConstants {
    public static final String STATUS_NEW = 'New';
    public static final String STATUS_PLANNED = 'Planned';
    public static final String STATUS_PRIORITIZED = 'Prioritized';
    public static final String STATUS_IN_PROGRESS = 'In Progress';
    public static final String STATUS_ON_HOLD = 'On Hold';
    public static final String STATUS_ABANDONED = 'Abandoned';
    public static final String STATUS_MISSED = 'Missed';
    public static final String STATUS_COMPLETED = 'Completed';
    public static final String STATUS_CANCELLED = 'Cancelled';
    public static final Set<String> CLOSED_STATUSES = new Set<String>{ STATUS_COMPLETED, STATUS_CANCELLED };
    public static final Set<String> REOPEN_TO_PRIORITY = new Set<String>{
        STATUS_NEW,
        STATUS_PLANNED,
        STATUS_ON_HOLD,
        STATUS_ABANDONED,
        STATUS_MISSED
    };

    public static final String SOURCE_MANUAL = 'Manual';
    public static final String SOURCE_DAILY_FITNESS = 'Daily Fitness';
    public static final String SOURCE_TRAVEL_AUTO = 'Travel Auto';
    public static final String SOURCE_CONTENT_AUTO = 'Content Auto';
    public static final String SOURCE_CONTENT_COMMENT = 'Content Comment';
    public static final String SOURCE_RECURRING = 'Recurring';
    public static final String SOURCE_BILL = 'Bill';

    /** Sources that are tracked another way and are never auto-abandoned, counted as needing an update, or nudged. */
    public static final Set<String> NO_DAILY_UPDATE_SOURCES = new Set<String>{ SOURCE_DAILY_FITNESS, SOURCE_CONTENT_COMMENT, SOURCE_BILL };
    /** Open statuses that pause the daily-update rule. */
    public static final Set<String> PAUSED_STATUSES = new Set<String>{ STATUS_ON_HOLD, STATUS_MISSED };

    /**
     * @param row To-do with Is_Priority__c, Source__c, and Status__c.
     * @return True when the to-do is expected to get a progress update every day.
     */
    public static Boolean needsDailyUpdate(To_Do__c row) {
        return row.Is_Priority__c == true
            && !NO_DAILY_UPDATE_SOURCES.contains(row.Source__c)
            && !CLOSED_STATUSES.contains(row.Status__c)
            && !PAUSED_STATUSES.contains(row.Status__c);
    }

    public static final String TYPE_FITNESS = 'Fitness';
    public static final String TYPE_TRAVEL = 'Travel';
    public static final String TYPE_CONTENT = 'Content';
    public static final String SUBTYPE_REPLY = 'Reply';

    public static final String ENTRY_USER = 'User Update';
    public static final String ENTRY_ABANDONED = 'Auto Abandoned';

    public static final List<String> FITNESS_SUBTYPES = new List<String>{ 'Cardio', 'Exercise', 'Protein', 'Calories' };
    public static final String ABANDONED_DETAILS = 'No progress was logged for this day.';

    /**
     * @param todoId Parent to-do Id.
     * @param activityDate Day the entry covers.
     * @return External id that allows one progress row per to-do per day.
     */
    public static String progressKey(Id todoId, Date activityDate) {
        return String.valueOf(todoId) + '-' + String.valueOf(activityDate);
    }

    /**
     * @param activityDate Fitness day.
     * @param subtype Fitness subtype.
     * @return External id that allows one generated fitness to-do per day and subtype.
     */
    public static String dailyKey(Date activityDate, String subtype) {
        return dailyKey(UserInfo.getUserId(), activityDate, subtype);
    }

    public static String dailyKey(Id ownerId, Date activityDate, String subtype) {
        String shortOwner = ownerId == null ? '' : String.valueOf(ownerId).substring(0, 15);
        return 'F-' + shortOwner + '-' + String.valueOf(activityDate) + '-' + subtype;
    }
}