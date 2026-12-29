/**
 * Runs every evening at 8 PM in the scheduling user's time zone and nudges about priorities with no progress today.
 */
public with sharing class EveningNudgeSchedulable implements Schedulable {
    public static final String EVENING_CRON = '0 0 20 * * ?';
    public static final String DEFAULT_JOB_NAME = 'Personal Evening Priority Nudge';
    private static final Integer NAMES_SHOWN = 3;

    /**
     * @param context Schedulable context.
     */
    public void execute(SchedulableContext context) {
        try {
            sendNudge(Date.today());
        } catch (Exception ex) {
            System.debug(LoggingLevel.ERROR, 'Priority nudge failed: ' + ex.getMessage());
        }
        try {
            TripAutomationService.sendReminders(Date.today());
        } catch (Exception ex) {
            System.debug(LoggingLevel.ERROR, 'Trip reminders failed: ' + ex.getMessage());
        }
        try {
            ContentReminderService.sendReminders(Date.today());
        } catch (Exception ex) {
            System.debug(LoggingLevel.ERROR, 'Content reminders failed: ' + ex.getMessage());
        }
    }

    /**
     * @param today Day to check.
     * @return True when a notification was sent.
     */
    public static Boolean sendNudge(Date today) {
        List<To_Do__c> untouched = new List<To_Do__c>();
        for (To_Do__c item : ToDoSelector.selectPriorityItems()) {
            if (ToDoConstants.needsDailyUpdate(item) && item.Last_Progress_Date__c != today) {
                untouched.add(item);
            }
        }
        Integer fitnessOpen = 0;
        for (To_Do__c item : ToDoSelector.selectFitnessForDate(today)) {
            if (item.Status__c != ToDoConstants.STATUS_COMPLETED) {
                fitnessOpen++;
            }
        }
        if (untouched.isEmpty() && fitnessOpen == 0) {
            return false;
        }

        List<String> lines = new List<String>();
        if (!untouched.isEmpty()) {
            List<String> names = new List<String>();
            for (Integer i = 0; i < Math.min(NAMES_SHOWN, untouched.size()); i++) {
                names.add(untouched[i].Name);
            }
            String more = untouched.size() > NAMES_SHOWN ? ' and ' + (untouched.size() - NAMES_SHOWN) + ' more' : '';
            lines.add('No progress yet on ' + String.join(names, ', ') + more + '.');
        }
        if (fitnessOpen > 0) {
            lines.add(fitnessOpen + ' fitness target' + (fitnessOpen == 1 ? ' is' : 's are') + ' still open today.');
        }
        String title = untouched.isEmpty()
            ? 'Fitness targets still open'
            : untouched.size() + ' priorit' + (untouched.size() == 1 ? 'y' : 'ies') + ' untouched today';
        Id target = untouched.size() == 1 ? untouched[0].Id : null;
        TrackerNotificationService.notifyOwner(title, String.join(lines, ' '), target);
        return true;
    }

    /**
     * @return Id of the scheduled CronTrigger.
     */
    public static Id scheduleEvening() {
        return scheduleEvening(DEFAULT_JOB_NAME);
    }

    /**
     * @param jobName Scheduled job name. Must not match a job that is already scheduled in the org.
     * @return Id of the scheduled CronTrigger.
     */
    public static Id scheduleEvening(String jobName) {
        return System.schedule(jobName, EVENING_CRON, new EveningNudgeSchedulable());
    }
}