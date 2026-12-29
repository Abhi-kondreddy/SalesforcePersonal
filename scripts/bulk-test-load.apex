Date today = Date.today();
Date startDate = today.addDays(-179);
Integer chunkSize = 2000;

Fitness_Goal__c goal;
List<Fitness_Goal__c> existingGoals = [SELECT Id FROM Fitness_Goal__c WHERE Name = 'Bulk Test Cut' LIMIT 1];
if (existingGoals.isEmpty()) {
    goal = new Fitness_Goal__c(
        Name = 'Bulk Test Cut',
        Goal_Type__c = 'Weight Loss',
        Start_Date__c = startDate,
        Target_Date__c = today.addDays(90),
        Start_Weight__c = 90,
        Current_Weight__c = 90,
        Target_Weight__c = 75,
        Weight_Unit__c = 'kg',
        Start_BMI__c = 29,
        Target_BMI__c = 23,
        Start_Body_Fat_Percent__c = 26,
        Target_Body_Fat_Percent__c = 15,
        Start_Muscle_Rate_Percent__c = 36,
        Target_Muscle_Rate_Percent__c = 44,
        Daily_Calorie_Target__c = 2000,
        Daily_Protein_Target_g__c = 140,
        Daily_Cardio_Minutes_Target__c = 30,
        Daily_Exercise_Minutes_Target__c = 45,
        Active__c = true
    );
    insert goal;
} else {
    goal = existingGoals[0];
}

Integer foodItemCount = [SELECT COUNT() FROM Food_Item__c WHERE Name LIKE 'Bulk Test Food%'];
if (foodItemCount < 100) {
    List<String> units = new List<String>{ 'Piece', 'Portion', 'Bowl', 'Cup', 'Scoop' };
    List<String> baseUnits = new List<String>{ 'piece', 'g', 'g', 'ml', 'g' };
    List<Food_Item__c> newFoods = new List<Food_Item__c>();
    for (Integer i = foodItemCount + 1; i <= 100; i++) {
        Integer unitIndex = Math.mod(i, 5);
        newFoods.add(new Food_Item__c(
            Name = 'Bulk Test Food ' + i,
            Serving_Unit__c = units[unitIndex],
            Base_Quantity__c = unitIndex == 0 ? 1 : 100,
            Base_Unit__c = baseUnits[unitIndex],
            Serving_Size_Label__c = 'Bulk Test',
            Calories_Per_Serving__c = 80 + i,
            Protein_Per_Serving_g__c = 8,
            Carbs_Per_Serving_g__c = 14,
            Fat_Per_Serving_g__c = 4,
            Active__c = true
        ));
    }
    insert newFoods;
    foodItemCount = 100;
}

if ([SELECT COUNT() FROM Food_Log__c WHERE Log_Date__c = :today AND Notes__c = 'Bulk Test'] == 0) {
    List<Food_Item__c> sampleFoods = [SELECT Id FROM Food_Item__c WHERE Name LIKE 'Bulk Test Food%' ORDER BY Name LIMIT 4];
    List<String> todayMeals = new List<String>{ 'Breakfast', 'Lunch', 'Dinner', 'Snack' };
    List<Decimal> todayCalories = new List<Decimal>{ 420, 650, 580, 180 };
    List<Decimal> todayProtein = new List<Decimal>{ 28, 42, 36, 12 };
    List<Food_Log__c> meals = new List<Food_Log__c>();
    for (Integer i = 0; i < sampleFoods.size(); i++) {
        meals.add(new Food_Log__c(
            Fitness_Goal__c = goal.Id,
            Food_Item__c = sampleFoods[i].Id,
            Log_Date__c = today,
            Meal_Type__c = todayMeals[i],
            Quantity__c = 1,
            Serving_Unit__c = 'Portion',
            Calories__c = todayCalories[i],
            Protein_g__c = todayProtein[i],
            Carbs_g__c = 30,
            Fat_g__c = 10,
            Notes__c = 'Bulk Test'
        ));
    }
    insert meals;
}
if ([SELECT COUNT() FROM Cardio_Log__c WHERE Log_Date__c = :today AND Notes__c = 'Bulk Test'] == 0) {
    insert new List<Cardio_Log__c>{
        new Cardio_Log__c(Fitness_Goal__c = goal.Id, Log_Date__c = today, Activity_Type__c = 'Walking', Duration_Minutes__c = 20, Distance__c = 2, Distance_Unit__c = 'km', Calories_Burned__c = 110, Notes__c = 'Bulk Test'),
        new Cardio_Log__c(Fitness_Goal__c = goal.Id, Log_Date__c = today, Activity_Type__c = 'Running', Duration_Minutes__c = 25, Distance__c = 4, Distance_Unit__c = 'km', Calories_Burned__c = 280, Notes__c = 'Bulk Test')
    };
}
if ([SELECT COUNT() FROM Exercise_Log__c WHERE Log_Date__c = :today AND Notes__c = 'Bulk Test'] == 0) {
    insert new Exercise_Log__c(
        Fitness_Goal__c = goal.Id,
        Log_Date__c = today,
        Focus_Group__c = 'Full Body',
        Duration_Minutes__c = 45,
        Calories_Burned__c = 300,
        Intensity__c = 'Moderate',
        Location__c = 'Gym',
        Notes__c = 'Bulk Test'
    );
}
if ([SELECT COUNT() FROM Weight_Log__c WHERE Log_Date__c = :today AND Notes__c = 'Bulk Test'] == 0) {
    insert new Weight_Log__c(
        Fitness_Goal__c = goal.Id,
        Log_Date__c = today,
        Weight__c = 82.5,
        BMI__c = 26.1,
        Body_Fat_Percent__c = 21.4,
        Muscle_Rate_Percent__c = 40.2,
        Notes__c = 'Bulk Test'
    );
}

