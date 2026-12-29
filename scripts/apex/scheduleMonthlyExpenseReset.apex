List<CronTrigger> existing = [
    SELECT Id
    FROM CronTrigger
    WHERE CronJobDetail.Name = :MonthlyExpenseResetSchedulable.DEFAULT_JOB_NAME
];
if (existing.isEmpty()) {
    System.debug('Scheduled job: ' + MonthlyExpenseResetSchedulable.scheduleMonthly());
} else {
    System.debug('Already scheduled: ' + existing[0].Id);
}
