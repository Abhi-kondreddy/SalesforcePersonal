trigger FitnessGoalTrigger on Fitness_Goal__c (before insert, before update, after insert, after update, after undelete) {
    if (Trigger.isBefore) {
        FitnessGoalTriggerHandler.handleBeforeSave(Trigger.new);
    } else if (Trigger.isUndelete) {
        FitnessLogRules.afterUndeleteGoals(Trigger.new);
    } else {
        FitnessMilestoneService.sync(Trigger.new, Trigger.isInsert ? null : Trigger.oldMap);
    }
}