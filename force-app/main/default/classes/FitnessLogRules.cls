/**
 * Before-save rules for food and weight logs, however they are created: links new logs to the active goal,
 * recalculates food nutrition from the food item, and records the unit each weigh-in was taken in.
 */
public with sharing class FitnessLogRules {
    public static final Decimal LBS_PER_KG = 2.20462;

    /**
     * @param rows Trigger.new.
     * @param oldMap Trigger.oldMap. Null on insert.
     */
    public static void beforeSaveFood(List<Food_Log__c> rows, Map<Id, Food_Log__c> oldMap) {
        Fitness_Goal__c goal = oldMap == null ? FitnessGoalSelector.selectActiveGoal() : null;
        Set<Id> itemIds = new Set<Id>();
        List<Food_Log__c> recalc = new List<Food_Log__c>();
        for (Food_Log__c row : rows) {
            Food_Log__c old = oldMap?.get(row.Id);
            if (old == null && row.Fitness_Goal__c == null && goal != null) {
                row.Fitness_Goal__c = goal.Id;
            }
            Boolean needsNutrition = old == null
                ? row.Calories__c == null
                : row.Quantity__c != old.Quantity__c || row.Food_Item__c != old.Food_Item__c;
            if (row.Food_Item__c != null && needsNutrition) {
                itemIds.add(row.Food_Item__c);
                recalc.add(row);
            }
        }
        if (recalc.isEmpty()) {
            return;
        }
        Map<Id, Food_Item__c> items = new Map<Id, Food_Item__c>([
            SELECT Id, Calories_Per_Serving__c, Protein_Per_Serving_g__c, Carbs_Per_Serving_g__c, Fat_Per_Serving_g__c, Serving_Unit__c
            FROM Food_Item__c
            WHERE Id IN :itemIds
            WITH SYSTEM_MODE
        ]);
        for (Food_Log__c row : recalc) {
            Food_Item__c item = items.get(row.Food_Item__c);
            Decimal quantity = row.Quantity__c == null ? 1 : row.Quantity__c;
            row.Calories__c = scaled(item.Calories_Per_Serving__c, quantity);
            row.Protein_g__c = scaled(item.Protein_Per_Serving_g__c, quantity);
            row.Carbs_g__c = scaled(item.Carbs_Per_Serving_g__c, quantity);
            row.Fat_g__c = scaled(item.Fat_Per_Serving_g__c, quantity);
            if (String.isBlank(row.Serving_Unit__c)) {
                row.Serving_Unit__c = item.Serving_Unit__c;
            }
        }
    }

    /**
     * @param rows Weight logs being inserted.
     */
    public static void beforeInsertWeight(List<Weight_Log__c> rows) {
        Fitness_Goal__c active = FitnessGoalSelector.selectActiveGoal();
        Set<Id> goalIds = new Set<Id>();
        for (Weight_Log__c row : rows) {
            if (row.Fitness_Goal__c == null && active != null) {
                row.Fitness_Goal__c = active.Id;
            }
            if (row.Fitness_Goal__c != null) {
                goalIds.add(row.Fitness_Goal__c);
            }
        }
        Map<Id, Fitness_Goal__c> goals = new Map<Id, Fitness_Goal__c>([
            SELECT Id, Weight_Unit__c FROM Fitness_Goal__c WHERE Id IN :goalIds WITH SYSTEM_MODE
        ]);
        for (Weight_Log__c row : rows) {
            if (String.isBlank(row.Weight_Unit__c)) {
                Fitness_Goal__c goal = goals.get(row.Fitness_Goal__c);
                row.Weight_Unit__c = goal?.Weight_Unit__c ?? 'kg';
            }
        }
    }

    /**
     * @param weight Weight as logged.
     * @param fromUnit Unit it was logged in. Blank means the target unit.
     * @param toUnit Unit to convert to.
     * @return The weight in the target unit.
     */
    public static Decimal convert(Decimal weight, String fromUnit, String toUnit) {
        if (weight == null || String.isBlank(fromUnit) || String.isBlank(toUnit) || fromUnit == toUnit) {
            return weight;
        }
        Decimal converted = fromUnit == 'kg' ? weight * LBS_PER_KG : weight / LBS_PER_KG;
        return converted.setScale(1, System.RoundingMode.HALF_UP);
    }

    /**
     * Keeps one active goal after an undelete: a restored goal that was active is switched off when another goal is
     * already active.
     *
     * @param restored Undeleted goals.
     */
    public static void afterUndeleteGoals(List<Fitness_Goal__c> restored) {
        Set<Id> restoredActive = new Set<Id>();
        for (Fitness_Goal__c goal : restored) {
            if (goal.Active__c == true) {
                restoredActive.add(goal.Id);
            }
        }
        if (restoredActive.isEmpty()) {
            return;
        }
        Boolean otherActive = [
            SELECT COUNT() FROM Fitness_Goal__c WHERE Active__c = TRUE AND Id NOT IN :restoredActive WITH SYSTEM_MODE
        ] > 0;
        List<Fitness_Goal__c> updates = new List<Fitness_Goal__c>();
        Boolean keepFirst = !otherActive;
        for (Id goalId : restoredActive) {
            if (keepFirst) {
                keepFirst = false;
                continue;
            }
            updates.add(new Fitness_Goal__c(Id = goalId, Active__c = false));
        }
        Database.update(updates, AccessLevel.SYSTEM_MODE);
    }

    private static Decimal scaled(Decimal perServing, Decimal quantity) {
        return ((perServing ?? 0) * quantity).setScale(1, System.RoundingMode.HALF_UP);
    }
}