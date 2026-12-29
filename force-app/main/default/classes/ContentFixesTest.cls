@IsTest
private class ContentFixesTest {
    @TestSetup
    static void setup() {
        ContentTestDataFactory.grantAccess();
    }

    @IsTest
    static void crashedScanFailsTheRunAndMovesOn() {
        ContentTestDataFactory.useTestPlatform();
        Social_Account__c account = ContentTestDataFactory.createAccount('API');
        Social_Sync_Run__c run = ContentTestDataFactory.createRun(account.Id, 'Scanning');

        SocialChannelScanQueueable.handleCrash(new List<Id>{ run.Id }, 0, System.now(), 'Apex CPU time limit exceeded');

        System.assertEquals('Failed', [SELECT Status__c FROM Social_Sync_Run__c WHERE Id = :run.Id].Status__c);
        Social_Account__c saved = [SELECT Last_Sync_Status__c, Last_Sync_Error__c FROM Social_Account__c WHERE Id = :account.Id];
        System.assertEquals('Failed', saved.Last_Sync_Status__c);
        System.assert(saved.Last_Sync_Error__c.contains('CPU'), saved.Last_Sync_Error__c);
        System.assertEquals(1, SocialSyncChain.recordedJobs.size(), 'The next account still runs');
    }

    @IsTest
    static void staleRunsFailTheAccount() {
        Social_Account__c account = ContentTestDataFactory.createAccount('API');
        Social_Sync_Run__c run = ContentTestDataFactory.createRun(account.Id, 'Metrics');
        Database.update(new Social_Sync_Run__c(Id = run.Id, Started_At__c = System.now().addHours(-5)), AccessLevel.SYSTEM_MODE);

        Set<Id> busy = SocialSyncRunService.accountsWithActiveRuns(new Set<Id>{ account.Id });

        System.assert(busy.isEmpty());
        System.assertEquals('Failed', [SELECT Last_Sync_Status__c FROM Social_Account__c WHERE Id = :account.Id].Last_Sync_Status__c);
        System.assertEquals(null, SocialSyncRunService.jobErrors(null));
    }

    @IsTest
    static void warningsMakeTheRunPartial() {
        Social_Account__c account = ContentTestDataFactory.createAccount('API');
        Social_Sync_Run__c run = ContentTestDataFactory.createRun(account.Id, 'Comments');
        SocialSyncRunService.warnAll(new List<Id>{ run.Id }, 'Some comments did not sync.');
        System.assert([SELECT Error_Message__c FROM Social_Sync_Run__c WHERE Id = :run.Id].Error_Message__c.contains('did not sync'));
    }

    @IsTest
    static void commentsOnRemovedPostsStopNeedingReplies() {
        Social_Account__c account = ContentTestDataFactory.createAccount('API');
        Posted_Content__c post = ContentTestDataFactory.createPost(account.Id, 'VID1', 5, 'Live');
        Content_Comment__c comment = ContentTestDataFactory.createComment(post.Id, 'C1', 'When is part two?', false);
        CommentTriageService.triage(new Set<Id>{ post.Id });
        System.assertEquals(true, [SELECT Needs_Reply__c FROM Content_Comment__c WHERE Id = :comment.Id].Needs_Reply__c);

        Database.update(new Posted_Content__c(Id = post.Id, Availability__c = 'Absent'), AccessLevel.SYSTEM_MODE);
        CommentTriageService.triage(new Set<Id>{ post.Id });
        System.assertEquals(false, [SELECT Needs_Reply__c FROM Content_Comment__c WHERE Id = :comment.Id].Needs_Reply__c);
    }

    @IsTest
    static void inboxCountsFollowThePost() {
        Social_Account__c account = ContentTestDataFactory.createAccount('API');
        Posted_Content__c first = ContentTestDataFactory.createPost(account.Id, 'VID1', 5, 'Live');
        Posted_Content__c second = ContentTestDataFactory.createPost(account.Id, 'VID2', 5, 'Live');
        ContentTestDataFactory.createComment(first.Id, 'C1', 'Great video?', false);
        ContentTestDataFactory.createComment(second.Id, 'C2', 'Another question?', false);
        CommentTriageService.triage(new Set<Id>{ first.Id, second.Id });

        System.assertEquals(2, ContentCommentController.getInbox(null, null, null).needsReplyCount);
        System.assertEquals(1, ContentCommentController.getInbox(null, null, first.Id).needsReplyCount);
    }

