/**
 * Builds weekly snapshots outside the nightly to-do job.
 * As a queueable it builds the week that just ended; as a batch with scope 1 it backfills several weeks,
 * one week per transaction so each build gets its own query limits.
 */
public without sharing class WeeklySnapshotQueueable implements Queueable, Database.Batchable<Date> {
    private List<Date> weekStarts;

    /**
     * @param weekStarts Any day inside each week to build.
     */
    public WeeklySnapshotQueueable(List<Date> weekStarts) {
        this.weekStarts = weekStarts == null ? new List<Date>() : weekStarts;
    }

    /**
     * Builds last week's snapshot when today is Sunday. Tests build it inline because queueables cannot chain in tests.
     *
     * @param today The day the nightly setup runs for.
     * @return True when a build was started.
     */
    public static Boolean startIfSunday(Date today) {
        if (today == null || WeeklySnapshotService.weekStartFor(today) != today) {
            return false;
        }
        List<Date> lastWeek = new List<Date>{ today.addDays(-7) };
        if (Test.isRunningTest()) {
            new WeeklySnapshotQueueable(lastWeek).execute((QueueableContext) null);
        } else {
            System.enqueueJob(new WeeklySnapshotQueueable(lastWeek));
        }
        return true;
    }

    /**
     * @param context Queueable context.
     */
    public void execute(QueueableContext context) {
        for (Date weekStart : weekStarts) {
            notifyReady(WeeklySnapshotService.build(weekStart));
        }
    }

    private static void notifyReady(Weekly_Snapshot__c snapshot) {
        if (snapshot == null || snapshot.Id == null) {
            return;
        }
        String score = snapshot.Overall_Score__c == null
            ? ''
            : ' Overall score ' + snapshot.Overall_Score__c.setScale(0, System.RoundingMode.HALF_UP) + '.';
        String week = snapshot.Week_Start__c == null ? 'last week' : 'the week of ' + snapshot.Week_Start__c.format();
        TrackerNotificationService.notifyOwner(
            'Your weekly snapshot is ready',
            'Review ' + week + '.' + score + ' Open it to see what went well and what slipped.',
            snapshot.Id
        );
    }

    /**
     * @param context Batch context.
     * @return Weeks to build.
     */
    public Iterable<Date> start(Database.BatchableContext context) {
        return weekStarts;
    }

    /**
     * @param context Batch context.
     * @param scope Weeks in this chunk.
     */
    public void execute(Database.BatchableContext context, List<Date> scope) {
        for (Date weekStart : scope) {
            WeeklySnapshotService.build(weekStart);
        }
    }

    /**
     * @param context Batch context.
     */
    public void finish(Database.BatchableContext context) {
    }
}