/**
 * Runs every night at 12:05 AM in the scheduling user's time zone.
 */
public with sharing class ToDoNightlySchedulable implements Schedulable {
    public static final String NIGHTLY_CRON = '0 5 0 * * ?';
    public static final String DEFAULT_JOB_NAME = 'Personal To-Do Nightly Processing';

    /**
     * @param context Schedulable context.
     */
    public void execute(SchedulableContext context) {
        try {
            RecurringBillService.processDue(Date.today());
        } catch (Exception ex) {
            TrackerNotificationService.notifyOwner('Bill processing failed', 'Tonight\'s bill reminders and pay to-dos did not run: ' + ex.getMessage(), null);
        }
        try {
            TripAutomationService.updateStatuses(Date.today());
        } catch (Exception ex) {
            TrackerNotificationService.notifyOwner('Trip status update failed', 'Trip statuses were not updated tonight: ' + ex.getMessage(), null);
        }
        Database.executeBatch(new ToDoNightlyBatch(), 200);
    }

    /**
     * @return Id of the scheduled CronTrigger.
     */
    public static Id scheduleNightly() {
        return scheduleNightly(DEFAULT_JOB_NAME);
    }

    /**
     * @param jobName Scheduled job name. Must not match a job that is already scheduled in the org.
     * @return Id of the scheduled CronTrigger.
     */
    public static Id scheduleNightly(String jobName) {
        return System.schedule(jobName, NIGHTLY_CRON, new ToDoNightlySchedulable());
    }
}