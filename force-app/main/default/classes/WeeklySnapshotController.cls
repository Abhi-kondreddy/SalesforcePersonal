/**
 * Data for the Weekly Snapshot Charts tab and its Recalculate button.
 */
public with sharing class WeeklySnapshotController {
    private static final List<String> VIEW_FIELDS = new List<String>{
        'Id', 'Name', 'Week_Start__c', 'Week_End__c', 'Week_Key__c', 'Last_Calculated__c', 'Overall_Score__c',
        'Total_Spent__c', 'Expense_Count__c', 'Weekly_Budget__c', 'Budget_Used_Percent__c', 'Top_Category__c',
        'Largest_Expense__c', 'Spend_Change_Percent__c', 'Expense_Score__c',
        'Income_Received__c', 'Net_Saved__c', 'Savings_Rate__c', 'Bills_Paid__c', 'Bills_Paid_Count__c',
        'Bills_Overdue__c', 'Bills_Due_Next_Week__c',
        'Avg_Calories__c', 'Avg_Protein_g__c', 'Cardio_Minutes__c', 'Workout_Minutes__c', 'Workout_Sessions__c',
        'Calories_Burned__c', 'Start_Weight__c', 'End_Weight__c', 'Weight_Change__c', 'Fitness_Days_On_Target__c',
        'Fitness_Score__c',
        'Videos_Posted__c', 'Posting_Goal__c', 'Views_Gained__c', 'Followers_Gained__c', 'Comments_Received__c',
        'Ideas_Created__c', 'Ideas_Moved_Stage__c', 'Content_Score__c',
        'ToDos_Completed__c', 'ToDos_Created__c', 'ToDos_Abandoned__c', 'Progress_Entries__c', 'Time_Spent_Minutes__c',
        'Recurring_Completed__c', 'Recurring_Due__c', 'ToDo_Score__c',
        'Trip_Spend__c', 'Trips_Active__c', 'Next_Trip__c', 'Chart_Data__c'
    };

    public class SnapshotView {
        @AuraEnabled public Weekly_Snapshot__c current;
        @AuraEnabled public Weekly_Snapshot__c previous;
        @AuraEnabled public String chartData;
    }

    /**
     * @param recordId Weekly snapshot Id.
     * @return The snapshot, its chart JSON, and the previous week's snapshot when one exists.
     */
    @AuraEnabled
    public static SnapshotView getSnapshotView(Id recordId) {
        try {
            Weekly_Snapshot__c current = requireSnapshot(recordId);
            SnapshotView view = new SnapshotView();
            view.current = current;
            view.chartData = current.Chart_Data__c;
            if (current.Week_Start__c != null) {
                String previousKey = WeeklySnapshotService.weekKey(current.Week_Start__c.addDays(-7));
                List<Weekly_Snapshot__c> previous = Database.query(
                    'SELECT ' + String.join(VIEW_FIELDS, ', ') +
                    ' FROM Weekly_Snapshot__c WHERE Week_Key__c = :previousKey WITH SYSTEM_MODE LIMIT 1'
                );
                view.previous = previous.isEmpty() ? null : previous[0];
            }
            return view;
        } catch (AuraHandledException ex) {
            throw ex;
        } catch (Exception ex) {
            throw handled('Unable to load the weekly snapshot: ' + ex.getMessage());
        }
    }

    public class CurrentWeekView {
        @AuraEnabled public Weekly_Snapshot__c current;
        @AuraEnabled public Integer daysLeft;
        @AuraEnabled public Id lastWeekId;
        @AuraEnabled public Decimal lastWeekScore;
        @AuraEnabled public String lastWeekFocus;
        @AuraEnabled public Boolean lastWeekReflected;
    }

    /**
     * @param clientDate Today in the user's time zone.
     * @return The week in progress scored live, plus last week's score and focus.
     */
    @AuraEnabled(cacheable=true)
    public static CurrentWeekView getCurrentWeek(Date clientDate) {
        try {
            Date today = clientDate == null ? Date.today() : clientDate;
            CurrentWeekView view = new CurrentWeekView();
            view.current = WeeklySnapshotService.preview(today);
            view.daysLeft = today.daysBetween(view.current.Week_End__c);
            String lastKey = WeeklySnapshotService.weekKey(WeeklySnapshotService.weekStartFor(today).addDays(-7));
            for (Weekly_Snapshot__c last : [
                SELECT Id, Overall_Score__c, Next_Week_Focus__c, Week_Rating__c, Went_Well__c, Needs_Work__c
                FROM Weekly_Snapshot__c
                WHERE Week_Key__c = :lastKey
                WITH SYSTEM_MODE
                LIMIT 1
            ]) {
                view.lastWeekId = last.Id;
                view.lastWeekScore = last.Overall_Score__c;
                view.lastWeekFocus = last.Next_Week_Focus__c;
                view.lastWeekReflected = last.Week_Rating__c != null || String.isNotBlank(last.Went_Well__c)
                    || String.isNotBlank(last.Needs_Work__c) || String.isNotBlank(last.Next_Week_Focus__c);
            }
            return view;
        } catch (Exception ex) {
            throw handled('Unable to score this week: ' + ex.getMessage());
        }
    }

    /**
     * @param recordId Weekly snapshot Id to rebuild from current data.
     */
    @AuraEnabled
    public static void recalculate(Id recordId) {
        try {
            Weekly_Snapshot__c current = requireSnapshot(recordId);
            WeeklySnapshotService.build(current.Week_Start__c);
        } catch (AuraHandledException ex) {
            throw ex;
        } catch (Exception ex) {
            throw handled('Unable to recalculate the week: ' + ex.getMessage());
        }
    }

    private static Weekly_Snapshot__c requireSnapshot(Id recordId) {
        if (recordId == null) {
            throw handled('Choose a weekly snapshot.');
        }
        List<Weekly_Snapshot__c> rows = Database.query(
            'SELECT ' + String.join(VIEW_FIELDS, ', ') +
            ' FROM Weekly_Snapshot__c WHERE Id = :recordId WITH SYSTEM_MODE LIMIT 1'
        );
        if (rows.isEmpty()) {
            throw handled('That weekly snapshot could not be found.');
        }
        return rows[0];
    }

    private static AuraHandledException handled(String message) {
        AuraHandledException ex = new AuraHandledException(message);
        ex.setMessage(message);
        return ex;
    }
}