    @IsTest
    static void postedCountFollowsLinksAndDeletes() {
        Social_Account__c account = ContentTestDataFactory.createAccount('Manual');
        Content_Idea__c idea = ContentTestDataFactory.createIdea('Trek vlog', 'Long Video');
        Posted_Content__c post = ContentTestDataFactory.createPost(account.Id, 'VID1', 2, 'Live');

        Database.update(new Posted_Content__c(Id = post.Id, Content_Idea__c = idea.Id), AccessLevel.SYSTEM_MODE);
        System.assertEquals(1, [SELECT Posted_Count__c FROM Content_Idea__c WHERE Id = :idea.Id].Posted_Count__c);

        Database.delete(post, AccessLevel.SYSTEM_MODE);
        System.assertEquals(0, [SELECT Posted_Count__c FROM Content_Idea__c WHERE Id = :idea.Id].Posted_Count__c);
    }

    @IsTest
    static void resumingAnOldPostTracksWeekly() {
        ContentTestDataFactory.useTestPlatform();
        Social_Account__c account = ContentTestDataFactory.createAccount('API');
        Posted_Content__c fresh = ContentTestDataFactory.createPost(account.Id, 'VID1', 5, 'Live');
        Posted_Content__c old = ContentTestDataFactory.createPost(account.Id, 'VID2', 200, 'Live');

        RecordActionController.run(fresh.Id, 'post.stopTracking', null);
        RecordActionController.run(fresh.Id, 'post.resumeTracking', null);
        RecordActionController.run(old.Id, 'post.stopTracking', null);
        RecordActionController.run(old.Id, 'post.resumeTracking', null);

        Posted_Content__c freshAfter = [SELECT Tracking_Status__c, Tracking_Manual__c FROM Posted_Content__c WHERE Id = :fresh.Id];
        System.assertEquals('Daily', freshAfter.Tracking_Status__c);
        System.assertEquals(false, freshAfter.Tracking_Manual__c, 'A young post goes back to the normal schedule');
        System.assertEquals('Weekly', [SELECT Tracking_Status__c FROM Posted_Content__c WHERE Id = :old.Id].Tracking_Status__c);
    }

    @IsTest
    static void backDatedSnapshotFixesTheNextDelta() {
        Social_Account__c account = ContentTestDataFactory.createAccount('Manual');
        Date today = Date.today();
        Account_Snapshot__c first = new Account_Snapshot__c(Social_Account__c = account.Id, Snapshot_Date__c = today.addDays(-3), Followers__c = 100);
        Account_Snapshot__c last = new Account_Snapshot__c(Social_Account__c = account.Id, Snapshot_Date__c = today, Followers__c = 160);
        insert new List<Account_Snapshot__c>{ first, last };
        System.assertEquals(60, [SELECT Followers_Delta__c FROM Account_Snapshot__c WHERE Id = :last.Id].Followers_Delta__c);

        insert new Account_Snapshot__c(Social_Account__c = account.Id, Snapshot_Date__c = today.addDays(-1), Followers__c = 150);
        System.assertEquals(10, [SELECT Followers_Delta__c FROM Account_Snapshot__c WHERE Id = :last.Id].Followers_Delta__c);

        delete [SELECT Id FROM Account_Snapshot__c WHERE Snapshot_Date__c = :today.addDays(-1)];
        System.assertEquals(60, [SELECT Followers_Delta__c FROM Account_Snapshot__c WHERE Id = :last.Id].Followers_Delta__c);
    }

    @IsTest
    static void ideaFromAnonymousComment() {
        Social_Account__c account = ContentTestDataFactory.createAccount('API');
        Posted_Content__c post = ContentTestDataFactory.createPost(account.Id, 'VID1', 5, 'Live');
        Content_Comment__c comment = ContentTestDataFactory.createComment(post.Id, 'C1', 'Do a gear video', false);
        Database.update(new Content_Comment__c(Id = comment.Id, Author_Name__c = null), AccessLevel.SYSTEM_MODE);

        Id ideaId = ContentIdeaController.convertCommentToIdea(comment.Id);
        String concept = [SELECT Concept__c FROM Content_Idea__c WHERE Id = :ideaId].Concept__c;
        System.assert(concept.startsWith('Suggested by a viewer'), concept);
    }
}