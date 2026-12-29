/**
 * Test data for personal to-dos and the active fitness goal they score against.
 */
@isTest
public class ToDoTestDataFactory {
    /**
     * Gives the running user field access for the new to-do objects during tests.
     */
    public static void grantAccess() {
        List<PermissionSet> accessSets = [
            SELECT Id
            FROM PermissionSet
            WHERE Name = 'Main_App_User'
            LIMIT 1
        ];
        if (accessSets.isEmpty()) {
            return;
        }
        Id userId = UserInfo.getUserId();
        Id permissionSetId = accessSets[0].Id;
        Integer assigned = [
            SELECT COUNT()
            FROM PermissionSetAssignment
            WHERE AssigneeId = :userId AND PermissionSetId = :permissionSetId
        ];
        if (assigned == 0) {
            insert new PermissionSetAssignment(AssigneeId = userId, PermissionSetId = permissionSetId);
        }
    }

    /**
     * @param name To-do title.
     * @param type Type__c value.
     * @param subType Sub_Type__c value.
     * @param doInsert Whether to insert the record.
     * @return A manual to-do in New status.
     */
    public static To_Do__c createManual(String name, String type, String subType, Boolean doInsert) {
        To_Do__c row = new To_Do__c(
            Name = name,
            Type__c = type,
            Sub_Type__c = subType,
            Status__c = ToDoConstants.STATUS_NEW,
            Source__c = ToDoConstants.SOURCE_MANUAL
        );
        if (doInsert) {
            Database.insert(row, AccessLevel.SYSTEM_MODE);
        }
        return row;
    }

    /**
     * @param name To-do title.
     * @param prioritySince Date it joined the priority list.
     * @return An open priority to-do.
     */
    public static To_Do__c createPriority(String name, Date prioritySince) {
        To_Do__c row = new To_Do__c(
            Name = name,
            Type__c = 'Work',
            Sub_Type__c = 'Learning',
            Status__c = ToDoConstants.STATUS_PRIORITIZED,
            Source__c = ToDoConstants.SOURCE_MANUAL,
            Is_Priority__c = true,
            Priority_Since__c = prioritySince,
            Priority_Level__c = 'High'
        );
        Database.insert(row, AccessLevel.SYSTEM_MODE);
        return row;
    }

    /**
     * @param goalType Weight Loss, Weight Gain, or Maintenance.
     * @param calorieTarget Daily calorie target. Other daily targets use the standard personal defaults.
     * @return The inserted active goal.
     */
    public static Fitness_Goal__c createGoal(String goalType, Decimal calorieTarget) {
        Fitness_Goal__c goal = new Fitness_Goal__c(
            Name = 'Daily Goal',
            Goal_Type__c = goalType,
            Start_Weight__c = 80,
            Target_Weight__c = goalType == 'Weight Gain' ? 85 : 75,
            Weight_Unit__c = 'kg',
            Active__c = true,
            Daily_Calorie_Target__c = calorieTarget,
            Daily_Protein_Target_g__c = 150,
            Daily_Cardio_Minutes_Target__c = 30,
            Daily_Exercise_Minutes_Target__c = 20
        );
        Database.insert(goal, AccessLevel.SYSTEM_MODE);
        return goal;
    }

    /**
     * @param activityDate Log date.
     * @param calories Calories on the log.
     * @param protein Protein grams on the log.
     */
    public static void logFood(Date activityDate, Decimal calories, Decimal protein) {
        Database.insert(
            new Food_Log__c(
                Log_Date__c = activityDate,
                Meal_Type__c = 'Lunch',
                Quantity__c = 1,
                Calories__c = calories,
                Protein_g__c = protein,
                Custom_Food_Name__c = 'Test meal'
            ),
            AccessLevel.SYSTEM_MODE
        );
    }
}