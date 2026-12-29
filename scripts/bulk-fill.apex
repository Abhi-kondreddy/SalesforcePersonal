Fitness_Goal__c goal = [SELECT Id FROM Fitness_Goal__c WHERE Name = 'Bulk Test Cut' LIMIT 1];
List<Food_Item__c> foods = [SELECT Id FROM Food_Item__c WHERE Name LIKE 'Bulk Test Food%' ORDER BY Name LIMIT 100];
Integer existing = [SELECT COUNT() FROM Food_Log__c WHERE Notes__c = 'Bulk Test'];
Date startDate = Date.today().addDays(-179);
List<String> meals = new List<String>{ 'Breakfast', 'Lunch', 'Dinner', 'Snack' };
List<Food_Log__c> rows = new List<Food_Log__c>();
for (Integer i = 0; i < 5000; i++) {
    Integer sequence = existing + i;
    rows.add(new Food_Log__c(
        Fitness_Goal__c = goal.Id,
        Food_Item__c = foods[Math.mod(sequence, foods.size())].Id,
        Log_Date__c = startDate.addDays(Math.mod(sequence, 179)),
        Meal_Type__c = meals[Math.mod(sequence, 4)],
        Quantity__c = 1,
        Serving_Unit__c = 'Portion',
        Calories__c = 250 + Math.mod(sequence, 400),
        Protein_g__c = 15 + Math.mod(sequence, 30),
        Carbs_g__c = 20 + Math.mod(sequence, 50),
        Fat_g__c = 5 + Math.mod(sequence, 15),
        Notes__c = 'Bulk Test'
    ));
}
insert rows;
System.debug('ADDED=5000 FOOD_TOTAL=' + (existing + 5000));
