List<CronTrigger> existing = [
    SELECT Id
    FROM CronTrigger
    WHERE CronJobDetail.Name = :ToDoNightlySchedulable.DEFAULT_JOB_NAME
];
if (existing.isEmpty()) {
    Id jobId = ToDoNightlySchedulable.scheduleNightly();
    System.debug('Scheduled Personal To-Do Nightly Processing: ' + jobId);
} else {
    System.debug('Personal To-Do Nightly Processing is already scheduled.');
}
