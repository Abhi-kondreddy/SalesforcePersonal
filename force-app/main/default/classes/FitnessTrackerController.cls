/**
 * Server side of the Fitness app: quick logging, goal progress, analysis, and the food catalog.
 */
public with sharing class FitnessTrackerController {
    private static final Integer DEFAULT_RECENT_LIMIT = 8;

    public class TrackerSnapshotDTO {
        @AuraEnabled public Fitness_Goal__c activeGoal;
        @AuraEnabled public List<Food_Category__c> foodCategories;
        @AuraEnabled public List<Food_Item__c> foodItems;
        @AuraEnabled public List<Food_Log__c> recentFoodLogs;
        @AuraEnabled public List<Cardio_Log__c> recentCardioLogs;
        @AuraEnabled public List<Exercise_Log__c> recentExerciseLogs;
        @AuraEnabled public List<Weight_Log__c> recentWeightLogs;
        @AuraEnabled public Weight_Log__c latestWeightLog;
        @AuraEnabled public Decimal todayCaloriesIn;
        @AuraEnabled public Decimal todayProteinG;
        @AuraEnabled public Decimal todayCaloriesBurned;
        @AuraEnabled public Decimal dailyBmr;
        @AuraEnabled public Decimal todayNetCalories;
        @AuraEnabled public Decimal todayCardioMinutes;
        @AuraEnabled public Decimal todayExerciseMinutes;
        @AuraEnabled public List<FrequentFoodDTO> frequentFoods;
        @AuraEnabled public Integer foodStreak;
        @AuraEnabled public Integer workoutStreak;
        @AuraEnabled public Integer yesterdayFoodCount;

        public TrackerSnapshotDTO() {
            this.frequentFoods = new List<FrequentFoodDTO>();
            this.foodStreak = 0;
            this.workoutStreak = 0;
            this.yesterdayFoodCount = 0;
            this.foodCategories = new List<Food_Category__c>();
            this.foodItems = new List<Food_Item__c>();
            this.recentFoodLogs = new List<Food_Log__c>();
            this.recentCardioLogs = new List<Cardio_Log__c>();
            this.recentExerciseLogs = new List<Exercise_Log__c>();
            this.recentWeightLogs = new List<Weight_Log__c>();
            this.todayCaloriesIn = 0;
            this.todayProteinG = 0;
            this.todayCaloriesBurned = 0;
            this.dailyBmr = 0;
            this.todayNetCalories = 0;
            this.todayCardioMinutes = 0;
            this.todayExerciseMinutes = 0;
        }
    }

    public class FrequentFoodDTO {
        @AuraEnabled public Id foodItemId;
        @AuraEnabled public String name;
        @AuraEnabled public Integer timesLogged;
        @AuraEnabled public Decimal typicalQuantity;
    }

    public class BreakdownItemDTO {
        @AuraEnabled public String label;
        @AuraEnabled public Decimal primaryValue;
        @AuraEnabled public Decimal secondaryValue;
        @AuraEnabled public Integer recordCount;

        public BreakdownItemDTO(String label, Decimal primaryValue, Decimal secondaryValue, Integer recordCount) {
            this.label = label;
            this.primaryValue = primaryValue;
            this.secondaryValue = secondaryValue;
            this.recordCount = recordCount;
        }
    }

    public class AnalysisDTO {
        @AuraEnabled public Fitness_Goal__c activeGoal;
        @AuraEnabled public String period;
        @AuraEnabled public Date startDate;
        @AuraEnabled public Date endDate;
        @AuraEnabled public Integer daysInPeriod;
        @AuraEnabled public Decimal totalCaloriesIn;
        @AuraEnabled public Decimal avgDailyCaloriesIn;
        @AuraEnabled public Decimal totalProteinG;
        @AuraEnabled public Decimal totalCarbsG;
        @AuraEnabled public Decimal totalFatG;
        @AuraEnabled public Decimal totalCardioMinutes;
        @AuraEnabled public Decimal totalCardioDistance;
        @AuraEnabled public Decimal totalCardioCalories;
        @AuraEnabled public Integer totalExerciseSessions;
        @AuraEnabled public Decimal totalExerciseMinutes;
        @AuraEnabled public Decimal totalExerciseCalories;
        @AuraEnabled public Decimal totalCaloriesBurned;
        @AuraEnabled public Decimal avgDailyNetCalories;
        @AuraEnabled public List<Weight_Log__c> weightLogs;
        @AuraEnabled public List<BreakdownItemDTO> mealBreakdown;
        @AuraEnabled public List<BreakdownItemDTO> cardioBreakdown;
        @AuraEnabled public List<BreakdownItemDTO> focusGroupBreakdown;

        public AnalysisDTO() {
            this.totalCaloriesIn = 0;
            this.avgDailyCaloriesIn = 0;
            this.totalProteinG = 0;
            this.totalCarbsG = 0;
            this.totalFatG = 0;
            this.totalCardioMinutes = 0;
            this.totalCardioDistance = 0;
            this.totalCardioCalories = 0;
            this.totalExerciseSessions = 0;
            this.totalExerciseMinutes = 0;
            this.totalExerciseCalories = 0;
            this.totalCaloriesBurned = 0;
            this.avgDailyNetCalories = 0;
            this.weightLogs = new List<Weight_Log__c>();
            this.mealBreakdown = new List<BreakdownItemDTO>();
            this.cardioBreakdown = new List<BreakdownItemDTO>();
            this.focusGroupBreakdown = new List<BreakdownItemDTO>();
        }
    }

    @AuraEnabled(cacheable=true)
    public static TrackerSnapshotDTO getTrackerSnapshot(Date clientDate) {
        try {
            TrackerSnapshotDTO dto = new TrackerSnapshotDTO();
            dto.activeGoal = FitnessGoalSelector.selectActiveGoal();
            dto.foodCategories = FitnessLogSelector.selectActiveFoodCategories();
            dto.foodItems = FitnessLogSelector.selectActiveFoodItems();
            dto.recentFoodLogs = FitnessLogSelector.selectRecentFoodLogs(DEFAULT_RECENT_LIMIT);
            dto.recentCardioLogs = FitnessLogSelector.selectRecentCardioLogs(DEFAULT_RECENT_LIMIT);
            dto.recentExerciseLogs = FitnessLogSelector.selectRecentExerciseLogs(DEFAULT_RECENT_LIMIT);
            dto.recentWeightLogs = FitnessLogSelector.selectRecentWeightLogs(DEFAULT_RECENT_LIMIT);
            if (!dto.recentWeightLogs.isEmpty()) {
                dto.latestWeightLog = dto.recentWeightLogs[0];
            }

            Date today = clientDate != null ? clientDate : Date.today();
            for (Food_Log__c log : FitnessLogSelector.selectFoodLogsInRange(today, today)) {
                dto.todayCaloriesIn += (log.Calories__c != null ? log.Calories__c : 0);
                dto.todayProteinG += (log.Protein_g__c != null ? log.Protein_g__c : 0);
            }
            for (Cardio_Log__c log : FitnessLogSelector.selectCardioLogsInRange(today, today)) {
                dto.todayCaloriesBurned += (log.Calories_Burned__c != null ? log.Calories_Burned__c : 0);
                dto.todayCardioMinutes += (log.Duration_Minutes__c != null ? log.Duration_Minutes__c : 0);
            }
            for (Exercise_Log__c log : FitnessLogSelector.selectExerciseLogsInRange(today, today)) {
                dto.todayCaloriesBurned += (log.Calories_Burned__c != null ? log.Calories_Burned__c : 0);
                dto.todayExerciseMinutes += (log.Duration_Minutes__c != null ? log.Duration_Minutes__c : 0);
            }
            dto.dailyBmr = (dto.activeGoal != null && dto.activeGoal.BMR__c != null)
                ? dto.activeGoal.BMR__c
                : 0;
            dto.todayNetCalories = dto.todayCaloriesIn - (dto.todayCaloriesBurned + dto.dailyBmr);
            loadHabits(dto, today);
            return dto;
        } catch (Exception ex) {
            throw new AuraHandledException('Unable to load your fitness data: ' + messageFor(ex));
        }
    }

    private static final Integer FREQUENT_FOOD_DAYS = 30;
    private static final Integer FREQUENT_FOOD_LIMIT = 8;
    private static final Integer STREAK_LOOKBACK_DAYS = 120;

    private static void loadHabits(TrackerSnapshotDTO dto, Date today) {
        Date frequentFrom = today.addDays(-FREQUENT_FOOD_DAYS);
        for (AggregateResult row : [
            SELECT Food_Item__c itemId, Food_Item__r.Name itemName, COUNT(Id) timesLogged, AVG(Quantity__c) avgQty
            FROM Food_Log__c
            WHERE Food_Item__c != null AND Food_Item__r.Active__c = true
                AND Log_Date__c >= :frequentFrom AND Log_Date__c <= :today
            WITH USER_MODE
            GROUP BY Food_Item__c, Food_Item__r.Name
            ORDER BY COUNT(Id) DESC
            LIMIT :FREQUENT_FOOD_LIMIT
        ]) {
            FrequentFoodDTO food = new FrequentFoodDTO();
            food.foodItemId = (Id) row.get('itemId');
            food.name = (String) row.get('itemName');
            food.timesLogged = (Integer) row.get('timesLogged');
            Decimal avgQty = (Decimal) row.get('avgQty');
            food.typicalQuantity = avgQty == null ? 1 : roundToQuarter(avgQty);
            dto.frequentFoods.add(food);
        }

        Date streakFrom = today.addDays(-STREAK_LOOKBACK_DAYS);
        Set<Date> foodDays = new Set<Date>();
        for (AggregateResult row : [
            SELECT Log_Date__c logDate, COUNT(Id) entries
            FROM Food_Log__c
            WHERE Log_Date__c >= :streakFrom AND Log_Date__c <= :today
            WITH USER_MODE
            GROUP BY Log_Date__c
        ]) {
            Date day = (Date) row.get('logDate');
            foodDays.add(day);
            if (day == today.addDays(-1)) {
                dto.yesterdayFoodCount = (Integer) row.get('entries');
            }
        }
        Set<Date> workoutDays = new Set<Date>();
        for (AggregateResult row : [
            SELECT Log_Date__c logDate FROM Cardio_Log__c
            WHERE Log_Date__c >= :streakFrom AND Log_Date__c <= :today
            WITH USER_MODE
            GROUP BY Log_Date__c
        ]) {
            workoutDays.add((Date) row.get('logDate'));
        }
        for (AggregateResult row : [
            SELECT Log_Date__c logDate FROM Exercise_Log__c
            WHERE Log_Date__c >= :streakFrom AND Log_Date__c <= :today
            WITH USER_MODE
            GROUP BY Log_Date__c
        ]) {
            workoutDays.add((Date) row.get('logDate'));
        }
        dto.foodStreak = streakLength(foodDays, today);
        dto.workoutStreak = streakLength(workoutDays, today);
    }

    /** Consecutive logged days ending today, or ending yesterday when today is not logged yet. */
    @TestVisible
    private static Integer streakLength(Set<Date> days, Date today) {
        Date cursor = days.contains(today) ? today : today.addDays(-1);
        Integer streak = 0;
        while (days.contains(cursor)) {
            streak++;
            cursor = cursor.addDays(-1);
        }
        return streak;
    }

    private static Decimal roundToQuarter(Decimal value) {
        Decimal rounded = (value * 4).setScale(0, System.RoundingMode.HALF_UP) / 4;
        return rounded > 0 ? rounded : 0.25;
    }

    @AuraEnabled
    public static Integer copyFoodDay(Date fromDate, Date toDate) {
        try {
            if (fromDate == null || toDate == null) {
                throw validationError('Choose the day to copy from and the day to copy to.');
            }
            if (fromDate == toDate) {
                throw validationError('Pick a different day to copy from.');
            }
            List<Food_Log__c> source = FitnessLogSelector.selectFoodLogsInRange(fromDate, fromDate);
            if (source.isEmpty()) {
                throw validationError('Nothing was logged on ' + fromDate.format() + '.');
            }
            Fitness_Goal__c activeGoal = FitnessGoalSelector.selectActiveGoal();
            List<Food_Log__c> copies = new List<Food_Log__c>();
            for (Food_Log__c log : source) {
                copies.add(new Food_Log__c(
                    Fitness_Goal__c = activeGoal != null ? activeGoal.Id : null,
                    Food_Item__c = log.Food_Item__c,
                    Custom_Food_Name__c = log.Custom_Food_Name__c,
                    Log_Date__c = toDate,
                    Meal_Type__c = log.Meal_Type__c,
                    Quantity__c = log.Quantity__c,
                    Serving_Unit__c = log.Serving_Unit__c,
                    Calories__c = log.Calories__c,
                    Protein_g__c = log.Protein_g__c,
                    Carbs_g__c = log.Carbs_g__c,
                    Fat_g__c = log.Fat_g__c
                ));
            }
            Database.insert(copies, AccessLevel.USER_MODE);
            return copies.size();
        } catch (AuraHandledException ex) {
            throw ex;
        } catch (Exception ex) {
            throw new AuraHandledException('Unable to copy meals: ' + messageFor(ex));
        }
    }

    @AuraEnabled(cacheable=true)
    public static Fitness_Goal__c getGoalCardSummary(Id goalId) {
        try {
            return FitnessGoalSelector.selectById(goalId);
        } catch (Exception ex) {
            throw new AuraHandledException('Unable to load fitness goal: ' + messageFor(ex));
        }
    }

    @AuraEnabled
    public static Food_Category__c createFoodCategory(String name) {
        try {
            if (String.isBlank(name)) {
                throw new AuraHandledException('Category name is required.');
            }
            String trimmed = name.trim();
            List<Food_Category__c> existing = [
                SELECT Id, Name, Active__c, Sort_Order__c
                FROM Food_Category__c
                WHERE Name = :trimmed
                WITH USER_MODE
                LIMIT 1
            ];
            if (!existing.isEmpty()) {
                if (existing[0].Active__c != true) {
                    existing[0].Active__c = true;
                    Database.update(existing[0], AccessLevel.USER_MODE);
                }
                return existing[0];
            }
            Food_Category__c category = new Food_Category__c(
                Name = trimmed,
                Active__c = true
            );
            Database.insert(category, AccessLevel.USER_MODE);
            return category;
        } catch (AuraHandledException ex) {
            throw ex;
        } catch (Exception ex) {
            throw new AuraHandledException('Unable to create food category: ' + messageFor(ex));
        }
    }

    @AuraEnabled
    public static Food_Item__c createFoodItem(
        String name,
        Id categoryId,
        String servingUnit,
        String servingSizeLabel,
        Decimal caloriesPerServing,
        Decimal proteinPerServing,
        Decimal carbsPerServing,
        Decimal fatPerServing
    ) {
        try {
            if (String.isBlank(name)) {
                throw new AuraHandledException('Food name is required.');
            }
            if (categoryId == null) {
                throw new AuraHandledException('Choose a food category.');
            }
            if (caloriesPerServing == null || caloriesPerServing < 0) {
                throw new AuraHandledException('Calories per serving must be 0 or greater.');
            }
            requireNonNegative(proteinPerServing, 'Protein per serving');
            requireNonNegative(carbsPerServing, 'Carbs per serving');
            requireNonNegative(fatPerServing, 'Fat per serving');
            List<Food_Category__c> categories = [
                SELECT Id, Name
                FROM Food_Category__c
                WHERE Id = :categoryId
                WITH USER_MODE
                LIMIT 1
            ];
            if (categories.isEmpty()) {
                throw new AuraHandledException('Selected food category was not found.');
            }
            Food_Item__c item = new Food_Item__c(
                Name = name.trim(),
                Food_Category__c = categoryId,
                Serving_Unit__c = String.isBlank(servingUnit) ? 'Portion' : servingUnit,
                Serving_Size_Label__c = servingSizeLabel,
                Calories_Per_Serving__c = caloriesPerServing,
                Protein_Per_Serving_g__c = proteinPerServing != null ? proteinPerServing : 0,
                Carbs_Per_Serving_g__c = carbsPerServing != null ? carbsPerServing : 0,
                Fat_Per_Serving_g__c = fatPerServing != null ? fatPerServing : 0,
                Active__c = true
            );
            Database.insert(item, AccessLevel.USER_MODE);
            return FitnessLogSelector.selectFoodItemById(item.Id);
        } catch (AuraHandledException ex) {
            throw ex;
        } catch (Exception ex) {
            throw new AuraHandledException('Unable to create food item: ' + messageFor(ex));
        }
    }

    private static void requireNonNegative(Decimal value, String label) {
        if (value != null && value < 0) {
            throw validationError(label + ' cannot be negative.');
        }
    }

    private static void requirePercent(Decimal value, String label) {
        if (value != null && (value < 0 || value > 100)) {
            throw validationError(label + ' must be between 0 and 100.');
        }
    }

    private static AuraHandledException validationError(String message) {
        AuraHandledException error = new AuraHandledException(message);
        error.setMessage(message);
        return error;
    }

    private static String messageFor(Exception ex) {
        if (ex instanceof DmlException && ((DmlException) ex).getNumDml() > 0) {
            return ((DmlException) ex).getDmlMessage(0);
        }
        return ex.getMessage();
    }

    @AuraEnabled
    public static Food_Log__c logFood(
        Id foodItemId,
        Decimal quantity,
        String servingUnit,
        String mealType,
        Date logDate,
        String notes
    ) {
        try {
            if (foodItemId == null) {
                throw new AuraHandledException('Please select a food item.');
            }
            if (quantity == null || quantity <= 0) {
                throw new AuraHandledException('Quantity must be greater than zero.');
            }
            Food_Item__c masterItem = FitnessLogSelector.selectFoodItemById(foodItemId);
            if (masterItem == null) {
                throw new AuraHandledException('Selected food item was not found.');
            }

            Fitness_Goal__c activeGoal = FitnessGoalSelector.selectActiveGoal();
            Decimal cal = (masterItem.Calories_Per_Serving__c != null ? masterItem.Calories_Per_Serving__c : 0) * quantity;
            Decimal pro = (masterItem.Protein_Per_Serving_g__c != null ? masterItem.Protein_Per_Serving_g__c : 0) * quantity;
            Decimal carb = (masterItem.Carbs_Per_Serving_g__c != null ? masterItem.Carbs_Per_Serving_g__c : 0) * quantity;
            Decimal fat = (masterItem.Fat_Per_Serving_g__c != null ? masterItem.Fat_Per_Serving_g__c : 0) * quantity;

            Food_Log__c log = new Food_Log__c(
                Fitness_Goal__c = activeGoal != null ? activeGoal.Id : null,
                Food_Item__c = masterItem.Id,
                Log_Date__c = logDate != null ? logDate : Date.today(),
                Meal_Type__c = String.isBlank(mealType) ? 'Lunch' : mealType,
                Quantity__c = quantity,
                Serving_Unit__c = String.isBlank(servingUnit) ? masterItem.Serving_Unit__c : servingUnit,
                Calories__c = cal.setScale(1, System.RoundingMode.HALF_UP),
                Protein_g__c = pro.setScale(1, System.RoundingMode.HALF_UP),
                Carbs_g__c = carb.setScale(1, System.RoundingMode.HALF_UP),
                Fat_g__c = fat.setScale(1, System.RoundingMode.HALF_UP),
                Notes__c = notes
            );
            Database.insert(log, AccessLevel.USER_MODE);
            return log;
        } catch (AuraHandledException ex) {
            throw ex;
        } catch (Exception ex) {
            throw new AuraHandledException('Unable to log food: ' + messageFor(ex));
        }
    }

    @AuraEnabled
    public static Food_Log__c logAdhocFood(
        String foodName,
        Decimal calories,
        Decimal protein,
        Decimal carbs,
        Decimal fat,
        Decimal quantity,
        String servingUnit,
        String mealType,
        Date logDate,
        String notes
    ) {
        try {
            if (String.isBlank(foodName)) {
                throw new AuraHandledException('Please enter a food or meal name.');
            }
            if (calories == null || calories < 0) {
                throw new AuraHandledException('Calories must be 0 or greater.');
            }
            requireNonNegative(protein, 'Protein');
            requireNonNegative(carbs, 'Carbs');
            requireNonNegative(fat, 'Fat');
            if (quantity != null && quantity < 0) {
                throw new AuraHandledException('Quantity cannot be negative.');
            }

            Fitness_Goal__c activeGoal = FitnessGoalSelector.selectActiveGoal();
            Decimal qty = (quantity != null && quantity > 0) ? quantity : 1;
            Food_Log__c log = new Food_Log__c(
                Fitness_Goal__c = activeGoal != null ? activeGoal.Id : null,
                Custom_Food_Name__c = foodName.trim(),
                Log_Date__c = logDate != null ? logDate : Date.today(),
                Meal_Type__c = String.isBlank(mealType) ? 'Lunch' : mealType,
                Quantity__c = qty,
                Serving_Unit__c = String.isBlank(servingUnit) ? 'Portion' : servingUnit.trim(),
                Calories__c = calories.setScale(1, System.RoundingMode.HALF_UP),
                Protein_g__c = (protein != null ? protein : 0).setScale(1, System.RoundingMode.HALF_UP),
                Carbs_g__c = (carbs != null ? carbs : 0).setScale(1, System.RoundingMode.HALF_UP),
                Fat_g__c = (fat != null ? fat : 0).setScale(1, System.RoundingMode.HALF_UP),
                Notes__c = notes
            );
            Database.insert(log, AccessLevel.USER_MODE);
            return log;
        } catch (AuraHandledException ex) {
            throw ex;
        } catch (Exception ex) {
            throw new AuraHandledException('Unable to log adhoc food: ' + messageFor(ex));
        }
    }

    @AuraEnabled
    public static Cardio_Log__c logCardio(
        String activityType,
        Decimal durationMinutes,
        Decimal distance,
        String distanceUnit,
        Decimal caloriesBurned,
        Date logDate,
        String notes
    ) {
        try {
            if (durationMinutes == null || durationMinutes <= 0) {
                throw new AuraHandledException('Duration must be greater than zero.');
            }
            requireNonNegative(distance, 'Distance');
            requireNonNegative(caloriesBurned, 'Calories burned');
            Fitness_Goal__c activeGoal = FitnessGoalSelector.selectActiveGoal();
            Cardio_Log__c log = new Cardio_Log__c(
                Fitness_Goal__c = activeGoal != null ? activeGoal.Id : null,
                Log_Date__c = logDate != null ? logDate : Date.today(),
                Activity_Type__c = String.isBlank(activityType) ? 'Running' : activityType,
                Duration_Minutes__c = durationMinutes,
                Distance__c = distance,
                Distance_Unit__c = String.isBlank(distanceUnit) ? 'km' : distanceUnit,
                Calories_Burned__c = caloriesBurned != null ? caloriesBurned : 0,
                Notes__c = notes
            );
            Database.insert(log, AccessLevel.USER_MODE);
            return log;
        } catch (AuraHandledException ex) {
            throw ex;
        } catch (Exception ex) {
            throw new AuraHandledException('Unable to log cardio: ' + messageFor(ex));
        }
    }

    @AuraEnabled
    public static Exercise_Log__c logExercise(
        List<String> focusGroups,
        Decimal durationMinutes,
        Decimal caloriesBurned,
        String intensity,
        String location,
        Date logDate,
        String notes
    ) {
        try {
            if (focusGroups == null || focusGroups.isEmpty()) {
                throw new AuraHandledException('Please select at least one focus group.');
            }
            if (durationMinutes == null || durationMinutes <= 0) {
                throw new AuraHandledException('Duration must be greater than zero.');
            }
            requireNonNegative(caloriesBurned, 'Calories burned');
            Fitness_Goal__c activeGoal = FitnessGoalSelector.selectActiveGoal();
            Exercise_Log__c log = new Exercise_Log__c(
                Fitness_Goal__c = activeGoal != null ? activeGoal.Id : null,
                Log_Date__c = logDate != null ? logDate : Date.today(),
                Focus_Group__c = String.join(focusGroups, ';'),
                Duration_Minutes__c = durationMinutes,
                Calories_Burned__c = caloriesBurned != null ? caloriesBurned : 0,
                Intensity__c = String.isBlank(intensity) ? 'Moderate' : intensity,
                Location__c = String.isBlank(location) ? 'Gym' : location,
                Notes__c = notes
            );
            Database.insert(log, AccessLevel.USER_MODE);
            return log;
        } catch (AuraHandledException ex) {
            throw ex;
        } catch (Exception ex) {
            throw new AuraHandledException('Unable to log exercise session: ' + messageFor(ex));
        }
    }

    @AuraEnabled
    public static Weight_Log__c logWeight(
        Decimal weight,
        Decimal bmi,
        Decimal bodyFatPercent,
        Decimal muscleRatePercent,
        Date logDate,
        String notes
    ) {
        try {
            if (weight == null || weight <= 0) {
                throw new AuraHandledException('Weight must be greater than zero.');
            }
            if (bmi != null && bmi <= 0) {
                throw new AuraHandledException('BMI must be greater than zero.');
            }
            requirePercent(bodyFatPercent, 'Body fat %');
            requirePercent(muscleRatePercent, 'Muscle rate %');
            Fitness_Goal__c activeGoal = FitnessGoalSelector.selectActiveGoal();
            Weight_Log__c log = new Weight_Log__c(
                Fitness_Goal__c = activeGoal != null ? activeGoal.Id : null,
                Log_Date__c = logDate != null ? logDate : Date.today(),
                Weight__c = weight,
                BMI__c = bmi,
                Body_Fat_Percent__c = bodyFatPercent,
                Muscle_Rate_Percent__c = muscleRatePercent,
                Notes__c = notes
            );
            Database.insert(log, AccessLevel.USER_MODE);
            return log;
        } catch (AuraHandledException ex) {
            throw ex;
        } catch (Exception ex) {
            throw new AuraHandledException('Unable to log daily check-in: ' + messageFor(ex));
        }
    }

    @AuraEnabled(cacheable=true)
    public static AnalysisDTO getFitnessAnalysis(String period) {
        try {
            AnalysisDTO dto = new AnalysisDTO();
            dto.activeGoal = FitnessGoalSelector.selectActiveGoal();
            dto.period = String.isBlank(period) ? 'THIS_WEEK' : period;

            Date today = Date.today();
            Date startDate;
            if (dto.period == 'TODAY') {
                startDate = today;
            } else if (dto.period == 'THIS_MONTH') {
                startDate = today.toStartOfMonth();
            } else if (dto.period == 'LAST_30_DAYS') {
                startDate = today.addDays(-29);
            } else {
                startDate = today.toStartOfWeek();
            }
            dto.startDate = startDate;
            dto.endDate = today;
            dto.daysInPeriod = startDate.daysBetween(today) + 1;

            Map<String, BreakdownItemDTO> mealMap = new Map<String, BreakdownItemDTO>();
            for (Food_Log__c log : FitnessLogSelector.selectFoodLogsInRange(startDate, today)) {
                Decimal cal = log.Calories__c != null ? log.Calories__c : 0;
                Decimal pro = log.Protein_g__c != null ? log.Protein_g__c : 0;
                dto.totalCaloriesIn += cal;
                dto.totalProteinG += pro;
                dto.totalCarbsG += (log.Carbs_g__c != null ? log.Carbs_g__c : 0);
                dto.totalFatG += (log.Fat_g__c != null ? log.Fat_g__c : 0);

                String key = String.isBlank(log.Meal_Type__c) ? 'Other' : log.Meal_Type__c;
                if (!mealMap.containsKey(key)) {
                    mealMap.put(key, new BreakdownItemDTO(key, 0, 0, 0));
                }
                BreakdownItemDTO item = mealMap.get(key);
                item.primaryValue += cal;
                item.secondaryValue += pro;
                item.recordCount += 1;
            }
            dto.mealBreakdown = mealMap.values();

            Map<String, BreakdownItemDTO> cardioMap = new Map<String, BreakdownItemDTO>();
            for (Cardio_Log__c log : FitnessLogSelector.selectCardioLogsInRange(startDate, today)) {
                Decimal mins = log.Duration_Minutes__c != null ? log.Duration_Minutes__c : 0;
                Decimal cal = log.Calories_Burned__c != null ? log.Calories_Burned__c : 0;
                dto.totalCardioMinutes += mins;
                dto.totalCardioDistance += distanceInKm(log);
                dto.totalCardioCalories += cal;

                String key = String.isBlank(log.Activity_Type__c) ? 'Other' : log.Activity_Type__c;
                if (!cardioMap.containsKey(key)) {
                    cardioMap.put(key, new BreakdownItemDTO(key, 0, 0, 0));
                }
                BreakdownItemDTO item = cardioMap.get(key);
                item.primaryValue += mins;
                item.secondaryValue += cal;
                item.recordCount += 1;
            }
            dto.cardioBreakdown = cardioMap.values();

            Map<String, BreakdownItemDTO> focusMap = new Map<String, BreakdownItemDTO>();
            for (Exercise_Log__c log : FitnessLogSelector.selectExerciseLogsInRange(startDate, today)) {
                Decimal mins = log.Duration_Minutes__c != null ? log.Duration_Minutes__c : 0;
                Decimal cal = log.Calories_Burned__c != null ? log.Calories_Burned__c : 0;
                dto.totalExerciseSessions += 1;
                dto.totalExerciseMinutes += mins;
                dto.totalExerciseCalories += cal;

                if (String.isNotBlank(log.Focus_Group__c)) {
                    for (String grp : log.Focus_Group__c.split(';')) {
                        if (!focusMap.containsKey(grp)) {
                            focusMap.put(grp, new BreakdownItemDTO(grp, 0, 0, 0));
                        }
                        BreakdownItemDTO item = focusMap.get(grp);
                        item.primaryValue += mins;
                        item.secondaryValue += cal;
                        item.recordCount += 1;
                    }
                }
            }
            dto.focusGroupBreakdown = focusMap.values();

            dto.totalCaloriesBurned = dto.totalCardioCalories + dto.totalExerciseCalories;
            Decimal bmr = (dto.activeGoal != null && dto.activeGoal.BMR__c != null) ? dto.activeGoal.BMR__c : 0;
            dto.avgDailyCaloriesIn = (dto.totalCaloriesIn / dto.daysInPeriod).setScale(0, System.RoundingMode.HALF_UP);
            dto.avgDailyNetCalories = (((dto.totalCaloriesIn - dto.totalCaloriesBurned) / dto.daysInPeriod) - bmr).setScale(0, System.RoundingMode.HALF_UP);
            dto.weightLogs = FitnessLogSelector.selectWeightLogsInRange(startDate, today);

            return dto;
        } catch (Exception ex) {
            throw new AuraHandledException('Unable to load fitness analysis: ' + messageFor(ex));
        }
    }

    public class TrendPointDTO {
        @AuraEnabled public String logDate;
        @AuraEnabled public Decimal actual;
        @AuraEnabled public Decimal expected;
        @AuraEnabled public Decimal target;
        @AuraEnabled public String tone;
    }

    public class DayBarDTO {
        @AuraEnabled public String logDate;
        @AuraEnabled public Decimal calories;
        @AuraEnabled public Decimal protein;
        @AuraEnabled public Decimal cardioMinutes;
        @AuraEnabled public Decimal exerciseMinutes;
        @AuraEnabled public String calorieTone;
        @AuraEnabled public String proteinTone;
        @AuraEnabled public String cardioTone;
        @AuraEnabled public String exerciseTone;
    }

    public class GoalProgressDTO {
        @AuraEnabled public Fitness_Goal__c goal;
        @AuraEnabled public String paceLabel;
        @AuraEnabled public Decimal currentWeight;
        @AuraEnabled public Decimal expectedWeightToday;
        @AuraEnabled public Decimal weightDelta;
        @AuraEnabled public String weightUnit;
        @AuraEnabled public List<TrendPointDTO> weightPoints;
        @AuraEnabled public List<TrendPointDTO> bmiPoints;
        @AuraEnabled public List<TrendPointDTO> fatPoints;
        @AuraEnabled public List<TrendPointDTO> musclePoints;
        @AuraEnabled public List<DayBarDTO> dayBars;
        @AuraEnabled public Decimal weightAverage7;
        @AuraEnabled public Decimal weeklyRate;
        @AuraEnabled public Date projectedTargetDate;
        @AuraEnabled public String projectionLabel;
        @AuraEnabled public Decimal tdee;
        @AuraEnabled public Decimal suggestedCalories;
        @AuraEnabled public Decimal suggestedProtein;
        @AuraEnabled public String suggestionNote;

        public GoalProgressDTO() {
            this.weightPoints = new List<TrendPointDTO>();
            this.bmiPoints = new List<TrendPointDTO>();
            this.fatPoints = new List<TrendPointDTO>();
            this.musclePoints = new List<TrendPointDTO>();
            this.dayBars = new List<DayBarDTO>();
        }
    }

    @AuraEnabled(cacheable=true)
    public static GoalProgressDTO getGoalProgress(Id goalId) {
        try {
            Fitness_Goal__c goal = FitnessGoalSelector.selectById(goalId);
            if (goal == null) {
                throw new AuraHandledException('Fitness goal was not found.');
            }
            GoalProgressDTO dto = new GoalProgressDTO();
            dto.goal = goal;
            dto.paceLabel = goal.Goal_Status__c;
            dto.weightUnit = String.isBlank(goal.Weight_Unit__c) ? 'kg' : goal.Weight_Unit__c;
            dto.currentWeight = goal.Current_Weight__c;
            dto.expectedWeightToday = expectedValue(goal.Start_Date__c, goal.Target_Date__c, Date.today(), goal.Start_Weight__c, goal.Target_Weight__c);
            if (dto.currentWeight != null && dto.expectedWeightToday != null) {
                dto.weightDelta = (dto.currentWeight - dto.expectedWeightToday).setScale(1, System.RoundingMode.HALF_UP);
            }

            String goalType = goal.Goal_Type__c;
            String weightMode = goalType == 'Weight Gain' ? 'higher' : goalType == 'Maintenance' ? 'closer' : 'lower';
            String compositionMode = goalType == 'Weight Loss' ? 'lower' : 'closer';

            List<Weight_Log__c> weightLogs = FitnessLogSelector.selectWeightLogsForGoal(goal.Id);
            applyWeightTrend(dto, goal, weightLogs, Date.today());
            applySuggestion(dto, suggestTargets(goal, Date.today()));
            for (Weight_Log__c log : weightLogs) {
                dto.weightPoints.add(buildTrendPoint(log.Log_Date__c, log.Weight__c, goal.Start_Date__c, goal.Target_Date__c, goal.Start_Weight__c, goal.Target_Weight__c, weightMode));
                dto.bmiPoints.add(buildTrendPoint(log.Log_Date__c, log.BMI__c, goal.Start_Date__c, goal.Target_Date__c, goal.Start_BMI__c, goal.Target_BMI__c, compositionMode));
                dto.fatPoints.add(buildTrendPoint(log.Log_Date__c, log.Body_Fat_Percent__c, goal.Start_Date__c, goal.Target_Date__c, goal.Start_Body_Fat_Percent__c, goal.Target_Body_Fat_Percent__c, compositionMode));
                dto.musclePoints.add(buildTrendPoint(log.Log_Date__c, log.Muscle_Rate_Percent__c, goal.Start_Date__c, goal.Target_Date__c, goal.Start_Muscle_Rate_Percent__c, goal.Target_Muscle_Rate_Percent__c, 'higher'));
            }

            Date endDate = Date.today();
            Date startDate = endDate.addDays(-13);
            Map<Date, DayBarDTO> barsByDate = new Map<Date, DayBarDTO>();
            for (Integer offset = 0; offset < 14; offset++) {
                Date day = startDate.addDays(offset);
                DayBarDTO bar = new DayBarDTO();
                bar.logDate = String.valueOf(day);
                bar.calories = 0;
                bar.protein = 0;
                bar.cardioMinutes = 0;
                bar.exerciseMinutes = 0;
                barsByDate.put(day, bar);
                dto.dayBars.add(bar);
            }
            for (Food_Log__c log : FitnessLogSelector.selectFoodLogsForGoal(goal.Id, startDate, endDate)) {
                DayBarDTO bar = barsByDate.get(log.Log_Date__c);
                if (bar == null) {
                    continue;
                }
                bar.calories += log.Calories__c == null ? 0 : log.Calories__c;
                bar.protein += log.Protein_g__c == null ? 0 : log.Protein_g__c;
            }
            for (Cardio_Log__c log : FitnessLogSelector.selectCardioLogsForGoal(goal.Id, startDate, endDate)) {
                DayBarDTO bar = barsByDate.get(log.Log_Date__c);
                if (bar == null) {
                    continue;
                }
                bar.cardioMinutes += log.Duration_Minutes__c == null ? 0 : log.Duration_Minutes__c;
            }
            for (Exercise_Log__c log : FitnessLogSelector.selectExerciseLogsForGoal(goal.Id, startDate, endDate)) {
                DayBarDTO bar = barsByDate.get(log.Log_Date__c);
                if (bar == null) {
                    continue;
                }
                bar.exerciseMinutes += log.Duration_Minutes__c == null ? 0 : log.Duration_Minutes__c;
            }
            for (DayBarDTO bar : dto.dayBars) {
                bar.calorieTone = dailyTone(bar.calories, goal.Daily_Calorie_Target__c, true);
                bar.proteinTone = dailyTone(bar.protein, goal.Daily_Protein_Target_g__c, false);
                bar.cardioTone = dailyTone(bar.cardioMinutes, goal.Daily_Cardio_Minutes_Target__c, false);
                bar.exerciseTone = dailyTone(bar.exerciseMinutes, goal.Daily_Exercise_Minutes_Target__c, false);
            }
            return dto;
        } catch (AuraHandledException ex) {
            throw ex;
        } catch (Exception ex) {
            throw new AuraHandledException('Unable to load goal progress: ' + messageFor(ex));
        }
    }

    private static final Integer TREND_WINDOW_DAYS = 28;
    private static final Decimal KCAL_PER_KG = 7700;
    private static final Decimal KG_PER_LB = 0.453592;
    private static final Decimal SEDENTARY_FACTOR = 1.2;
    private static final Integer BURN_WINDOW_DAYS = 14;

    @TestVisible
    private static void applyWeightTrend(GoalProgressDTO dto, Fitness_Goal__c goal, List<Weight_Log__c> logs, Date today) {
        Decimal weekSum = 0;
        Integer weekCount = 0;
        List<Weight_Log__c> window = new List<Weight_Log__c>();
        for (Weight_Log__c log : logs) {
            if (log.Weight__c == null || log.Log_Date__c == null || log.Log_Date__c > today) {
                continue;
            }
            if (log.Log_Date__c > today.addDays(-7)) {
                weekSum += log.Weight__c;
                weekCount++;
            }
            if (log.Log_Date__c > today.addDays(-TREND_WINDOW_DAYS)) {
                window.add(log);
            }
        }
        if (weekCount > 0) {
            dto.weightAverage7 = (weekSum / weekCount).setScale(1, System.RoundingMode.HALF_UP);
        }
        if (window.size() < 3 || window[0].Log_Date__c.daysBetween(window[window.size() - 1].Log_Date__c) < 7) {
            dto.projectionLabel = 'Log at least three weigh-ins across a week to see your trend.';
            return;
        }
        Decimal n = window.size();
        Decimal sumX = 0, sumY = 0, sumXY = 0, sumXX = 0;
        for (Weight_Log__c log : window) {
            Decimal x = today.daysBetween(log.Log_Date__c);
            sumX += x;
            sumY += log.Weight__c;
            sumXY += x * log.Weight__c;
            sumXX += x * x;
        }
        Decimal denominator = n * sumXX - sumX * sumX;
        if (denominator == 0) {
            return;
        }
        Decimal slopePerDay = (n * sumXY - sumX * sumY) / denominator;
        dto.weeklyRate = (slopePerDay * 7).setScale(2, System.RoundingMode.HALF_UP);

        Decimal base = dto.weightAverage7 != null ? dto.weightAverage7 : window[window.size() - 1].Weight__c;
        String unit = String.isBlank(goal.Weight_Unit__c) ? 'kg' : goal.Weight_Unit__c;
        if (goal.Target_Weight__c == null) {
            return;
        }
        Decimal remaining = goal.Target_Weight__c - base;
        if (remaining.abs() < 0.2) {
            dto.projectionLabel = 'Your 7-day average is at the target weight.';
            return;
        }
        if (slopePerDay == 0 || (remaining > 0) != (slopePerDay > 0)) {
            dto.projectionLabel = 'Your recent trend is moving away from ' + goal.Target_Weight__c + ' ' + unit + '.';
            return;
        }
        Decimal days = (remaining / slopePerDay).setScale(1, System.RoundingMode.HALF_UP).round(System.RoundingMode.CEILING);
        if (days > 1095) {
            dto.projectionLabel = 'At this pace the target is more than three years away.';
            return;
        }
        dto.projectedTargetDate = today.addDays(days.intValue());
        String label = 'At this pace you reach ' + goal.Target_Weight__c + ' ' + unit + ' around ' + dto.projectedTargetDate.format();
        if (goal.Target_Date__c != null) {
            Integer gap = goal.Target_Date__c.daysBetween(dto.projectedTargetDate);
            label += gap > 0 ? ', ' + gap + ' days after your target date.' : gap < 0 ? ', ' + (-gap) + ' days ahead of your target date.' : ', right on your target date.';
        } else {
            label += '.';
        }
        dto.projectionLabel = label;
    }

    public class TargetSuggestion {
        public Decimal tdee;
        public Decimal calories;
        public Decimal protein;
        public String note;
    }

    private static void applySuggestion(GoalProgressDTO dto, TargetSuggestion suggestion) {
        dto.tdee = suggestion.tdee;
        dto.suggestedCalories = suggestion.calories;
        dto.suggestedProtein = suggestion.protein;
        dto.suggestionNote = suggestion.note;
    }

    @TestVisible
    private static TargetSuggestion suggestTargets(Fitness_Goal__c goal, Date today) {
        TargetSuggestion suggestion = new TargetSuggestion();
        Decimal weight = goal.Current_Weight__c != null ? goal.Current_Weight__c : goal.Start_Weight__c;
        if (goal.BMR__c == null || goal.BMR__c <= 0 || weight == null) {
            suggestion.note = 'Add your height, date of birth, sex and a weigh-in to get suggested targets.';
            return suggestion;
        }
        Decimal toKg = goal.Weight_Unit__c == 'lbs' ? KG_PER_LB : 1;
        Decimal weightKg = weight * toKg;

        Date burnFrom = today.addDays(-BURN_WINDOW_DAYS);
        Date burnTo = today.addDays(-1);
        Decimal burned = 0;
        for (Cardio_Log__c log : FitnessLogSelector.selectCardioLogsInRange(burnFrom, burnTo)) {
            burned += log.Calories_Burned__c == null ? 0 : log.Calories_Burned__c;
        }
        for (Exercise_Log__c log : FitnessLogSelector.selectExerciseLogsInRange(burnFrom, burnTo)) {
            burned += log.Calories_Burned__c == null ? 0 : log.Calories_Burned__c;
        }
        Decimal avgBurn = (burned / BURN_WINDOW_DAYS).setScale(0, System.RoundingMode.HALF_UP);
        suggestion.tdee = (goal.BMR__c * SEDENTARY_FACTOR + avgBurn).setScale(0, System.RoundingMode.HALF_UP);

        Decimal adjust;
        String pace;
        Boolean gaining = goal.Goal_Type__c == 'Weight Gain';
        Boolean maintaining = goal.Goal_Type__c == 'Maintenance';
        if (maintaining) {
            adjust = 0;
            pace = 'no deficit, to hold your weight';
        } else if (goal.Target_Weight__c != null && goal.Target_Date__c != null && goal.Target_Date__c > today) {
            Decimal neededKg = (goal.Target_Weight__c - weight) * toKg;
            adjust = neededKg * KCAL_PER_KG / today.daysBetween(goal.Target_Date__c);
            adjust = gaining ? Math.max(0.0, Math.min(500.0, adjust)) : Math.max(-1000.0, Math.min(0.0, adjust));
            pace = 'a ' + adjust.abs().setScale(0, System.RoundingMode.HALF_UP) + ' kcal daily '
                + (gaining ? 'surplus' : 'deficit') + ' to reach ' + goal.Target_Weight__c + ' by ' + goal.Target_Date__c.format();
        } else {
            adjust = gaining ? 300 : -500;
            pace = gaining ? 'a 300 kcal daily surplus' : 'a 500 kcal daily deficit';
        }
        Decimal rounded = ((suggestion.tdee + adjust) / 50).setScale(0, System.RoundingMode.HALF_UP) * 50;
        Decimal floor = (goal.BMR__c / 50).setScale(0, System.RoundingMode.CEILING) * 50;
        suggestion.calories = Math.max(rounded, floor);
        Decimal proteinPerKg = maintaining ? 1.6 : 1.8;
        suggestion.protein = (weightKg * proteinPerKg / 5).setScale(0, System.RoundingMode.HALF_UP) * 5;
        suggestion.note = 'Maintenance is about ' + suggestion.tdee + ' kcal (BMR ' + goal.BMR__c.setScale(0, System.RoundingMode.HALF_UP)
            + ' × 1.2, plus ' + avgBurn + ' kcal/day of logged workouts over the last 14 days). '
            + 'The suggestion uses ' + pace + ', never below your BMR. Protein is ' + proteinPerKg + ' g per kg.';
        return suggestion;
    }

    @AuraEnabled
    public static Fitness_Goal__c applySuggestedTargets(Id goalId) {
        try {
            Fitness_Goal__c goal = FitnessGoalSelector.selectById(goalId);
            if (goal == null) {
                throw validationError('Fitness goal was not found.');
            }
            TargetSuggestion suggestion = suggestTargets(goal, Date.today());
            if (suggestion.calories == null) {
                throw validationError(suggestion.note);
            }
            Fitness_Goal__c updated = new Fitness_Goal__c(
                Id = goal.Id,
                Daily_Calorie_Target__c = suggestion.calories,
                Daily_Protein_Target_g__c = suggestion.protein
            );
            Database.update(updated, AccessLevel.USER_MODE);
            return FitnessGoalSelector.selectById(goal.Id);
        } catch (AuraHandledException ex) {
            throw ex;
        } catch (Exception ex) {
            throw new AuraHandledException('Unable to apply suggested targets: ' + messageFor(ex));
        }
    }

    private static TrendPointDTO buildTrendPoint(Date logDate, Decimal actual, Date startDate, Date targetDate, Decimal startValue, Decimal targetValue, String mode) {
        TrendPointDTO point = new TrendPointDTO();
        point.logDate = logDate == null ? null : String.valueOf(logDate);
        point.actual = actual;
        point.target = targetValue;
        point.expected = expectedValue(startDate, targetDate, logDate, startValue, targetValue);
        point.tone = paceTone(actual, point.expected, mode);
        return point;
    }

    private static Decimal expectedValue(Date startDate, Date targetDate, Date onDate, Decimal startValue, Decimal targetValue) {
        if (startValue == null || targetValue == null || onDate == null) {
            return targetValue;
        }
        Decimal fraction = 1;
        if (startDate != null && targetDate != null && targetDate > startDate) {
            Decimal elapsed = startDate.daysBetween(onDate);
            Decimal total = startDate.daysBetween(targetDate);
            fraction = elapsed / total;
            if (fraction < 0) {
                fraction = 0;
            } else if (fraction > 1) {
                fraction = 1;
            }
        }
        return (startValue + (targetValue - startValue) * fraction).setScale(1, System.RoundingMode.HALF_UP);
    }

    private static String paceTone(Decimal actual, Decimal expected, String mode) {
        if (actual == null || expected == null) {
            return 'neutral';
        }
        Decimal diff = actual - expected;
        Decimal gap = diff.abs();
        if (mode == 'higher') {
            if (diff >= -0.5) return 'good';
            if (diff >= -1.5) return 'warn';
            return 'bad';
        }
        if (mode == 'closer') {
            if (gap <= 0.5) return 'good';
            if (gap <= 1.5) return 'warn';
            return 'bad';
        }
        if (diff <= 0.5) return 'good';
        if (diff <= 1.5) return 'warn';
        return 'bad';
    }

    @TestVisible
    private static Decimal distanceInKm(Cardio_Log__c log) {
        if (log.Distance__c == null) {
            return 0;
        }
        return log.Distance_Unit__c == 'mi' ? log.Distance__c * 1.60934 : log.Distance__c;
    }

    private static String dailyTone(Decimal actual, Decimal target, Boolean isCap) {
        if (actual == null || actual == 0 || target == null || target <= 0) {
            return 'neutral';
        }
        Decimal ratio = actual / target;
        if (isCap) {
            if (ratio >= 0.8 && ratio <= 1.05) return 'good';
            if (ratio < 0.8 || ratio <= 1.15) return 'warn';
            return 'bad';
        }
        if (ratio >= 0.9) return 'good';
        if (ratio >= 0.5) return 'warn';
        return 'bad';
    }

    public class MilestoneBoardDTO {
        @AuraEnabled public String headline;
        @AuraEnabled public Integer achievedCount;
        @AuraEnabled public Integer totalCount;
        @AuraEnabled public List<Fitness_Milestone__c> milestones;

        public MilestoneBoardDTO() {
            this.milestones = new List<Fitness_Milestone__c>();
            this.achievedCount = 0;
            this.totalCount = 0;
        }
    }

    @AuraEnabled(cacheable=true)
    public static MilestoneBoardDTO getGoalMilestones(Id goalId) {
        try {
            MilestoneBoardDTO board = new MilestoneBoardDTO();
            board.milestones = [
                SELECT Id, Name, Sequence__c, Target_Date__c, Target_Weight__c, Status__c, Message__c
                FROM Fitness_Milestone__c
                WHERE Fitness_Goal__c = :goalId
                WITH USER_MODE
                ORDER BY Sequence__c ASC
            ];
            board.totalCount = board.milestones.size();
            String nextMessage = 'Create your goal targets and six checkpoints will line up for you.';
            for (Fitness_Milestone__c milestone : board.milestones) {
                if (milestone.Status__c == 'Achieved') {
                    board.achievedCount++;
                } else if (milestone.Status__c == 'Current' && nextMessage.startsWith('Create')) {
                    nextMessage = milestone.Message__c;
                }
            }
            if (board.totalCount > 0 && board.achievedCount == board.totalCount) {
                nextMessage = 'All six checkpoints are cleared. Protect the result with the next check-in.';
            } else if (board.totalCount > 0 && nextMessage.startsWith('Create')) {
                nextMessage = board.milestones[0].Message__c;
            }
            board.headline = board.totalCount == 0
                ? nextMessage
                : board.achievedCount + ' of ' + board.totalCount + ' checkpoints cleared. ' + nextMessage;
            return board;
        } catch (Exception ex) {
            throw new AuraHandledException('Unable to load milestones: ' + messageFor(ex));
        }
    }
}