@IsTest
private class FitnessGoalRollupServiceTest {
    @IsTest
    static void testWeightLogRollupInsertUpdateDelete() {
        Fitness_Goal__c goal = FitnessTestDataFactory.createGoal(85.0, 75.0, true);

        Weight_Log__c older = new Weight_Log__c(
            Fitness_Goal__c = goal.Id,
            Log_Date__c = Date.today().addDays(-2),
            Weight__c = 84.0,
            BMI__c = 26.2,
            Body_Fat_Percent__c = 22.0,
            Muscle_Rate_Percent__c = 41.0
        );
        Weight_Log__c newer = new Weight_Log__c(
            Fitness_Goal__c = goal.Id,
            Log_Date__c = Date.today(),
            Weight__c = 82.5,
            BMI__c = 25.8,
            Body_Fat_Percent__c = 21.4,
            Muscle_Rate_Percent__c = 41.5
        );

        Test.startTest();
        insert new List<Weight_Log__c>{ older, newer };
        Fitness_Goal__c afterInsert = [SELECT Current_Weight__c, Weight_Remaining__c FROM Fitness_Goal__c WHERE Id = :goal.Id];
        System.assertEquals(82.5, afterInsert.Current_Weight__c, 'Current weight should match latest log');
        System.assertEquals(7.5, afterInsert.Weight_Remaining__c, 'Remaining weight should be 7.5');

        newer.Weight__c = 81.5;
        update newer;
        Fitness_Goal__c afterUpdate = [SELECT Current_Weight__c FROM Fitness_Goal__c WHERE Id = :goal.Id];
        System.assertEquals(81.5, afterUpdate.Current_Weight__c, 'Current weight should reflect updated latest log');

        delete newer;
        Fitness_Goal__c afterDelete = [SELECT Current_Weight__c FROM Fitness_Goal__c WHERE Id = :goal.Id];
        System.assertEquals(84.0, afterDelete.Current_Weight__c, 'Deleting latest log should fall back to older log');
        Test.stopTest();
    }
}