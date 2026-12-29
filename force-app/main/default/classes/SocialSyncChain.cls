/**
 * Starts the next job in the sync chain. Tests cannot chain async jobs, so in tests the next job is recorded instead.
 */
public inherited sharing class SocialSyncChain {
    @TestVisible
    private static List<Object> recordedJobs = new List<Object>();

    public static void enqueue(Queueable job) {
        if (Test.isRunningTest()) {
            recordedJobs.add(job);
            return;
        }
        System.enqueueJob(job);
    }

    public static Id startBatch(Database.Batchable<SObject> job, Integer scopeSize) {
        if (Test.isRunningTest()) {
            recordedJobs.add(job);
            return null;
        }
        return Database.executeBatch(job, scopeSize);
    }
}