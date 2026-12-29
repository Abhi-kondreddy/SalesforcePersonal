/**
 * Covers the Sync Now panel, the launcher, the nightly schedule, and account setup from metadata.
 */
@isTest
private class SocialSyncControllerTest {
    @TestSetup
    static void setupAccess() {
        ContentTestDataFactory.grantAccess();
    }

    @isTest
    static void startSyncCreatesARunAndQueuesTheScan() {
        Social_Account__c account = ContentTestDataFactory.createAccount('API');

        Test.startTest();
        Id runId = SocialSyncController.startSync(account.Id);
        Test.stopTest();

        Social_Sync_Run__c run = [SELECT Status__c, Trigger__c, Social_Account__c FROM Social_Sync_Run__c WHERE Id = :runId WITH SYSTEM_MODE];
        System.assertEquals('Queued', run.Status__c);
        System.assertEquals('Manual', run.Trigger__c);
        System.assertEquals(1, SocialSyncChain.recordedJobs.size(), 'The channel scan is queued');
        System.assert(SocialSyncChain.recordedJobs[0] instanceof SocialChannelScanQueueable);

        SocialSyncController.SyncStatus status = SocialSyncController.getSyncStatus(account.Id);
        System.assertEquals(true, status.isRunning);
        System.assertEquals(false, status.canSync, 'A second sync cannot start while one is running');
        System.assertEquals(0, status.latestRun.stepIndex);
        System.assertEquals(true, status.latestRun.isActive);
    }

    @isTest
    static void startSyncRefusesWhileARunIsActive() {
        Social_Account__c account = ContentTestDataFactory.createAccount('API');
        ContentTestDataFactory.createRun(account.Id, 'Metrics');
        String message;
        try {
            SocialSyncController.startSync(account.Id);
        } catch (AuraHandledException ex) {
            message = ex.getMessage();
        }
        System.assert(message != null && message.contains('already running'), message);
    }

    @isTest
    static void manualAccountsCannotSync() {
        Social_Account__c account = ContentTestDataFactory.createAccount('Manual');
        SocialSyncController.SyncStatus status = SocialSyncController.getSyncStatus(account.Id);
        System.assertEquals(false, status.canSync);
        System.assert(status.blockedReason.contains('logged by hand'));
        String message;
        try {
            SocialSyncController.startSync(account.Id);
        } catch (AuraHandledException ex) {
            message = ex.getMessage();
        }
        System.assertNotEquals(null, message);
    }

    @isTest
    static void staleRunsAreFailedAndHistoryShowsProgress() {
        Social_Account__c account = ContentTestDataFactory.createAccount('API');
        Social_Sync_Run__c stale = ContentTestDataFactory.createRun(account.Id, 'Scanning');
        stale.Started_At__c = System.now().addHours(-(SocialSyncRunService.STALE_HOURS + 1));
        Database.update(stale, AccessLevel.SYSTEM_MODE);
        Social_Sync_Run__c done = ContentTestDataFactory.createRun(account.Id, 'Completed');
        done.Finished_At__c = System.now();
        done.Videos_Found__c = 12;
        done.Error_Message__c = 'Comments failed: quota';
        Database.update(done, AccessLevel.SYSTEM_MODE);

        Test.startTest();
        SocialSyncController.SyncStatus status = SocialSyncController.getSyncStatus(account.Id);
        List<SocialSyncController.RunRow> runs = status.recentRuns;
        Test.stopTest();

        System.assertEquals('Failed', [SELECT Status__c FROM Social_Sync_Run__c WHERE Id = :stale.Id WITH SYSTEM_MODE].Status__c, 'Old runs cannot block new syncs');
        System.assertEquals(true, status.canSync);
        System.assertEquals(2, runs.size());
        Boolean sawWarnings = false;
        for (SocialSyncController.RunRow row : runs) {
            if (row.recordId == done.Id) {
                System.assertEquals(100, row.percent);
                System.assertEquals(12, row.videosFound);
                sawWarnings = row.hasWarnings;
            }
        }
        System.assertEquals(true, sawWarnings);
    }

    @isTest
    static void nightlyCreatesAccountsFromMetadataAndSkipsBusyOnes() {
        ContentTestDataFactory.useTestPlatform();

        Test.startTest();
        List<Social_Sync_Run__c> first = SocialSyncLauncher.startNightly();
        List<Social_Sync_Run__c> second = SocialSyncLauncher.startNightly();
        Test.stopTest();

        Social_Account__c created = [SELECT Sync_Mode__c, External_Id__c, Platform_Config__c FROM Social_Account__c WITH SYSTEM_MODE];
        System.assertEquals(ContentTestDataFactory.CHANNEL_ID, created.External_Id__c, 'The account comes from the platform metadata');
        System.assertEquals('API', created.Sync_Mode__c);
        System.assertEquals(1, first.size());
        System.assertEquals('Nightly', [SELECT Trigger__c FROM Social_Sync_Run__c WHERE Id = :first[0].Id WITH SYSTEM_MODE].Trigger__c);
        System.assertEquals(0, second.size(), 'An account with a run in progress is skipped');
        System.assertEquals(0, SocialAccountService.ensureAccounts().size(), 'Accounts are created once');
    }

    @isTest
    static void schedulesTheNightlyJob() {
        Test.startTest();
        Id jobId = SocialSyncSchedulable.scheduleNightly();
        new SocialSyncSchedulable().execute(null);
        Test.stopTest();

        CronTrigger job = [SELECT CronExpression FROM CronTrigger WHERE Id = :jobId WITH SYSTEM_MODE];
        System.assertEquals(SocialSyncSchedulable.CRON, job.CronExpression);
    }

    @isTest
    static void runServiceHelpersRecordProgress() {
        Social_Account__c account = ContentTestDataFactory.createAccount('API');
        Social_Sync_Run__c run = ContentTestDataFactory.createRun(account.Id, 'Scanning');
        run = SocialSyncRunService.load(new List<Id>{ run.Id }).get(run.Id);
        SocialSyncRunService.add(run, 'Videos_Found__c', 5);
        SocialSyncRunService.add(run, 'Videos_Found__c', null);
        SocialSyncRunService.warn(run, 'First warning');
        SocialSyncRunService.warn(run, 'Second warning');
        SocialSyncRunService.save(new List<Social_Sync_Run__c>{ run });
        Social_Sync_Run__c saved = [SELECT Videos_Found__c, Error_Message__c FROM Social_Sync_Run__c WHERE Id = :run.Id WITH SYSTEM_MODE];
        System.assertEquals(5, saved.Videos_Found__c);
        System.assert(saved.Error_Message__c.contains('First warning') && saved.Error_Message__c.contains('Second warning'));

        SocialSyncRunService.fail(run, 'Broken');
        SocialSyncRunService.save(new List<Social_Sync_Run__c>{ run });
        Social_Sync_Run__c failed = [SELECT Status__c, Finished_At__c FROM Social_Sync_Run__c WHERE Id = :run.Id WITH SYSTEM_MODE];
        System.assertEquals('Failed', failed.Status__c);
        System.assertNotEquals(null, failed.Finished_At__c);
    }
}