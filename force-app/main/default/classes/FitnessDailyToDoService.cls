/**
 * Creates the four daily fitness to-dos and keeps their actuals aligned with food, cardio, and exercise logs.
 * The nightly rollover scores past days as Completed or Missed and keeps 90 days of history.
 */
public without sharing class FitnessDailyToDoService {
    public static final Decimal CALORIE_TOLERANCE = 0.10;

    private static Map<Id, Fitness_Goal__c> cachedGoalsByOwner = new Map<Id, Fitness_Goal__c>();

    /**
     * Creates today's four fitness to-dos when they are missing and refreshes targets and actuals.
     *
     * @param activityDate Day to create or refresh.
     */
    public static void ensureDailyItems(Date activityDate) {
        ensureDailyItems(activityDate, UserInfo.getUserId());
    }

    public static void ensureDailyItems(Date activityDate, Id ownerId) {
        if (activityDate == null || ownerId == null) {
            return;
        }
        ensureRows(new Set<Date>{ activityDate }, ownerId);
        syncActualsInternal(new Set<Date>{ activityDate }, false, ownerId);
    }

    public static final Integer HISTORY_DAYS = 90;

    /**
     * Day rollover: scores earlier days that are still open as Completed or Missed, drops rows older than
     * HISTORY_DAYS, then creates the four for the given day for every user with an active fitness goal.
     *
     * @param activityDate The new day.
     */
    public static void replaceDailyItems(Date activityDate) {
        if (activityDate == null) {
            return;
        }
        Set<Id> ownerIds = new Set<Id>();
        for (Fitness_Goal__c goal : [
            SELECT OwnerId
            FROM Fitness_Goal__c
            WHERE Active__c = TRUE
            WITH SYSTEM_MODE
        ]) {
            ownerIds.add(goal.OwnerId);
        }
        if (ownerIds.isEmpty()) {
            ownerIds.add(UserInfo.getUserId());
        }
        for (Id ownerId : ownerIds) {
            replaceDailyItemsForOwner(activityDate, ownerId);
        }
    }

    private static void replaceDailyItemsForOwner(Date activityDate, Id ownerId) {
        Set<String> scored = new Set<String>{ ToDoConstants.STATUS_COMPLETED, ToDoConstants.STATUS_MISSED };
        Set<Date> unscored = new Set<Date>();
        for (To_Do__c row : [
            SELECT To_Do_Date__c
            FROM To_Do__c
            WHERE Source__c = :ToDoConstants.SOURCE_DAILY_FITNESS
                AND OwnerId = :ownerId
                AND To_Do_Date__c < :activityDate
                AND To_Do_Date__c >= :activityDate.addDays(-HISTORY_DAYS)
                AND Status__c NOT IN :scored
            WITH SYSTEM_MODE
        ]) {
            unscored.add(row.To_Do_Date__c);
        }
        if (!unscored.isEmpty()) {
            syncActualsInternal(unscored, false, ownerId);
            applyEvaluation(unscored, ownerId);
        }
        List<To_Do__c> expired = [
            SELECT Id
            FROM To_Do__c
            WHERE Source__c = :ToDoConstants.SOURCE_DAILY_FITNESS
                AND OwnerId = :ownerId
                AND To_Do_Date__c < :activityDate.addDays(-HISTORY_DAYS)
            WITH SYSTEM_MODE
        ];
        if (!expired.isEmpty()) {
            Database.delete(expired, AccessLevel.SYSTEM_MODE);
        }
        ensureDailyItems(activityDate, ownerId);
    }

    /**
     * Recalculates fitness actuals for the logged dates. Past days are scored again.
     *
     * @param activityDates Dates whose logs changed.
     */
    public static void syncActuals(Set<Date> activityDates) {
        syncActuals(activityDates, UserInfo.getUserId());
    }

    public static void syncActuals(Set<Date> activityDates, Id ownerId) {
        if (activityDates == null || activityDates.isEmpty() || ownerId == null) {
            return;
        }
        ensureRows(activityDates, ownerId);
        syncActualsInternal(activityDates, true, ownerId);
    }

    /**
     * Scores one day as Completed or Missed after refreshing actuals.
     *
     * @param activityDate Day to score. The nightly job passes yesterday.
     */
    public static void evaluateDay(Date activityDate) {
        evaluateDay(activityDate, UserInfo.getUserId());
    }

    public static void evaluateDay(Date activityDate, Id ownerId) {
        if (activityDate == null || ownerId == null) {
            return;
        }
        ensureRows(new Set<Date>{ activityDate }, ownerId);
        syncActualsInternal(new Set<Date>{ activityDate }, false, ownerId);
        applyEvaluation(new Set<Date>{ activityDate }, ownerId);
    }

    /**
     * @param currentRows Food logs after the change. Null on delete.
     * @param previousRows Food logs before the change. Null unless the date may have changed.
     */
    public static void syncFoodLogs(List<Food_Log__c> currentRows, List<Food_Log__c> previousRows) {
        syncActuals(foodDates(currentRows, previousRows));
    }

    /**
     * @param currentRows Cardio logs after the change. Null on delete.
     * @param previousRows Cardio logs before the change.
     */
    public static void syncCardioLogs(List<Cardio_Log__c> currentRows, List<Cardio_Log__c> previousRows) {
        Set<Date> dates = new Set<Date>();
        if (currentRows != null) {
            for (Cardio_Log__c row : currentRows) {
                if (row.Log_Date__c != null) {
                    dates.add(row.Log_Date__c);
                }
            }
        }
        if (previousRows != null) {
            for (Cardio_Log__c row : previousRows) {
                if (row.Log_Date__c != null) {
                    dates.add(row.Log_Date__c);
                }
            }
        }
        syncActuals(dates);
    }

    /**
     * @param currentRows Exercise logs after the change. Null on delete.
     * @param previousRows Exercise logs before the change.
     */
    public static void syncExerciseLogs(List<Exercise_Log__c> currentRows, List<Exercise_Log__c> previousRows) {
        Set<Date> dates = new Set<Date>();
        if (currentRows != null) {
            for (Exercise_Log__c row : currentRows) {
                if (row.Log_Date__c != null) {
                    dates.add(row.Log_Date__c);
                }
            }
        }
        if (previousRows != null) {
            for (Exercise_Log__c row : previousRows) {
                if (row.Log_Date__c != null) {
                    dates.add(row.Log_Date__c);
                }
            }
        }
        syncActuals(dates);
    }

    private static Set<Date> foodDates(List<Food_Log__c> currentRows, List<Food_Log__c> previousRows) {
        Set<Date> dates = new Set<Date>();
        if (currentRows != null) {
            for (Food_Log__c row : currentRows) {
                if (row.Log_Date__c != null) {
                    dates.add(row.Log_Date__c);
                }
            }
        }
        if (previousRows != null) {
            for (Food_Log__c row : previousRows) {
                if (row.Log_Date__c != null) {
                    dates.add(row.Log_Date__c);
                }
            }
        }
        return dates;
    }

    private static void ensureRows(Set<Date> activityDates, Id ownerId) {
        Set<Date> dates = cleanDates(activityDates);
        if (dates.isEmpty()) {
            return;
        }
        Map<String, Decimal> targets = targetsFrom(loadGoal(ownerId));
        Map<String, String> units = unitsBySubtype();
        String dailySource = ToDoConstants.SOURCE_DAILY_FITNESS;
        List<To_Do__c> existingRows = [
            SELECT Daily_Key__c
            FROM To_Do__c
            WHERE Source__c = :dailySource AND OwnerId = :ownerId AND To_Do_Date__c IN :dates
            WITH SYSTEM_MODE
        ];
        Set<String> existingKeys = new Set<String>();
        for (To_Do__c row : existingRows) {
            existingKeys.add(row.Daily_Key__c);
        }

        Date today = Date.today();
        List<To_Do__c> rows = new List<To_Do__c>();
        for (Date activityDate : dates) {
            for (String subtype : ToDoConstants.FITNESS_SUBTYPES) {
                String key = ToDoConstants.dailyKey(ownerId, activityDate, subtype);
                if (existingKeys.contains(key) && activityDate < today) {
                    continue;
                }
                To_Do__c row = new To_Do__c(
                    Daily_Key__c = key,
                    Target_Value__c = targets.get(subtype),
                    Unit__c = units.get(subtype)
                );
                if (!existingKeys.contains(key)) {
                    row.OwnerId = ownerId;
                    row.Name = subtype + ' · ' + String.valueOf(activityDate);
                    row.Type__c = ToDoConstants.TYPE_FITNESS;
                    row.Sub_Type__c = subtype;
                    row.Source__c = ToDoConstants.SOURCE_DAILY_FITNESS;
                    row.Status__c = ToDoConstants.STATUS_NEW;
                    row.To_Do_Date__c = activityDate;
                    row.Actual_Value__c = 0;
                }
                rows.add(row);
            }
        }
        if (!rows.isEmpty()) {
            Database.upsert(rows, To_Do__c.Daily_Key__c, true, AccessLevel.SYSTEM_MODE);
        }
    }

    private static void syncActualsInternal(Set<Date> activityDates, Boolean evaluatePast, Id ownerId) {
        Set<Date> dates = cleanDates(activityDates);
        if (dates.isEmpty()) {
            return;
        }
        Map<Date, Map<String, Decimal>> actuals = collectActuals(dates, ownerId);
        List<To_Do__c> rows = [
            SELECT Id, Sub_Type__c, To_Do_Date__c, Status__c, Target_Value__c, Completed_Date__c
            FROM To_Do__c
            WHERE Source__c = :ToDoConstants.SOURCE_DAILY_FITNESS AND OwnerId = :ownerId AND To_Do_Date__c IN :dates
            WITH SYSTEM_MODE
        ];
        Date today = Date.today();
        Fitness_Goal__c ownerGoal = loadGoal(ownerId);
        String goalType = ownerGoal == null ? null : ownerGoal.Goal_Type__c;
        for (To_Do__c row : rows) {
            Decimal actual = 0;
            Map<String, Decimal> bySubtype = actuals.get(row.To_Do_Date__c);
            if (bySubtype != null && bySubtype.containsKey(row.Sub_Type__c)) {
                actual = bySubtype.get(row.Sub_Type__c);
            }
            if (actual == null) {
                actual = 0;
            }
            row.Actual_Value__c = actual;
            if (
                row.To_Do_Date__c == today &&
                row.Status__c != ToDoConstants.STATUS_CANCELLED &&
                row.Status__c != ToDoConstants.STATUS_MISSED
            ) {
                Boolean targetReached = isReachedToday(row.Sub_Type__c, actual, row.Target_Value__c, goalType);
                if (targetReached) {
                    row.Status__c = ToDoConstants.STATUS_COMPLETED;
                    row.Completed_Date__c = today;
                } else if (actual > 0) {
                    row.Status__c = ToDoConstants.STATUS_IN_PROGRESS;
                    row.Completed_Date__c = null;
                } else {
                    row.Status__c = ToDoConstants.STATUS_NEW;
                    row.Completed_Date__c = null;
                }
            }
        }
        if (!rows.isEmpty()) {
            Database.update(rows, AccessLevel.SYSTEM_MODE);
        }
        if (evaluatePast == true) {
            Set<Date> pastDates = new Set<Date>();
            for (Date activityDate : dates) {
                if (activityDate < today) {
                    pastDates.add(activityDate);
                }
            }
            applyEvaluation(pastDates, ownerId);
        }
    }

    private static void applyEvaluation(Set<Date> activityDates, Id ownerId) {
        if (activityDates == null || activityDates.isEmpty()) {
            return;
        }
        Fitness_Goal__c ownerGoal = loadGoal(ownerId);
        String goalType = ownerGoal == null ? null : ownerGoal.Goal_Type__c;
        List<To_Do__c> rows = [
            SELECT Id, Sub_Type__c, Target_Value__c, Actual_Value__c, Unit__c
            FROM To_Do__c
            WHERE Source__c = :ToDoConstants.SOURCE_DAILY_FITNESS AND OwnerId = :ownerId AND To_Do_Date__c IN :activityDates
            WITH SYSTEM_MODE
        ];
        for (To_Do__c row : rows) {
            Outcome outcome = score(row, goalType);
            row.Status__c = outcome.status;
        }
        if (!rows.isEmpty()) {
            Database.update(rows, AccessLevel.SYSTEM_MODE);
        }
    }

    private static Map<Date, Map<String, Decimal>> collectActuals(Set<Date> dates, Id ownerId) {
        Map<Date, Map<String, Decimal>> actuals = new Map<Date, Map<String, Decimal>>();
        for (AggregateResult result : [
            SELECT Log_Date__c logDate, SUM(Calories__c) calories, SUM(Protein_g__c) protein
            FROM Food_Log__c
            WHERE Log_Date__c IN :dates AND OwnerId = :ownerId
            WITH SYSTEM_MODE
            GROUP BY Log_Date__c
        ]) {
            Date logDate = (Date) result.get('logDate');
            putActual(actuals, logDate, 'Calories', (Decimal) result.get('calories'));
            putActual(actuals, logDate, 'Protein', (Decimal) result.get('protein'));
        }
        for (AggregateResult result : [
            SELECT Log_Date__c logDate, SUM(Duration_Minutes__c) minutes
            FROM Cardio_Log__c
            WHERE Log_Date__c IN :dates AND OwnerId = :ownerId
            WITH SYSTEM_MODE
            GROUP BY Log_Date__c
        ]) {
            putActual(actuals, (Date) result.get('logDate'), 'Cardio', (Decimal) result.get('minutes'));
        }
        for (AggregateResult result : [
            SELECT Log_Date__c logDate, SUM(Duration_Minutes__c) minutes
            FROM Exercise_Log__c
            WHERE Log_Date__c IN :dates AND OwnerId = :ownerId
            WITH SYSTEM_MODE
            GROUP BY Log_Date__c
        ]) {
            putActual(actuals, (Date) result.get('logDate'), 'Exercise', (Decimal) result.get('minutes'));
        }
        return actuals;
    }

    private static Outcome score(To_Do__c row, String goalType) {
        Decimal target = row.Target_Value__c;
        Decimal actual = row.Actual_Value__c == null ? 0 : row.Actual_Value__c;
        String unit = row.Unit__c == null ? '' : row.Unit__c;
        String subtype = row.Sub_Type__c;
        Outcome outcome = new Outcome();
        if (target == null || target <= 0) {
            outcome.status = ToDoConstants.STATUS_MISSED;
            outcome.explanation = subtype + ' has no daily target on the active fitness goal.';
            outcome.action = 'Set a daily target on the active fitness goal so this item can be scored.';
            return outcome;
        }
        if (actual <= 0) {
            outcome.status = ToDoConstants.STATUS_MISSED;
            outcome.explanation = 'No ' + subtype.toLowerCase() + ' was logged against the ' + formatAmount(target) + ' ' + unit + ' target.';
            outcome.action = emptyAction(subtype);
            return outcome;
        }
        if (isMet(subtype, actual, target, goalType)) {
            outcome.status = ToDoConstants.STATUS_COMPLETED;
            outcome.explanation = subtype + ' ' + formatAmount(actual) + ' ' + unit + ' met the ' + formatAmount(target) + ' ' + unit + ' target.';
            outcome.action = null;
            return outcome;
        }
        Integer pct = percent(actual, target);
        Decimal gap = (target - actual).abs();
        outcome.status = ToDoConstants.STATUS_MISSED;
        outcome.explanation = missExplanation(subtype, actual, target, unit, pct, gap);
        outcome.action = missAction(subtype, actual > target);
        return outcome;
    }

    private static Boolean isReachedToday(String subtype, Decimal actual, Decimal target, String goalType) {
        if (target == null || target <= 0 || actual <= 0) {
            return false;
        }
        if (subtype == 'Calories' && goalType == 'Weight Loss') {
            return false;
        }
        return isMet(subtype, actual, target, goalType);
    }

    /**
     * @param subtype Calories, Protein, Cardio, or Exercise.
     * @param actual Amount logged for the day.
     * @param target Daily target from the goal.
     * @param goalType Goal type of the active goal. Decides which side of the calorie target counts as met.
     * @return True when the day's amount meets the target, using the same rules as daily fitness to-dos.
     */
    public static Boolean meetsTarget(String subtype, Decimal actual, Decimal target, String goalType) {
        if (target == null || target <= 0 || actual == null || actual <= 0) {
            return false;
        }
        return isMet(subtype, actual, target, goalType);
    }

    private static Boolean isMet(String subtype, Decimal actual, Decimal target, String goalType) {
        if (subtype == 'Calories') {
            Decimal low = target * (1 - CALORIE_TOLERANCE);
            Decimal high = target * (1 + CALORIE_TOLERANCE);
            if (goalType == 'Weight Loss') {
                return actual <= high;
            }
            if (goalType == 'Weight Gain') {
                return actual >= low;
            }
            return actual >= low && actual <= high;
        }
        return actual >= target;
    }

    private static String missExplanation(
        String subtype,
        Decimal actual,
        Decimal target,
        String unit,
        Integer pct,
        Decimal gap
    ) {
        if (subtype == 'Calories') {
            String direction = actual > target ? 'over by' : 'short by';
            return 'Calories ' + formatAmount(actual) + ' kcal of ' + formatAmount(target) + ' kcal target, ' + direction + ' ' + formatAmount(gap) + ' kcal.';
        }
        return subtype + ' ' + formatAmount(actual) + ' ' + unit + ' of ' + formatAmount(target) + ' ' + unit +
            ' (' + pct + '%), short by ' + formatAmount(target - actual) + ' ' + unit + '.';
    }

    private static String missAction(String subtype, Boolean overTarget) {
        if (subtype == 'Protein') {
            return 'Add a protein-dense meal or shake tomorrow to close the gap.';
        }
        if (subtype == 'Cardio') {
            return 'Add a brisk walk or short cardio session tomorrow to make up the minutes.';
        }
        if (subtype == 'Exercise') {
            return 'Schedule a short workout tomorrow to cover the missed minutes.';
        }
        if (overTarget) {
            return 'Trim a snack or reduce portion size tomorrow to get back under the target.';
        }
        return 'Add a calorie-dense meal or snack tomorrow to reach the target.';
    }

    private static String emptyAction(String subtype) {
        if (subtype == 'Protein') {
            return 'Log each meal tomorrow, including a protein source at breakfast and lunch.';
        }
        if (subtype == 'Cardio') {
            return 'Add a brisk walk or short cardio session tomorrow to make up the minutes.';
        }
        if (subtype == 'Exercise') {
            return 'Schedule a short workout tomorrow to cover the missed minutes.';
        }
        return 'Log meals as you eat tomorrow so the day can be scored.';
    }

    private static Integer percent(Decimal actual, Decimal target) {
        if (target == null || target == 0) {
            return 0;
        }
        return (Integer) ((actual / target) * 100).setScale(0, System.RoundingMode.HALF_UP);
    }

    private static String formatAmount(Decimal value) {
        Decimal amount = value == null ? 0 : value;
        if (amount == amount.setScale(0, System.RoundingMode.HALF_UP)) {
            return amount.setScale(0, System.RoundingMode.HALF_UP).toPlainString();
        }
        return amount.setScale(1, System.RoundingMode.HALF_UP).toPlainString();
    }

    private static Map<String, Decimal> targetsFrom(Fitness_Goal__c goal) {
        Map<String, Decimal> targets = new Map<String, Decimal>{
            'Cardio' => null,
            'Exercise' => null,
            'Protein' => null,
            'Calories' => null
        };
        if (goal == null) {
            return targets;
        }
        targets.put('Cardio', goal.Daily_Cardio_Minutes_Target__c);
        targets.put('Exercise', goal.Daily_Exercise_Minutes_Target__c);
        targets.put('Protein', goal.Daily_Protein_Target_g__c);
        targets.put('Calories', goal.Daily_Calorie_Target__c);
        return targets;
    }

    private static Map<String, String> unitsBySubtype() {
        return new Map<String, String>{
            'Cardio' => 'min',
            'Exercise' => 'min',
            'Protein' => 'g',
            'Calories' => 'kcal'
        };
    }

    private static Fitness_Goal__c loadGoal(Id ownerId) {
        if (!cachedGoalsByOwner.containsKey(ownerId)) {
            List<Fitness_Goal__c> goals = [
                SELECT Id, Goal_Type__c, Daily_Calorie_Target__c, Daily_Protein_Target_g__c,
                    Daily_Cardio_Minutes_Target__c, Daily_Exercise_Minutes_Target__c
                FROM Fitness_Goal__c
                WHERE Active__c = TRUE AND OwnerId = :ownerId
                WITH SYSTEM_MODE
                ORDER BY LastModifiedDate DESC
                LIMIT 1
            ];
            cachedGoalsByOwner.put(ownerId, goals.isEmpty() ? null : goals[0]);
        }
        return cachedGoalsByOwner.get(ownerId);
    }

    private static Set<Date> cleanDates(Set<Date> activityDates) {
        Set<Date> dates = new Set<Date>();
        if (activityDates == null) {
            return dates;
        }
        for (Date activityDate : activityDates) {
            if (activityDate != null) {
                dates.add(activityDate);
            }
        }
        return dates;
    }

    private static void putActual(Map<Date, Map<String, Decimal>> actuals, Date activityDate, String subtype, Decimal value) {
        if (activityDate == null) {
            return;
        }
        if (!actuals.containsKey(activityDate)) {
            actuals.put(activityDate, new Map<String, Decimal>());
        }
        actuals.get(activityDate).put(subtype, value == null ? 0 : value);
    }

    private class Outcome {
        public String status;
        public String explanation;
        public String action;
    }
}