@IsTest
public class FitnessTestDataFactory {
    public static Fitness_Goal__c createGoal(Decimal startWeight, Decimal targetWeight, Boolean doInsert) {
        Fitness_Goal__c goal = new Fitness_Goal__c(
            Name = 'Cut to Target Weight',
            Goal_Type__c = 'Weight Loss',
            Start_Weight__c = startWeight,
            Current_Weight__c = startWeight,
            Target_Weight__c = targetWeight,
            Weight_Unit__c = 'kg',
            Target_Date__c = Date.today().addDays(60),
            Daily_Calorie_Target__c = 2000,
            Active__c = true
        );
        if (doInsert) {
            insert goal;
        }
        return goal;
    }

    public static Food_Item__c createFoodItem(String name, Decimal calories, Decimal protein, Boolean doInsert) {
        Food_Item__c item = new Food_Item__c(
            Name = name,
            Serving_Unit__c = 'Piece',
            Serving_Size_Label__c = '1 large',
            Calories_Per_Serving__c = calories,
            Protein_Per_Serving_g__c = protein,
            Carbs_Per_Serving_g__c = 1,
            Fat_Per_Serving_g__c = 5,
            Active__c = true
        );
        if (doInsert) {
            insert item;
        }
        return item;
    }
}