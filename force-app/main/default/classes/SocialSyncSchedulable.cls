/**
 * Nightly social sync. Schedule it once from Anonymous Apex:
 * SocialSyncSchedulable.scheduleNightly();
 */
public without sharing class SocialSyncSchedulable implements Schedulable {
    public static final String CRON = '0 0 1 * * ?';

    public void execute(SchedulableContext context) {
        SocialSyncLauncher.startNightly();
    }

    public static final String JOB_NAME = 'Content Studio Nightly Sync';

    /**
     * @return Id of the scheduled job; the existing one when it is already scheduled.
     */
    public static Id scheduleNightly() {
        List<CronTrigger> existing = [SELECT Id FROM CronTrigger WHERE CronJobDetail.Name = :JOB_NAME WITH SYSTEM_MODE LIMIT 1];
        if (!existing.isEmpty()) {
            return existing[0].Id;
        }
        return System.schedule(JOB_NAME, CRON, new SocialSyncSchedulable());
    }
}