List<Food_Item__c> foods = [SELECT Id FROM Food_Item__c WHERE Name LIKE 'Bulk Test Food%' ORDER BY Name];
Integer foodCount = [SELECT COUNT() FROM Food_Log__c WHERE Notes__c = 'Bulk Test'];
Integer cardioCount = [SELECT COUNT() FROM Cardio_Log__c WHERE Notes__c = 'Bulk Test'];
Integer exerciseCount = [SELECT COUNT() FROM Exercise_Log__c WHERE Notes__c = 'Bulk Test'];
Integer weightCount = [SELECT COUNT() FROM Weight_Log__c WHERE Notes__c = 'Bulk Test'];
List<String> meals = new List<String>{ 'Breakfast', 'Lunch', 'Dinner', 'Snack' };
List<String> activities = new List<String>{ 'Running', 'Walking', 'Cycling', 'Swimming', 'HIIT', 'Rowing' };
List<String> groups = new List<String>{ 'Chest', 'Back', 'Legs', 'Shoulders', 'Arms', 'Core', 'Full Body' };

if (foodCount < 40000) {
    Integer toAdd = Math.min(chunkSize, 40000 - foodCount);
    List<Food_Log__c> rows = new List<Food_Log__c>();
    for (Integer i = 0; i < toAdd; i++) {
        Integer sequence = foodCount + i;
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
    foodCount += toAdd;
} else if (cardioCount < 15000) {
    Integer toAdd = Math.min(chunkSize, 15000 - cardioCount);
    List<Cardio_Log__c> rows = new List<Cardio_Log__c>();
    for (Integer i = 0; i < toAdd; i++) {
        Integer sequence = cardioCount + i;
        rows.add(new Cardio_Log__c(
            Fitness_Goal__c = goal.Id,
            Log_Date__c = startDate.addDays(Math.mod(sequence, 179)),
            Activity_Type__c = activities[Math.mod(sequence, activities.size())],
            Duration_Minutes__c = 15 + Math.mod(sequence, 50),
            Distance__c = 1 + Math.mod(sequence, 12),
            Distance_Unit__c = 'km',
            Calories_Burned__c = 80 + Math.mod(sequence, 400),
            Notes__c = 'Bulk Test'
        ));
    }
    insert rows;
    cardioCount += toAdd;
} else if (exerciseCount < 8000) {
    Integer toAdd = Math.min(chunkSize, 8000 - exerciseCount);
    List<Exercise_Log__c> rows = new List<Exercise_Log__c>();
    for (Integer i = 0; i < toAdd; i++) {
        Integer sequence = exerciseCount + i;
        rows.add(new Exercise_Log__c(
            Fitness_Goal__c = goal.Id,
            Log_Date__c = startDate.addDays(Math.mod(sequence, 179)),
            Focus_Group__c = groups[Math.mod(sequence, groups.size())],
            Duration_Minutes__c = 20 + Math.mod(sequence, 50),
            Calories_Burned__c = 100 + Math.mod(sequence, 350),
            Intensity__c = Math.mod(sequence, 3) == 0 ? 'High' : 'Moderate',
            Location__c = Math.mod(sequence, 2) == 0 ? 'Gym' : 'Home',
            Notes__c = 'Bulk Test'
        ));
    }
    insert rows;
    exerciseCount += toAdd;
} else if (weightCount < 2000) {
    Integer toAdd = Math.min(500, 2000 - weightCount);
    List<Weight_Log__c> rows = new List<Weight_Log__c>();
    for (Integer i = 0; i < toAdd; i++) {
        Integer sequence = weightCount + i;
        rows.add(new Weight_Log__c(
            Fitness_Goal__c = goal.Id,
            Log_Date__c = startDate.addDays(Math.mod(sequence, 178)),
            Weight__c = 90 - (Math.mod(sequence, 80) * 0.1),
            BMI__c = 29 - (Math.mod(sequence, 40) * 0.1),
            Body_Fat_Percent__c = 26 - (Math.mod(sequence, 50) * 0.1),
            Muscle_Rate_Percent__c = 36 + (Math.mod(sequence, 40) * 0.1),
            Notes__c = 'Bulk Test'
        ));
    }
    insert rows;
    weightCount += toAdd;
}

Integer total = foodCount + cardioCount + exerciseCount + weightCount + foodItemCount + 1;
System.debug('BULK food=' + foodCount + ' cardio=' + cardioCount + ' exercise=' + exerciseCount + ' weight=' + weightCount + ' total=' + total);
if (foodCount >= 40000 && cardioCount >= 15000 && exerciseCount >= 8000 && weightCount >= 2000) {
    System.debug('BULK_DONE');
}
