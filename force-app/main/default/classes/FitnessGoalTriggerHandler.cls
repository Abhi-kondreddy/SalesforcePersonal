/**
 * Ensures only one Fitness Goal can be active at a time.
 */
public with sharing class FitnessGoalTriggerHandler {
    public static final String ACTIVE_GOAL_ERROR =
        'Only one Fitness Goal can be active. Deactivate the current goal before activating this one.';

    public static void handleBeforeSave(List<Fitness_Goal__c> newList) {
        List<Fitness_Goal__c> activeInTransaction = new List<Fitness_Goal__c>();
        Set<Id> activeIdsInTransaction = new Set<Id>();
        Set<Id> ownerIds = new Set<Id>();
        for (Fitness_Goal__c goal : newList) {
            if (goal.Current_Weight__c == null && goal.Start_Weight__c != null) {
                goal.Current_Weight__c = goal.Start_Weight__c;
            }
            if (goal.Active__c == true) {
                activeInTransaction.add(goal);
                ownerIds.add(goal.OwnerId != null ? goal.OwnerId : UserInfo.getUserId());
                if (goal.Id != null) {
                    activeIdsInTransaction.add(goal.Id);
                }
            }
        }
        if (activeInTransaction.isEmpty()) {
            return;
        }

        Set<Id> ownersWithActiveGoal = new Set<Id>();
        for (Fitness_Goal__c existing : [
            SELECT Id, OwnerId
            FROM Fitness_Goal__c
            WHERE Active__c = true
            AND OwnerId IN :ownerIds
            AND Id NOT IN :activeIdsInTransaction
        ]) {
            ownersWithActiveGoal.add(existing.OwnerId);
        }

        for (Fitness_Goal__c goal : activeInTransaction) {
            Id ownerId = goal.OwnerId != null ? goal.OwnerId : UserInfo.getUserId();
            if (!ownersWithActiveGoal.contains(ownerId)) {
                ownersWithActiveGoal.add(ownerId);
                continue;
            }
            goal.Active__c.addError(ACTIVE_GOAL_ERROR);
        }
    }
}