@IsTest
private class FitnessTrackerControllerTest {
    @IsTest
    static void testFullLoggingAndAnalysisFlow() {
        Fitness_Goal__c goal = FitnessTestDataFactory.createGoal(80.0, 72.0, false);
        goal.Height_ft__c = 5.75;
        goal.Date_of_Birth__c = Date.today().addYears(-30);
        goal.Sex__c = 'Male';
        insert goal;

        Test.startTest();
        Food_Category__c protein = FitnessTrackerController.createFoodCategory('Protein');
        Food_Category__c sameProtein = FitnessTrackerController.createFoodCategory('Protein');
        System.assertEquals(protein.Id, sameProtein.Id, 'A repeated category name should reuse the existing category');

        Food_Item__c egg = FitnessTrackerController.createFoodItem(
            'Boiled Egg', protein.Id, 'Piece', '1 large egg', 78, 6.3, 0.6, 5.3
        );
        System.assertNotEquals(null, egg.Id);
        System.assertEquals(protein.Id, egg.Food_Category__c);

        Food_Log__c foodLog = FitnessTrackerController.logFood(
            egg.Id, 3, 'Piece', 'Breakfast', Date.today(), 'Post workout'
        );
        System.assertEquals(234.0, foodLog.Calories__c, 'Calories should be 3 * 78');
        System.assertEquals(18.9, foodLog.Protein_g__c, 'Protein should be 3 * 6.3');

        Food_Log__c adhocLog = FitnessTrackerController.logAdhocFood(
            'Restaurant Biryani', 650, 28, 75, 22, 1, 'Plate', 'Dinner', Date.today(), 'One-off meal'
        );
        System.assertEquals('Restaurant Biryani', adhocLog.Custom_Food_Name__c);
        System.assertEquals(650.0, adhocLog.Calories__c);

        Cardio_Log__c cardioLog = FitnessTrackerController.logCardio(
            'Running', 30, 5.0, 'km', 320, Date.today(), 'Morning run'
        );
        System.assertNotEquals(null, cardioLog.Id);

        Exercise_Log__c exerciseLog = FitnessTrackerController.logExercise(
            new List<String>{ 'Chest', 'Arms' }, 45, 250, 'High', 'Gym', Date.today(), 'Upper body session'
        );
        System.assertNotEquals(null, exerciseLog.Id);

        Weight_Log__c weightLog = FitnessTrackerController.logWeight(
            78.5, 24.5, 19.2, 43.1, Date.today(), 'Morning weigh-in'
        );
        System.assertNotEquals(null, weightLog.Id);

        FitnessTrackerController.TrackerSnapshotDTO snapshot = FitnessTrackerController.getTrackerSnapshot(Date.today());
        System.assertEquals(goal.Id, snapshot.activeGoal.Id);
        System.assertEquals(30, snapshot.todayCardioMinutes);
        System.assertEquals(45, snapshot.todayExerciseMinutes);
        System.assertEquals(78.5, snapshot.activeGoal.Current_Weight__c);
        System.assertEquals(884.0, snapshot.todayCaloriesIn);
        System.assertEquals(570, snapshot.todayCaloriesBurned);
        System.assertEquals(1735, snapshot.dailyBmr);
        System.assertEquals(-1421, snapshot.todayNetCalories);
        System.assertEquals(1, snapshot.foodCategories.size());
        System.assertEquals(protein.Id, snapshot.foodItems[0].Food_Category__c);

        FitnessTrackerController.AnalysisDTO analysis = FitnessTrackerController.getFitnessAnalysis('THIS_WEEK');
        System.assertEquals(884.0, analysis.totalCaloriesIn);
        System.assertEquals(30, analysis.totalCardioMinutes);
        System.assertEquals(1, analysis.totalExerciseSessions);
        System.assertEquals(2, analysis.focusGroupBreakdown.size());

        Fitness_Goal__c cardGoal = FitnessTrackerController.getGoalCardSummary(goal.Id);
        System.assertEquals(goal.Id, cardGoal.Id);

        FitnessTrackerController.GoalProgressDTO progress = FitnessTrackerController.getGoalProgress(goal.Id);
        System.assertEquals(1, progress.weightPoints.size());
        System.assertEquals(1, progress.bmiPoints.size());
        System.assertEquals(1, progress.fatPoints.size());
        System.assertEquals(1, progress.musclePoints.size());
        System.assertEquals(14, progress.dayBars.size());
        Test.stopTest();
    }

