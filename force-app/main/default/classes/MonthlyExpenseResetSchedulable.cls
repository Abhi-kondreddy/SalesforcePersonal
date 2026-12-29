/**
 * Schedulable job that recalculates Current_Month_Spent__c across all Expense Categories
 * at the start of each calendar month.
 */
public with sharing class MonthlyExpenseResetSchedulable implements Schedulable {
    public static final String MONTHLY_FIRST_DAY_CRON = '0 5 0 1 * ?';
    public static final String DEFAULT_JOB_NAME = 'Personal Expense Monthly Spend Rollover';

    /**
     * Executes monthly spend recalculation across all categories.
     *
     * @param context Schedulable execution context.
     */
    public void execute(SchedulableContext context) {
        ExpenseCategoryRollupService.recalculateAllCategories();
    }

    /**
     * Convenience helper to schedule this job on the 1st of every month at 12:05 AM.
     *
     * @return Scheduled CronTrigger job ID.
     */
    public static Id scheduleMonthly() {
        return scheduleMonthly(DEFAULT_JOB_NAME);
    }

    /**
     * @param jobName Scheduled job name. Must not match a job that is already scheduled in the org.
     * @return Scheduled CronTrigger job ID.
     */
    public static Id scheduleMonthly(String jobName) {
        return System.schedule(jobName, MONTHLY_FIRST_DAY_CRON, new MonthlyExpenseResetSchedulable());
    }
}