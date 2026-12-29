/**
 * Trigger handler for Weight_Log__c. Keeps Fitness_Goal__c.Current_Weight__c synchronized.
 */
public with sharing class WeightLogTriggerHandler {
    public static void handleAfterInsert(List<Weight_Log__c> newList) {
        Set<Id> goalIds = collectGoalIds(newList);
        FitnessGoalRollupService.refreshCurrentWeight(goalIds);
    }

    public static void handleAfterUpdate(List<Weight_Log__c> newList, Map<Id, Weight_Log__c> oldMap) {
        Set<Id> goalIds = new Set<Id>();
        for (Weight_Log__c log : newList) {
            Weight_Log__c oldLog = oldMap.get(log.Id);
            if (log.Fitness_Goal__c != oldLog.Fitness_Goal__c
                || log.Weight__c != oldLog.Weight__c
                || log.Log_Date__c != oldLog.Log_Date__c) {
                if (log.Fitness_Goal__c != null) {
                    goalIds.add(log.Fitness_Goal__c);
                }
                if (oldLog.Fitness_Goal__c != null) {
                    goalIds.add(oldLog.Fitness_Goal__c);
                }
            }
        }
        FitnessGoalRollupService.refreshCurrentWeight(goalIds);
    }

    public static void handleAfterDelete(List<Weight_Log__c> oldList) {
        Set<Id> goalIds = collectGoalIds(oldList);
        FitnessGoalRollupService.refreshCurrentWeight(goalIds);
    }

    public static void handleAfterUndelete(List<Weight_Log__c> newList) {
        Set<Id> goalIds = collectGoalIds(newList);
        FitnessGoalRollupService.refreshCurrentWeight(goalIds);
    }

    private static Set<Id> collectGoalIds(List<Weight_Log__c> logs) {
        Set<Id> goalIds = new Set<Id>();
        if (logs == null) {
            return goalIds;
        }
        for (Weight_Log__c log : logs) {
            if (log.Fitness_Goal__c != null) {
                goalIds.add(log.Fitness_Goal__c);
            }
        }
        return goalIds;
    }
}