    @IsTest
    static void rejectsNegativeAndOutOfRangeValues() {
        System.assertEquals('Distance cannot be negative.', errorFrom('cardio'));
        System.assertEquals('Calories burned cannot be negative.', errorFrom('exercise'));
        System.assertEquals('Protein cannot be negative.', errorFrom('adhoc'));
        System.assertEquals('Body fat % must be between 0 and 100.', errorFrom('weight'));
        System.assertEquals(0, [SELECT COUNT() FROM Cardio_Log__c], 'Rejected input should not be saved');
        System.assertEquals(0, [SELECT COUNT() FROM Weight_Log__c], 'Rejected input should not be saved');
    }

    private static String errorFrom(String action) {
        try {
            if (action == 'cardio') {
                FitnessTrackerController.logCardio('Running', 30, -2, 'km', 100, Date.today(), null);
            } else if (action == 'exercise') {
                FitnessTrackerController.logExercise(new List<String>{ 'Chest' }, 30, -50, 'High', 'Gym', Date.today(), null);
            } else if (action == 'adhoc') {
                FitnessTrackerController.logAdhocFood('Shake', 200, -10, 5, 2, 1, 'Glass', 'Snack', Date.today(), null);
            } else if (action == 'weight') {
                FitnessTrackerController.logWeight(80, 25, 140, 40, Date.today(), null);
            }
            return '';
        } catch (AuraHandledException ex) {
            return ex.getMessage();
        }
    }

    @IsTest
    static void habitsReportStreaksFrequentFoodsAndCopyYesterday() {
        FitnessTestDataFactory.createGoal(80, 75, true);
        Food_Item__c eggs = FitnessTestDataFactory.createFoodItem('Eggs', 70, 6, true);
        Date today = Date.today();
        insert new List<Food_Log__c>{
            new Food_Log__c(Food_Item__c = eggs.Id, Log_Date__c = today.addDays(-1), Meal_Type__c = 'Breakfast', Quantity__c = 2, Calories__c = 140, Protein_g__c = 12),
            new Food_Log__c(Custom_Food_Name__c = 'Biryani', Log_Date__c = today.addDays(-1), Meal_Type__c = 'Dinner', Quantity__c = 1, Calories__c = 700),
            new Food_Log__c(Food_Item__c = eggs.Id, Log_Date__c = today.addDays(-2), Meal_Type__c = 'Breakfast', Quantity__c = 2, Calories__c = 140)
        };
        insert new Cardio_Log__c(Log_Date__c = today.addDays(-1), Activity_Type__c = 'Running', Duration_Minutes__c = 30, Calories_Burned__c = 300);

        FitnessTrackerController.TrackerSnapshotDTO snapshot = FitnessTrackerController.getTrackerSnapshot(today);
        System.assertEquals(2, snapshot.foodStreak, 'Yesterday and the day before count while today is still open');
        System.assertEquals(1, snapshot.workoutStreak);
        System.assertEquals(2, snapshot.yesterdayFoodCount);
        System.assertEquals(1, snapshot.frequentFoods.size(), 'Only catalog foods are suggested');
        System.assertEquals(eggs.Id, snapshot.frequentFoods[0].foodItemId);
        System.assertEquals(2, snapshot.frequentFoods[0].timesLogged);
        System.assertEquals(2, snapshot.frequentFoods[0].typicalQuantity);

        Test.startTest();
        Integer copied = FitnessTrackerController.copyFoodDay(today.addDays(-1), today);
        Test.stopTest();
        System.assertEquals(2, copied);
        System.assertEquals(840, [SELECT SUM(Calories__c) total FROM Food_Log__c WHERE Log_Date__c = :today][0].get('total'));
        System.assertEquals(3, FitnessTrackerController.getTrackerSnapshot(today).foodStreak);

        String message;
        try {
            FitnessTrackerController.copyFoodDay(today.addDays(-10), today);
        } catch (AuraHandledException ex) {
            message = ex.getMessage();
        }
        System.assert(message != null && message.startsWith('Nothing was logged'), message);
    }

