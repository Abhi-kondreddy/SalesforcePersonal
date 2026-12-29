/**
 * Keeps six Fitness Milestone checkpoints aligned with each Fitness Goal.
 */
public without sharing class FitnessMilestoneService {
    public static final Integer MILESTONE_COUNT = 6;

    /**
     * Recalculates the active goal's checkpoints so a checkpoint whose date passes without a weigh-in shows Behind.
     * Runs nightly.
     */
    public static void refreshActive() {
        sync([
            SELECT Id, Goal_Type__c, Start_Date__c, Target_Date__c, Start_Weight__c, Target_Weight__c, Current_Weight__c, Weight_Unit__c
            FROM Fitness_Goal__c
            WHERE Active__c = TRUE
            WITH SYSTEM_MODE
        ], null);
    }

    public static void sync(List<Fitness_Goal__c> goals, Map<Id, Fitness_Goal__c> oldMap) {
        Map<Id, Fitness_Goal__c> goalsToSync = new Map<Id, Fitness_Goal__c>();
        for (Fitness_Goal__c goal : goals) {
            if (goal.Id == null) {
                continue;
            }
            if (oldMap == null || hasRelevantChange(goal, oldMap.get(goal.Id))) {
                goalsToSync.put(goal.Id, goal);
            }
        }
        if (goalsToSync.isEmpty()) {
            return;
        }

        Map<Id, Map<Integer, Fitness_Milestone__c>> existingByGoal = new Map<Id, Map<Integer, Fitness_Milestone__c>>();
        for (Fitness_Milestone__c milestone : [
            SELECT Id, Fitness_Goal__c, Sequence__c
            FROM Fitness_Milestone__c
            WHERE Fitness_Goal__c IN :goalsToSync.keySet()
        ]) {
            if (!existingByGoal.containsKey(milestone.Fitness_Goal__c)) {
                existingByGoal.put(milestone.Fitness_Goal__c, new Map<Integer, Fitness_Milestone__c>());
            }
            existingByGoal.get(milestone.Fitness_Goal__c).put(Integer.valueOf(milestone.Sequence__c), milestone);
        }

        List<Fitness_Milestone__c> toInsert = new List<Fitness_Milestone__c>();
        List<Fitness_Milestone__c> toUpdate = new List<Fitness_Milestone__c>();
        for (Fitness_Goal__c goal : goalsToSync.values()) {
            Map<Integer, Fitness_Milestone__c> existing = existingByGoal.containsKey(goal.Id)
                ? existingByGoal.get(goal.Id)
                : new Map<Integer, Fitness_Milestone__c>();
            List<Fitness_Milestone__c> planned = buildMilestones(goal);
            for (Fitness_Milestone__c plannedRow : planned) {
                Fitness_Milestone__c current = existing.get(Integer.valueOf(plannedRow.Sequence__c));
                if (current == null) {
                    toInsert.add(plannedRow);
                } else {
                    toUpdate.add(new Fitness_Milestone__c(
                        Id = current.Id,
                        Name = plannedRow.Name,
                        Sequence__c = plannedRow.Sequence__c,
                        Target_Date__c = plannedRow.Target_Date__c,
                        Target_Weight__c = plannedRow.Target_Weight__c,
                        Status__c = plannedRow.Status__c,
                        Message__c = plannedRow.Message__c
                    ));
                }
            }
        }
        if (!toInsert.isEmpty()) {
            insert toInsert;
        }
        if (!toUpdate.isEmpty()) {
            update toUpdate;
        }
    }

    private static Boolean hasRelevantChange(Fitness_Goal__c goal, Fitness_Goal__c oldGoal) {
        if (oldGoal == null) {
            return true;
        }
        return goal.Goal_Type__c != oldGoal.Goal_Type__c
            || goal.Start_Date__c != oldGoal.Start_Date__c
            || goal.Target_Date__c != oldGoal.Target_Date__c
            || goal.Start_Weight__c != oldGoal.Start_Weight__c
            || goal.Target_Weight__c != oldGoal.Target_Weight__c
            || goal.Current_Weight__c != oldGoal.Current_Weight__c
            || goal.Weight_Unit__c != oldGoal.Weight_Unit__c;
    }

    private static List<Fitness_Milestone__c> buildMilestones(Fitness_Goal__c goal) {
        List<Fitness_Milestone__c> rows = new List<Fitness_Milestone__c>();
        Integer firstOpen = null;
        for (Integer sequence = 1; sequence <= MILESTONE_COUNT; sequence++) {
            Decimal fraction = Decimal.valueOf(sequence) / MILESTONE_COUNT;
            Decimal targetWeight = null;
            if (goal.Start_Weight__c != null && goal.Target_Weight__c != null) {
                targetWeight = (goal.Start_Weight__c + (goal.Target_Weight__c - goal.Start_Weight__c) * fraction)
                    .setScale(1, System.RoundingMode.HALF_UP);
            }
            Date targetDate = milestoneDate(goal.Start_Date__c, goal.Target_Date__c, fraction);
            Boolean reached = hasReached(goal, targetWeight);
            String status;
            if (reached) {
                status = 'Achieved';
            } else if (targetDate != null && targetDate < Date.today()) {
                status = 'Behind';
            } else if (firstOpen == null) {
                status = 'Current';
                firstOpen = sequence;
            } else {
                status = 'Upcoming';
            }
            rows.add(new Fitness_Milestone__c(
                Name = 'Checkpoint ' + sequence,
                Fitness_Goal__c = goal.Id,
                Sequence__c = sequence,
                Target_Date__c = targetDate,
                Target_Weight__c = targetWeight,
                Status__c = status,
                Message__c = messageFor(goal, sequence, targetWeight, targetDate, status)
            ));
        }
        if (firstOpen == null) {
            for (Fitness_Milestone__c row : rows) {
                if (row.Status__c == 'Behind' || row.Status__c == 'Upcoming') {
                    row.Status__c = 'Current';
                    row.Message__c = messageFor(goal, Integer.valueOf(row.Sequence__c), row.Target_Weight__c, row.Target_Date__c, row.Status__c);
                    break;
                }
            }
        }
        return rows;
    }

    private static Date milestoneDate(Date startDate, Date targetDate, Decimal fraction) {
        if (startDate == null || targetDate == null || targetDate <= startDate) {
            return targetDate;
        }
        Integer totalDays = startDate.daysBetween(targetDate);
        Integer offset = Integer.valueOf((Decimal.valueOf(totalDays) * fraction).setScale(0, System.RoundingMode.HALF_UP));
        return startDate.addDays(offset);
    }

    private static Boolean hasReached(Fitness_Goal__c goal, Decimal targetWeight) {
        if (goal.Current_Weight__c == null || targetWeight == null) {
            return false;
        }
        if (goal.Goal_Type__c == 'Weight Gain') {
            return goal.Current_Weight__c >= targetWeight;
        }
        if (goal.Goal_Type__c == 'Maintenance') {
            return Math.abs(goal.Current_Weight__c - targetWeight) <= 0.5;
        }
        return goal.Current_Weight__c <= targetWeight;
    }

    private static String messageFor(Fitness_Goal__c goal, Integer sequence, Decimal targetWeight, Date targetDate, String status) {
        String unit = String.isBlank(goal.Weight_Unit__c) ? 'kg' : goal.Weight_Unit__c;
        String weightLabel = targetWeight == null ? 'your next weight' : targetWeight.setScale(1) + ' ' + unit;
        String dateLabel = targetDate == null ? 'your target date' : String.valueOf(targetDate);
        if (status == 'Achieved') {
            return 'Checkpoint ' + sequence + ' is yours. You reached ' + weightLabel + '.';
        }
        if (status == 'Current') {
            String gap = '';
            if (goal.Current_Weight__c != null && targetWeight != null) {
                gap = ' ' + Math.abs(goal.Current_Weight__c - targetWeight).setScale(1) + ' ' + unit + ' from here.';
            }
            return 'This is the next win: ' + weightLabel + ' by ' + dateLabel + '.' + gap;
        }
        if (status == 'Behind') {
            return 'Checkpoint ' + sequence + ' slipped, and it is still reachable. Log today and step back onto the line.';
        }
        return 'Checkpoint ' + sequence + ' is waiting at ' + weightLabel + '. One check-in at a time gets you there.';
    }
}