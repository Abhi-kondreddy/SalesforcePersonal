@IsTest
private class FitnessGoalTriggerHandlerTest {
    @IsTest
    static void testSecondActiveGoalIsBlocked() {
        FitnessTestDataFactory.createGoal(80, 72, true);

        Fitness_Goal__c secondActive = FitnessTestDataFactory.createGoal(90, 80, false);
        secondActive.Name = 'Second Active Goal';
        Database.SaveResult activeResult = Database.insert(secondActive, false);
        System.assertEquals(false, activeResult.isSuccess(), 'A second active goal should be blocked');
        System.assert(activeResult.getErrors()[0].getMessage().contains('Only one Fitness Goal can be active'));

        Fitness_Goal__c inactiveGoal = FitnessTestDataFactory.createGoal(70, 65, false);
        inactiveGoal.Name = 'Inactive Goal';
        inactiveGoal.Active__c = false;
        Database.SaveResult inactiveResult = Database.insert(inactiveGoal, false);
        System.assertEquals(true, inactiveResult.isSuccess(), 'An inactive goal should save');
        Fitness_Goal__c firstGoal = [SELECT Id FROM Fitness_Goal__c WHERE Start_Weight__c = 80 LIMIT 1];
        System.assertEquals(6, [SELECT COUNT() FROM Fitness_Milestone__c WHERE Fitness_Goal__c = :firstGoal.Id], 'A new goal should get six milestones');

        firstGoal.Target_Weight__c = 70;
        update firstGoal;
        Fitness_Milestone__c lastCheckpoint = [
            SELECT Target_Weight__c, Status__c
            FROM Fitness_Milestone__c
            WHERE Fitness_Goal__c = :firstGoal.Id AND Sequence__c = 6
        ];
        System.assertEquals(70, lastCheckpoint.Target_Weight__c, 'Adjusting the goal should rewrite the final checkpoint');
    }

    @IsTest
    static void testTwoActiveGoalsInOneInsert() {
        Fitness_Goal__c firstGoal = FitnessTestDataFactory.createGoal(80, 72, false);
        firstGoal.Name = 'First Of Pair';
        Fitness_Goal__c secondGoal = FitnessTestDataFactory.createGoal(90, 80, false);
        secondGoal.Name = 'Second Of Pair';

        Test.startTest();
        Database.SaveResult[] results = Database.insert(new List<Fitness_Goal__c>{ firstGoal, secondGoal }, false);
        Test.stopTest();

        System.assertEquals(true, results[0].isSuccess(), 'The first active goal in the save should succeed');
        System.assertEquals(false, results[1].isSuccess(), 'The second active goal in the same save should fail');
    }

    @IsTest
    static void testCurrentWeightDefaultsToStartWeight() {
        Fitness_Goal__c goal = FitnessTestDataFactory.createGoal(84.6, 75, false);
        goal.Current_Weight__c = null;

        Test.startTest();
        insert goal;
        Test.stopTest();

        Fitness_Goal__c saved = [SELECT Start_Weight__c, Current_Weight__c FROM Fitness_Goal__c WHERE Id = :goal.Id];
        System.assertEquals(84.6, saved.Current_Weight__c, 'Current_Weight__c should default to Start_Weight__c when blank');
    }
}