    @IsTest
    static void streakStopsAtFirstGap() {
        Date today = Date.today();
        Set<Date> days = new Set<Date>{ today, today.addDays(-1), today.addDays(-3) };
        System.assertEquals(2, FitnessTrackerController.streakLength(days, today));
        System.assertEquals(0, FitnessTrackerController.streakLength(new Set<Date>{ today.addDays(-2) }, today));
    }

    @IsTest
    static void goalProgressProjectsTrendAndSuggestsTargets() {
        Date today = Date.today();
        Fitness_Goal__c goal = FitnessTestDataFactory.createGoal(90, 80, false);
        goal.Start_Date__c = today.addDays(-30);
        goal.Target_Date__c = today.addDays(100);
        goal.Height_ft__c = 5.9;
        goal.Date_of_Birth__c = Date.newInstance(1990, 1, 1);
        goal.Sex__c = 'Male';
        insert goal;
        insert new List<Weight_Log__c>{
            new Weight_Log__c(Fitness_Goal__c = goal.Id, Log_Date__c = today.addDays(-21), Weight__c = 90),
            new Weight_Log__c(Fitness_Goal__c = goal.Id, Log_Date__c = today.addDays(-14), Weight__c = 89),
            new Weight_Log__c(Fitness_Goal__c = goal.Id, Log_Date__c = today.addDays(-7), Weight__c = 88),
            new Weight_Log__c(Fitness_Goal__c = goal.Id, Log_Date__c = today, Weight__c = 87)
        };

        FitnessTrackerController.GoalProgressDTO progress = FitnessTrackerController.getGoalProgress(goal.Id);
        System.assertEquals(87, progress.weightAverage7, 'Only the last seven days feed the average');
        System.assertEquals(-1.00, progress.weeklyRate);
        System.assertEquals(today.addDays(49), progress.projectedTargetDate);
        System.assert(progress.projectionLabel.contains('ahead of your target date'), progress.projectionLabel);
        System.assertNotEquals(null, progress.suggestedCalories);
        System.assert(progress.suggestedCalories >= [SELECT BMR__c FROM Fitness_Goal__c WHERE Id = :goal.Id].BMR__c, 'Never below BMR');
        System.assert(progress.suggestedProtein > 0);

        Test.startTest();
        Fitness_Goal__c updated = FitnessTrackerController.applySuggestedTargets(goal.Id);
        Test.stopTest();
        System.assertEquals(progress.suggestedCalories, updated.Daily_Calorie_Target__c);
        System.assertEquals(progress.suggestedProtein, updated.Daily_Protein_Target_g__c);
    }

    @IsTest
    static void suggestionNeedsBodyDetails() {
        Fitness_Goal__c goal = FitnessTestDataFactory.createGoal(80, 75, true);
        FitnessTrackerController.GoalProgressDTO progress = FitnessTrackerController.getGoalProgress(goal.Id);
        System.assertEquals(null, progress.suggestedCalories);
        System.assert(progress.suggestionNote.startsWith('Add your height'), progress.suggestionNote);
        System.assert(progress.projectionLabel.startsWith('Log at least three'), progress.projectionLabel);
        String message;
        try {
            FitnessTrackerController.applySuggestedTargets(goal.Id);
        } catch (AuraHandledException ex) {
            message = ex.getMessage();
        }
        System.assert(message != null && message.startsWith('Add your height'), message);
    }
}