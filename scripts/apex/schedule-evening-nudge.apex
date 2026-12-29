List<CronTrigger> existing = [
    SELECT Id
    FROM CronTrigger
    WHERE CronJobDetail.Name = :EveningNudgeSchedulable.DEFAULT_JOB_NAME
];
if (existing.isEmpty()) {
    Id jobId = EveningNudgeSchedulable.scheduleEvening();
    System.debug('Scheduled Personal Evening Priority Nudge: ' + jobId);
} else {
    System.debug('Personal Evening Priority Nudge is already scheduled.');
}
