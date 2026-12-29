/**
 * Service class that rolls up the latest Weight_Log__c weight to Fitness_Goal__c.Current_Weight__c.
 */
public with sharing class FitnessGoalRollupService {
    /**
     * Recomputes Current_Weight__c on each Fitness_Goal__c from its most recent Weight_Log__c.
     */
    public static void refreshCurrentWeight(Set<Id> goalIds) {
        if (goalIds == null || goalIds.isEmpty()) {
            return;
        }

        Map<Id, Weight_Log__c> latestLogByGoal = new Map<Id, Weight_Log__c>();
        for (Weight_Log__c log : [
            SELECT Id, Fitness_Goal__c, Weight__c, Weight_Unit__c, Log_Date__c, CreatedDate
            FROM Weight_Log__c
            WHERE Fitness_Goal__c IN :goalIds
            WITH SYSTEM_MODE
            ORDER BY Log_Date__c DESC, CreatedDate DESC
        ]) {
            if (!latestLogByGoal.containsKey(log.Fitness_Goal__c)) {
                latestLogByGoal.put(log.Fitness_Goal__c, log);
            }
        }

        List<Fitness_Goal__c> goalsToUpdate = new List<Fitness_Goal__c>();
        for (Fitness_Goal__c goal : [
            SELECT Id, Start_Weight__c, Current_Weight__c, Weight_Unit__c
            FROM Fitness_Goal__c
            WHERE Id IN :goalIds
            WITH SYSTEM_MODE
        ]) {
            Weight_Log__c latest = latestLogByGoal.get(goal.Id);
            Decimal newWeight = (latest != null)
                ? FitnessLogRules.convert(latest.Weight__c, latest.Weight_Unit__c, goal.Weight_Unit__c)
                : goal.Start_Weight__c;
            if (goal.Current_Weight__c != newWeight) {
                goalsToUpdate.add(new Fitness_Goal__c(
                    Id = goal.Id,
                    Current_Weight__c = newWeight
                ));
            }
        }

        if (!goalsToUpdate.isEmpty()) {
            Database.update(goalsToUpdate, AccessLevel.SYSTEM_MODE);
        }
    }
}