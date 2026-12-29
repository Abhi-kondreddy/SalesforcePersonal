/**
 * Selector class for Fitness_Goal__c records.
 */
public with sharing class FitnessGoalSelector {
    /**
     * Returns the most recently modified active Fitness_Goal__c record, or null if none exists.
     */
    public static Fitness_Goal__c selectActiveGoal() {
        List<Fitness_Goal__c> goals = [
            SELECT Id, Name, Goal_Type__c, Start_Date__c, Target_Date__c,
                   Start_Weight__c, Current_Weight__c, Target_Weight__c, Weight_Unit__c,
                   Height_ft__c, Date_of_Birth__c, Sex__c, BMR__c,
                   Start_BMI__c, Target_BMI__c,
                   Start_Body_Fat_Percent__c, Target_Body_Fat_Percent__c,
                   Start_Muscle_Rate_Percent__c, Target_Muscle_Rate_Percent__c,
                   Daily_Calorie_Target__c, Daily_Protein_Target_g__c,
                   Daily_Cardio_Minutes_Target__c, Daily_Exercise_Minutes_Target__c,
                   Active__c, Weight_Remaining__c,
                   Goal_Progress_Percent__c, Goal_Status__c
            FROM Fitness_Goal__c
            WHERE Active__c = true
            WITH USER_MODE
            ORDER BY LastModifiedDate DESC
            LIMIT 1
        ];
        return goals.isEmpty() ? null : goals[0];
    }

    /**
     * Returns a specific Fitness_Goal__c record by Id, or null if not found.
     */
    public static Fitness_Goal__c selectById(Id goalId) {
        if (goalId == null) {
            return null;
        }
        List<Fitness_Goal__c> goals = [
            SELECT Id, Name, Goal_Type__c, Start_Date__c, Target_Date__c,
                   Start_Weight__c, Current_Weight__c, Target_Weight__c, Weight_Unit__c,
                   Height_ft__c, Date_of_Birth__c, Sex__c, BMR__c,
                   Start_BMI__c, Target_BMI__c,
                   Start_Body_Fat_Percent__c, Target_Body_Fat_Percent__c,
                   Start_Muscle_Rate_Percent__c, Target_Muscle_Rate_Percent__c,
                   Daily_Calorie_Target__c, Daily_Protein_Target_g__c,
                   Daily_Cardio_Minutes_Target__c, Daily_Exercise_Minutes_Target__c,
                   Active__c, Weight_Remaining__c,
                   Goal_Progress_Percent__c, Goal_Status__c
            FROM Fitness_Goal__c
            WHERE Id = :goalId
            WITH USER_MODE
            LIMIT 1
        ];
        return goals.isEmpty() ? null : goals[0];
    }
}