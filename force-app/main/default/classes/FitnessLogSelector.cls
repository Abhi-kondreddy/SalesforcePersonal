/**
 * Selector class for Food_Item__c, Food_Log__c, Cardio_Log__c, Exercise_Log__c, and Weight_Log__c.
 */
public with sharing class FitnessLogSelector {
    public static List<Food_Category__c> selectActiveFoodCategories() {
        return [
            SELECT Id, Name, Sort_Order__c, Active__c
            FROM Food_Category__c
            WHERE Active__c = true
            WITH USER_MODE
            ORDER BY Sort_Order__c ASC NULLS LAST, Name ASC
            LIMIT 200
        ];
    }

    public static List<Food_Item__c> selectActiveFoodItems() {
        return [
            SELECT Id, Name, Food_Category__c, Food_Category__r.Name,
                   Serving_Unit__c, Base_Quantity__c, Base_Unit__c,
                   Serving_Size_Label__c, Calories_Per_Serving__c, Protein_Per_Serving_g__c,
                   Carbs_Per_Serving_g__c, Fat_Per_Serving_g__c, Active__c
            FROM Food_Item__c
            WHERE Active__c = true
            WITH USER_MODE
            ORDER BY Food_Category__r.Sort_Order__c ASC NULLS LAST, Name ASC
            LIMIT 2000
        ];
    }

    public static Food_Item__c selectFoodItemById(Id foodItemId) {
        if (foodItemId == null) {
            return null;
        }
        List<Food_Item__c> items = [
            SELECT Id, Name, Food_Category__c, Food_Category__r.Name,
                   Serving_Unit__c, Base_Quantity__c, Base_Unit__c,
                   Serving_Size_Label__c, Calories_Per_Serving__c, Protein_Per_Serving_g__c,
                   Carbs_Per_Serving_g__c, Fat_Per_Serving_g__c
            FROM Food_Item__c
            WHERE Id = :foodItemId
            WITH USER_MODE
            LIMIT 1
        ];
        return items.isEmpty() ? null : items[0];
    }

    public static List<Food_Log__c> selectRecentFoodLogs(Integer limitCount) {
        Integer rowLimit = (limitCount == null || limitCount <= 0) ? 10 : Math.min(limitCount, 200);
        return [
            SELECT Id, Name, Log_Date__c, Meal_Type__c, Food_Item__c, Food_Item__r.Name, Custom_Food_Name__c,
                   Quantity__c, Serving_Unit__c, Calories__c, Protein_g__c,
                   Carbs_g__c, Fat_g__c, Notes__c
            FROM Food_Log__c
            WITH USER_MODE
            ORDER BY Log_Date__c DESC, CreatedDate DESC
            LIMIT :rowLimit
        ];
    }

    public static List<Food_Log__c> selectFoodLogsInRange(Date startDate, Date endDate) {
        return [
            SELECT Id, Name, Log_Date__c, Meal_Type__c, Food_Item__c, Food_Item__r.Name, Custom_Food_Name__c,
                   Quantity__c, Serving_Unit__c, Calories__c, Protein_g__c,
                   Carbs_g__c, Fat_g__c, Notes__c
            FROM Food_Log__c
            WHERE Log_Date__c >= :startDate AND Log_Date__c <= :endDate
            WITH USER_MODE
            ORDER BY Log_Date__c DESC, CreatedDate DESC
            LIMIT 1000
        ];
    }

    public static List<Cardio_Log__c> selectRecentCardioLogs(Integer limitCount) {
        Integer rowLimit = (limitCount == null || limitCount <= 0) ? 10 : Math.min(limitCount, 200);
        return [
            SELECT Id, Name, Log_Date__c, Activity_Type__c, Duration_Minutes__c,
                   Distance__c, Distance_Unit__c, Calories_Burned__c, Notes__c
            FROM Cardio_Log__c
            WITH USER_MODE
            ORDER BY Log_Date__c DESC, CreatedDate DESC
            LIMIT :rowLimit
        ];
    }

    public static List<Cardio_Log__c> selectCardioLogsInRange(Date startDate, Date endDate) {
        return [
            SELECT Id, Name, Log_Date__c, Activity_Type__c, Duration_Minutes__c,
                   Distance__c, Distance_Unit__c, Calories_Burned__c, Notes__c
            FROM Cardio_Log__c
            WHERE Log_Date__c >= :startDate AND Log_Date__c <= :endDate
            WITH USER_MODE
            ORDER BY Log_Date__c DESC, CreatedDate DESC
            LIMIT 1000
        ];
    }

    public static List<Exercise_Log__c> selectRecentExerciseLogs(Integer limitCount) {
        Integer rowLimit = (limitCount == null || limitCount <= 0) ? 10 : Math.min(limitCount, 200);
        return [
            SELECT Id, Name, Log_Date__c, Focus_Group__c, Duration_Minutes__c,
                   Calories_Burned__c, Intensity__c, Location__c, Notes__c
            FROM Exercise_Log__c
            WITH USER_MODE
            ORDER BY Log_Date__c DESC, CreatedDate DESC
            LIMIT :rowLimit
        ];
    }

    public static List<Exercise_Log__c> selectExerciseLogsInRange(Date startDate, Date endDate) {
        return [
            SELECT Id, Name, Log_Date__c, Focus_Group__c, Duration_Minutes__c,
                   Calories_Burned__c, Intensity__c, Location__c, Notes__c
            FROM Exercise_Log__c
            WHERE Log_Date__c >= :startDate AND Log_Date__c <= :endDate
            WITH USER_MODE
            ORDER BY Log_Date__c DESC, CreatedDate DESC
            LIMIT 1000
        ];
    }

    public static List<Weight_Log__c> selectRecentWeightLogs(Integer limitCount) {
        Integer rowLimit = (limitCount == null || limitCount <= 0) ? 10 : Math.min(limitCount, 200);
        return inGoalUnits([
            SELECT Id, Name, Fitness_Goal__c, Log_Date__c, Weight__c, BMI__c,
                   Body_Fat_Percent__c, Muscle_Rate_Percent__c, Notes__c, Weight_Unit__c, Fitness_Goal__r.Weight_Unit__c
            FROM Weight_Log__c
            WITH USER_MODE
            ORDER BY Log_Date__c DESC, CreatedDate DESC
            LIMIT :rowLimit
        ]);
    }

    public static List<Weight_Log__c> selectWeightLogsInRange(Date startDate, Date endDate) {
        return inGoalUnits([
            SELECT Id, Name, Fitness_Goal__c, Log_Date__c, Weight__c, BMI__c,
                   Body_Fat_Percent__c, Muscle_Rate_Percent__c, Notes__c, Weight_Unit__c, Fitness_Goal__r.Weight_Unit__c
            FROM Weight_Log__c
            WHERE Log_Date__c >= :startDate AND Log_Date__c <= :endDate
            WITH USER_MODE
            ORDER BY Log_Date__c DESC, CreatedDate DESC
            LIMIT 1000
        ]);
    }

    public static List<Weight_Log__c> selectWeightLogsForGoal(Id goalId) {
        return inGoalUnits([
            SELECT Id, Name, Fitness_Goal__c, Log_Date__c, Weight__c, BMI__c,
                   Body_Fat_Percent__c, Muscle_Rate_Percent__c, Notes__c, Weight_Unit__c, Fitness_Goal__r.Weight_Unit__c
            FROM Weight_Log__c
            WHERE Fitness_Goal__c = :goalId
            WITH USER_MODE
            ORDER BY Log_Date__c ASC, CreatedDate ASC
            LIMIT 1000
        ]);
    }

    public static List<Food_Log__c> selectFoodLogsForGoal(Id goalId, Date startDate, Date endDate) {
        return [
            SELECT Id, Log_Date__c, Calories__c, Protein_g__c
            FROM Food_Log__c
            WHERE Fitness_Goal__c = :goalId
            AND Log_Date__c >= :startDate
            AND Log_Date__c <= :endDate
            WITH USER_MODE
            LIMIT 2000
        ];
    }

    public static List<Cardio_Log__c> selectCardioLogsForGoal(Id goalId, Date startDate, Date endDate) {
        return [
            SELECT Id, Log_Date__c, Duration_Minutes__c
            FROM Cardio_Log__c
            WHERE Fitness_Goal__c = :goalId
            AND Log_Date__c >= :startDate
            AND Log_Date__c <= :endDate
            WITH USER_MODE
            LIMIT 2000
        ];
    }

    public static List<Exercise_Log__c> selectExerciseLogsForGoal(Id goalId, Date startDate, Date endDate) {
        return [
            SELECT Id, Log_Date__c, Duration_Minutes__c
            FROM Exercise_Log__c
            WHERE Fitness_Goal__c = :goalId
            AND Log_Date__c >= :startDate
            AND Log_Date__c <= :endDate
            WITH USER_MODE
            LIMIT 2000
        ];
    }

    /**
     * Converts each weigh-in to its goal's unit in memory, so logs taken before a unit change still chart correctly.
     */
    private static List<Weight_Log__c> inGoalUnits(List<Weight_Log__c> logs) {
        for (Weight_Log__c log : logs) {
            if (log.Fitness_Goal__r != null) {
                log.Weight__c = FitnessLogRules.convert(log.Weight__c, log.Weight_Unit__c, log.Fitness_Goal__r.Weight_Unit__c);
            }
        }
        return logs;
    }
}