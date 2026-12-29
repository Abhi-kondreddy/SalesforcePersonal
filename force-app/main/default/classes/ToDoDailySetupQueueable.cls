/**
 * Runs after the nightly abandon batch. Scores yesterday's fitness to-dos and creates today's, creates today's
 * recurring to-dos, and moves due travel to-dos onto the priority list. On Sundays it also starts the weekly
 * snapshot for the week that just ended. Each step runs on its own, so one failure does not skip the rest.
 */
public without sharing class ToDoDailySetupQueueable implements Queueable {
    @TestVisible
    private static List<String> failedSteps = new List<String>();

    /**
     * @param context Queueable context.
     */
    public void execute(QueueableContext context) {
        Date today = Date.today();
        Savepoint sp1 = Database.setSavepoint();
        try {
            FitnessDailyToDoService.replaceDailyItems(today);
        } catch (Exception ex) {
            Database.rollback(sp1);
            failed('Fitness to-dos', ex);
        }
        Savepoint spCheckpoints = Database.setSavepoint();
        try {
            FitnessMilestoneService.refreshActive();
        } catch (Exception ex) {
            Database.rollback(spCheckpoints);
            failed('Fitness checkpoints', ex);
        }
        Savepoint sp2 = Database.setSavepoint();
        try {
            RecurringToDoService.generateDue(today);
        } catch (Exception ex) {
            Database.rollback(sp2);
            failed('Recurring to-dos', ex);
        }
        Savepoint sp3 = Database.setSavepoint();
        try {
            promoteTravel(today);
        } catch (Exception ex) {
            Database.rollback(sp3);
            failed('Travel to-dos', ex);
        }
        Savepoint sp4 = Database.setSavepoint();
        try {
            WeeklySnapshotQueueable.startIfSunday(today);
        } catch (Exception ex) {
            Database.rollback(sp4);
            failed('Weekly snapshot', ex);
        }
        if (!failedSteps.isEmpty()) {
            TrackerNotificationService.notifyOwner(
                'Nightly setup had a problem',
                String.join(failedSteps, ' ') + ' The other steps ran normally.',
                null
            );
        }
    }

    private static void failed(String step, Exception ex) {
        failedSteps.add(step + ' failed: ' + ex.getMessage() + '.');
    }

    /**
     * @param today The day whose Priority Start Date has arrived.
     */
    public static void promoteTravel(Date today) {
        List<To_Do__c> due = [
            SELECT Id, Priority_Start_Date__c
            FROM To_Do__c
            WHERE Type__c = :ToDoConstants.TYPE_TRAVEL
                AND Is_Priority__c = FALSE
                AND Priority_Start_Date__c <= :today
                AND Status__c NOT IN :ToDoConstants.CLOSED_STATUSES
            WITH SYSTEM_MODE
        ];
        for (To_Do__c row : due) {
            row.Is_Priority__c = true;
            row.Priority_Since__c = row.Priority_Start_Date__c == null ? today : row.Priority_Start_Date__c;
            row.Status__c = ToDoConstants.STATUS_PRIORITIZED;
            row.Source__c = ToDoConstants.SOURCE_TRAVEL_AUTO;
        }
        if (!due.isEmpty()) {
            Database.update(due, AccessLevel.SYSTEM_MODE);
        }
    }
}