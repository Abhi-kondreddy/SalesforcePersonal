@IsTest
private class FitnessFixesTest {
    @IsTest
    static void foodLogTakesNutritionFromItemAndActiveGoal() {
        Fitness_Goal__c goal = FitnessTestDataFactory.createGoal(80, 72, true);
        Food_Item__c item = FitnessTestDataFactory.createFoodItem('Egg', 70, 6, true);

        Food_Log__c log = new Food_Log__c(Food_Item__c = item.Id, Quantity__c = 2, Log_Date__c = Date.today(), Meal_Type__c = 'Breakfast');
        insert log;
        log = [SELECT Fitness_Goal__c, Calories__c, Protein_g__c FROM Food_Log__c WHERE Id = :log.Id];
        System.assertEquals(goal.Id, log.Fitness_Goal__c, 'New logs join the active goal');
        System.assertEquals(140, log.Calories__c);
        System.assertEquals(12, log.Protein_g__c);

        update new Food_Log__c(Id = log.Id, Quantity__c = 3);
        log = [SELECT Calories__c FROM Food_Log__c WHERE Id = :log.Id];
        System.assertEquals(210, log.Calories__c, 'Changing the quantity recalculates calories');
    }

    @IsTest
    static void weighInsKeepTheirUnitAndConvertToGoalUnit() {
        Fitness_Goal__c goal = FitnessTestDataFactory.createGoal(80, 72, false);
        goal.Weight_Unit__c = 'kg';
        insert goal;

        Weight_Log__c kgLog = new Weight_Log__c(Weight__c = 79, Log_Date__c = Date.today().addDays(-1));
        insert kgLog;
        System.assertEquals('kg', [SELECT Weight_Unit__c FROM Weight_Log__c WHERE Id = :kgLog.Id].Weight_Unit__c);
        System.assertEquals(goal.Id, [SELECT Fitness_Goal__c FROM Weight_Log__c WHERE Id = :kgLog.Id].Fitness_Goal__c);

        insert new Weight_Log__c(Weight__c = 172, Weight_Unit__c = 'lbs', Log_Date__c = Date.today());
        Fitness_Goal__c saved = [SELECT Current_Weight__c FROM Fitness_Goal__c WHERE Id = :goal.Id];
        System.assertEquals(FitnessLogRules.convert(172, 'lbs', 'kg'), saved.Current_Weight__c, 'Pounds are stored on the goal in kg');
        System.assertEquals(78.0, saved.Current_Weight__c);
    }

    @IsTest
    static void maintenanceAndOvershootFormulas() {
        Fitness_Goal__c maintain = FitnessTestDataFactory.createGoal(70, 70, false);
        maintain.Goal_Type__c = 'Maintenance';
        maintain.Current_Weight__c = 70.4;
        Fitness_Goal__c cut = FitnessTestDataFactory.createGoal(80, 70, false);
        cut.Current_Weight__c = 68;
        cut.Active__c = false;
        insert new List<Fitness_Goal__c>{ maintain, cut };

        Map<Id, Fitness_Goal__c> saved = new Map<Id, Fitness_Goal__c>([
            SELECT Goal_Progress_Percent__c, Weight_Remaining__c FROM Fitness_Goal__c
        ]);
        System.assertEquals(100, saved.get(maintain.Id).Goal_Progress_Percent__c, 'Within 0.5 of target counts as on target');
        System.assertEquals(0.4, saved.get(maintain.Id).Weight_Remaining__c);
        System.assertEquals(100, saved.get(cut.Id).Goal_Progress_Percent__c);
        System.assertEquals(0, saved.get(cut.Id).Weight_Remaining__c, 'Passing the target leaves nothing remaining');
    }

    @IsTest
    static void newGoalsStartInactive() {
        System.assertEquals(false, new Fitness_Goal__c().Active__c);
    }

    @IsTest
    static void addingAnInactiveCategoryReactivatesIt() {
        Food_Category__c old = new Food_Category__c(Name = 'Snacks', Active__c = false);
        insert old;
        Food_Category__c result = FitnessTrackerController.createFoodCategory('Snacks');
        System.assertEquals(old.Id, result.Id);
        System.assertEquals(true, [SELECT Active__c FROM Food_Category__c WHERE Id = :old.Id].Active__c);
    }

    @IsTest
    static void convertRoundTrips() {
        System.assertEquals(220.5, FitnessLogRules.convert(100, 'kg', 'lbs'));
        System.assertEquals(100.0, FitnessLogRules.convert(220.462, 'lbs', 'kg'));
        System.assertEquals(75, FitnessLogRules.convert(75, null, 'kg'));
    }

    @IsTest
    static void goalRejectsWrongDirectionAndImplausibleDetails() {
        Fitness_Goal__c gain = FitnessTestDataFactory.createGoal(70, 65, false);
        gain.Goal_Type__c = 'Weight Gain';
        System.assertEquals(false, Database.insert(gain, false).isSuccess(), 'A weight gain target must be above the start');

        Fitness_Goal__c loss = FitnessTestDataFactory.createGoal(70, 75, false);
        System.assertEquals(false, Database.insert(loss, false).isSuccess(), 'A weight loss target must be below the start');

        Fitness_Goal__c future = FitnessTestDataFactory.createGoal(80, 72, false);
        future.Date_of_Birth__c = Date.today().addDays(1);
        System.assertEquals(false, Database.insert(future, false).isSuccess(), 'Birth date cannot be in the future');

        Fitness_Goal__c tall = FitnessTestDataFactory.createGoal(80, 72, false);
        tall.Height_ft__c = 175;
        System.assertEquals(false, Database.insert(tall, false).isSuccess(), 'Height is in feet, not centimetres');

        Fitness_Goal__c ok = FitnessTestDataFactory.createGoal(80, 72, false);
        ok.Height_ft__c = 5.75;
        ok.Date_of_Birth__c = Date.today().addYears(-30);
        System.assertEquals(true, Database.insert(ok, false).isSuccess());
    }
}