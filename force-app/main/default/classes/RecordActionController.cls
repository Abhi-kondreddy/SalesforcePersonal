/**
 * Backs the one-click buttons in record page headers. Each button sends an action key; the result tells the
 * page what to say and, for navigation buttons, which record or link to open.
 */
public with sharing class RecordActionController {
    @TestVisible
    private static final String STAGE_DROPPED = 'Dropped';

    /**
     * @param recordId Record on the page.
     * @param action Action key, for example todo.priority.
     * @param value Optional choice from a picker, such as a linked record Id or a rating.
     * @return Message to show, plus an optional record Id or URL to open.
     */
    @AuraEnabled
    public static Result run(Id recordId, String action, String value) {
        try {
            if (recordId == null || String.isBlank(action)) {
                throw handled('Open a record before using this button.');
            }
            switch on action {
                when 'todo.priority' {
                    ToDoController.graduateToPriority(recordId);
                    return message('Added to your priority list.');
                }
                when 'todo.unpriority' {
                    return removeFromPriority(recordId);
                }
                when 'todo.start' {
                    return setToDoStatus(recordId, ToDoConstants.STATUS_IN_PROGRESS, 'Marked in progress.');
                }
                when 'todo.complete' {
                    Boolean isBill = [SELECT Recurring_Bill__c FROM To_Do__c WHERE Id = :recordId WITH SYSTEM_MODE].Recurring_Bill__c != null;
                    return setToDoStatus(recordId, ToDoConstants.STATUS_COMPLETED,
                        isBill ? 'Paid. The bill moved to its next due date and the expense is logged in Money.' : 'Nice work, the to-do is complete.');
                }
                when 'todo.snooze' {
                    return snoozeToDo(recordId);
                }
                when 'todo.cancel' {
                    ToDoController.cancelToDo(recordId);
                    return message('The to-do is cancelled.');
                }
                when 'todo.openRule' {
                    To_Do__c row = [SELECT Recurring_To_Do__c FROM To_Do__c WHERE Id = :recordId WITH SYSTEM_MODE];
                    if (row.Recurring_To_Do__c == null) {
                        throw handled('This to-do was not created by a recurring rule.');
                    }
                    return open(row.Recurring_To_Do__c, null);
                }
                when 'todo.openBill' {
                    To_Do__c row = [SELECT Recurring_Bill__c FROM To_Do__c WHERE Id = :recordId WITH SYSTEM_MODE];
                    if (row.Recurring_Bill__c == null) {
                        throw handled('This to-do is not linked to a bill.');
                    }
                    return open(row.Recurring_Bill__c, null);
                }
                when 'todo.progressInfo' {
                    return progressInfo(recordId);
                }
                when 'recurring.pause' {
                    return setRecurringActive(recordId, false);
                }
                when 'recurring.resume' {
                    return setRecurringActive(recordId, true);
                }
                when 'recurring.generate' {
                    return generateRecurringNow(recordId);
                }
                when 'bill.paid' {
                    return payBill(recordId);
                }
                when 'bill.skip' {
                    return skipBill(recordId);
                }
                when 'bill.pause', 'bill.resume' {
                    return setBillActive(recordId, action == 'bill.resume');
                }
                when 'deposit.activate', 'deposit.deactivate' {
                    Boolean active = action == 'deposit.activate';
                    Database.update(new Deposited_Account__c(Id = recordId, Active__c = active), AccessLevel.SYSTEM_MODE);
                    return message(active ? 'The account is active again.' : 'The account is hidden from the Paid from and income pickers.');
                }
                when 'idea.priority' {
                    ContentIdeaController.setPriority(recordId, true);
                    return message('The idea is now a priority and its tasks were created.');
                }
                when 'idea.unpriority' {
                    ContentIdeaController.setPriority(recordId, false);
                    return message('The idea is no longer a priority.');
                }
                when 'idea.next' {
                    return nextIdeaStage(recordId);
                }
                when 'idea.drop' {
                    ContentIdeaController.moveStage(recordId, STAGE_DROPPED);
                    return message('The idea is dropped.');
                }
                when 'idea.linkPost' {
                    PostedContentController.linkPost(requireId(value, 'Choose a posted video.'), recordId);
                    return message('The posted video is linked to this idea.');
                }
                when 'shot.shot', 'shot.edited', 'shot.posted' {
                    String status = action.substringAfter('.').capitalize();
                    TripPlannerController.updateShotStatus(recordId, status);
                    return message('Shot marked ' + status.toLowerCase() + '.');
                }
                when 'post.open' {
                    Posted_Content__c post = [SELECT Post_Url__c FROM Posted_Content__c WHERE Id = :recordId WITH SYSTEM_MODE];
                    if (String.isBlank(post.Post_Url__c)) {
                        throw handled('This post has no link.');
                    }
                    return open(null, post.Post_Url__c);
                }
                when 'post.linkIdea' {
                    PostedContentController.linkPost(recordId, requireId(value, 'Choose an idea.'));
                    return message('The post is linked to the idea.');
                }
                when 'post.stopTracking' {
                    return setTracking(recordId, 'Stopped', 'Stat snapshots for this post are stopped. Its view totals still update nightly.');
                }
                when 'post.resumeTracking' {
                    return resumeTracking(recordId);
                }
                when 'account.sync' {
                    SocialSyncController.startSync(recordId);
                    return message('Sync started. Numbers update in a few minutes.');
                }
                when 'account.activate', 'account.deactivate' {
                    Boolean active = action == 'account.activate';
                    Database.update(new Social_Account__c(Id = recordId, Is_Active__c = active), AccessLevel.SYSTEM_MODE);
                    return message(active ? 'The channel is active again.' : 'The channel is paused and hidden from the dashboard.');
                }
                when 'trip.start' {
                    return setTripStatus(recordId, 'In Progress', 'Have a great trip!');
                }
                when 'trip.complete' {
                    return setTripStatus(recordId, 'Completed', 'Welcome back. The trip is completed.');
                }
                when 'trip.copyPacking' {
                    Integer copied = TripPlannerController.copyPackingList(requireId(value, 'Choose a trip to copy from.'), recordId);
                    return message(copied == 1 ? 'Copied 1 packing item.' : 'Copied ' + copied + ' packing items.');
                }
                when 'booking.paid' {
                    Booking__c booking = new Booking__c(Id = recordId, Payment_Status__c = 'Paid');
                    if (String.isNotBlank(value)) {
                        booking.Paid_From_Account__c = Id.valueOf(value);
                    }
                    Database.update(booking, AccessLevel.SYSTEM_MODE);
                    return message('The booking is marked paid and logged as a trip expense.');
                }
                when 'place.visited' {
                    Decimal rating = String.isBlank(value) ? null : Decimal.valueOf(value);
                    TripPlannerController.updatePlaceStatus(recordId, 'Visited', rating);
                    return message('Marked visited.');
                }
                when 'place.skip' {
                    TripPlannerController.updatePlaceStatus(recordId, 'Skipped', null);
                    return message('Marked skipped.');
                }
                when 'category.activate', 'category.deactivate' {
                    Boolean active = action == 'category.activate';
                    Database.update(new Expense_Category__c(Id = recordId, Is_Active__c = active), AccessLevel.SYSTEM_MODE);
                    return message(active ? 'The category is active again.' : 'The category is hidden from expense logging.');
                }
                when 'goal.activate' {
                    return activateGoal(recordId);
                }
                when 'snapshot.recalculate' {
                    WeeklySnapshotController.recalculate(recordId);
                    return message('The week was recalculated from your latest data.');
                }
                when else {
                    throw handled('This button is not set up yet.');
                }
            }
        } catch (AuraHandledException ex) {
            throw ex;
        } catch (Exception ex) {
            throw handled('That did not work: ' + messageFor(ex));
        }
    }

    /**
     * @param recordId Record on the page.
     * @param kind Picker to fill: idea.linkPost, post.linkIdea, trip.copyPacking, or booking.paid.
     * @return Choices for the picker.
     */
    @AuraEnabled
    public static List<Option> getOptions(Id recordId, String kind) {
        try {
            List<Option> options = new List<Option>();
            if (kind == 'idea.linkPost') {
                for (Posted_Content__c post : [
                    SELECT Id, Title__c, Name, Platform__c, Published_At__c
                    FROM Posted_Content__c
                    WHERE Content_Idea__c = NULL AND Availability__c = 'Live'
                    WITH SYSTEM_MODE
                    ORDER BY Published_At__c DESC NULLS LAST
                    LIMIT 200
                ]) {
                    String title = String.isBlank(post.Title__c) ? post.Name : post.Title__c;
                    String day = post.Published_At__c == null ? '' : ' · ' + post.Published_At__c.format('MMM d');
                    options.add(new Option(title + ' (' + post.Platform__c + day + ')', post.Id));
                }
            } else if (kind == 'post.linkIdea') {
                for (Content_Idea__c idea : [
                    SELECT Id, Name, Stage__c
                    FROM Content_Idea__c
                    WHERE Stage__c NOT IN ('Archived', 'Dropped')
                    WITH SYSTEM_MODE
                    ORDER BY LastModifiedDate DESC
                    LIMIT 200
                ]) {
                    options.add(new Option(idea.Name + ' (' + idea.Stage__c + ')', idea.Id));
                }
            } else if (kind == 'trip.copyPacking') {
                for (Trip__c trip : [
                    SELECT Id, Name, Start_Date__c, (SELECT Id FROM Packing_Items__r LIMIT 1)
                    FROM Trip__c
                    WHERE Id != :recordId
                    WITH SYSTEM_MODE
                    ORDER BY Start_Date__c DESC NULLS LAST
                    LIMIT 200
                ]) {
                    if (!trip.Packing_Items__r.isEmpty()) {
                        String day = trip.Start_Date__c == null ? '' : ' (' + Datetime.newInstance(trip.Start_Date__c, Time.newInstance(0, 0, 0, 0)).format('MMM yyyy') + ')';
                        options.add(new Option(trip.Name + day, trip.Id));
                    }
                }
            } else if (kind == 'booking.paid') {
                Booking__c booking = [SELECT Paid_From_Account__c, Paid_From_Account__r.Name FROM Booking__c WHERE Id = :recordId WITH SYSTEM_MODE];
                options.add(new Option(
                    booking.Paid_From_Account__c == null ? 'No account' : 'Keep ' + booking.Paid_From_Account__r.Name,
                    ''
                ));
                for (Deposited_Account__c account : [
                    SELECT Id, Name FROM Deposited_Account__c
                    WHERE Active__c = TRUE AND Id != :booking.Paid_From_Account__c
                    WITH SYSTEM_MODE
                    ORDER BY Name
                    LIMIT 200
                ]) {
                    options.add(new Option(account.Name, account.Id));
                }
            } else {
                throw handled('Unknown picker.');
            }
            return options;
        } catch (AuraHandledException ex) {
            throw ex;
        } catch (Exception ex) {
            throw handled('Unable to load the choices: ' + messageFor(ex));
        }
    }

    private static Result removeFromPriority(Id todoId) {
        To_Do__c row = requireTodo(todoId);
        if (row.Is_Priority__c != true) {
            return message('This to-do is not on the priority list.');
        }
        To_Do__c updateRow = new To_Do__c(Id = row.Id, Is_Priority__c = false);
        if (row.Status__c == ToDoConstants.STATUS_PRIORITIZED) {
            updateRow.Status__c = ToDoConstants.STATUS_PLANNED;
        }
        Database.update(updateRow, AccessLevel.SYSTEM_MODE);
        return message('Removed from your priority list.');
    }

    private static Result setToDoStatus(Id todoId, String status, String done) {
        To_Do__c row = requireTodo(todoId);
        if (row.Status__c == status) {
            return message('The to-do is already ' + status.toLowerCase() + '.');
        }
        if (row.Status__c == ToDoConstants.STATUS_CANCELLED) {
            throw handled('Cancelled to-dos cannot change status here. Edit the record to reopen it.');
        }
        To_Do__c updateRow = new To_Do__c(Id = row.Id, Status__c = status);
        if (status == ToDoConstants.STATUS_COMPLETED) {
            updateRow.Completed_Date__c = Date.today();
        }
        Database.update(updateRow, AccessLevel.SYSTEM_MODE);
        return message(done);
    }

    private static Result snoozeToDo(Id todoId) {
        To_Do__c row = requireTodo(todoId);
        if (ToDoConstants.CLOSED_STATUSES.contains(row.Status__c)) {
            throw handled('Completed or cancelled to-dos cannot be snoozed.');
        }
        Date tomorrow = Date.today().addDays(1);
        Database.update(new To_Do__c(Id = row.Id, Due_Date__c = tomorrow), AccessLevel.SYSTEM_MODE);
        return message('Snoozed. It is now due tomorrow.');
    }

    private static Result progressInfo(Id todoId) {
        To_Do__c row = requireTodo(todoId);
        Result result = new Result();
        result.name = row.Name;
        List<To_Do_Progress__c> latest = [
            SELECT Progress_Percent__c
            FROM To_Do_Progress__c
            WHERE To_Do__c = :todoId AND Progress_Percent__c != NULL
            WITH SYSTEM_MODE
            ORDER BY Progress_Date__c DESC
            LIMIT 1
        ];
        result.percent = latest.isEmpty() ? null : latest[0].Progress_Percent__c;
        return result;
    }

    private static Result setRecurringActive(Id ruleId, Boolean active) {
        Database.update(new Recurring_To_Do__c(Id = ruleId, Is_Active__c = active), AccessLevel.SYSTEM_MODE);
        return message(active ? 'Resumed. New to-dos will be created on schedule.' : 'Paused. No new to-dos will be created.');
    }

    private static Result generateRecurringNow(Id ruleId) {
        Recurring_To_Do__c rule = [
            SELECT Is_Active__c, Next_Occurrence_Date__c
            FROM Recurring_To_Do__c
            WHERE Id = :ruleId
            WITH SYSTEM_MODE
        ];
        if (rule.Is_Active__c != true || rule.Next_Occurrence_Date__c == null) {
            throw handled('This rule is paused or has no upcoming dates.');
        }
        Date occurrence = rule.Next_Occurrence_Date__c < Date.today() ? Date.today() : rule.Next_Occurrence_Date__c;
        RecurringToDoService.generateEarly(ruleId, occurrence);
        return message('Created the to-do due ' + Datetime.newInstance(occurrence, Time.newInstance(0, 0, 0, 0)).format('EEE, MMM d') + '.');
    }

    private static Result payBill(Id billId) {
        requireActiveBill(billId);
        RecurringBillService.markPaid(billId, Date.today());
        return message('Paid and logged in Money. Next due ' + dayLabel(requireActiveBill(billId).Next_Due_Date__c) + '.');
    }

    private static Result skipBill(Id billId) {
        requireActiveBill(billId);
        Date next = RecurringBillService.skip(billId);
        return message('Skipped without logging a payment. Next due ' + dayLabel(next) + '.');
    }

    private static Result setBillActive(Id billId, Boolean active) {
        Database.update(new Recurring_Bill__c(Id = billId, Active__c = active), AccessLevel.SYSTEM_MODE);
        if (!active) {
            return message('Paused. No reminders or payments until you resume it.');
        }
        Date next = [SELECT Next_Due_Date__c FROM Recurring_Bill__c WHERE Id = :billId WITH SYSTEM_MODE].Next_Due_Date__c;
        return message('Resumed. Paused months were skipped, nothing was logged for them.' + (next == null ? '' : ' Next due ' + dayLabel(next) + '.'));
    }

    private static Recurring_Bill__c requireActiveBill(Id billId) {
        Recurring_Bill__c bill = [SELECT Active__c, Next_Due_Date__c, Frequency__c FROM Recurring_Bill__c WHERE Id = :billId WITH SYSTEM_MODE];
        if (bill.Active__c != true) {
            throw handled('This bill is paused. Resume it first.');
        }
        if (bill.Next_Due_Date__c == null) {
            throw handled('Set a next due date on this bill first.');
        }
        return bill;
    }

    private static String dayLabel(Date day) {
        return Datetime.newInstance(day, Time.newInstance(0, 0, 0, 0)).format('EEE, MMM d');
    }

    private static Result nextIdeaStage(Id ideaId) {
        Content_Idea__c idea = [SELECT Stage__c, Format__c FROM Content_Idea__c WHERE Id = :ideaId WITH SYSTEM_MODE];
        if (ContentStageConfig.isTerminal(idea.Stage__c)) {
            throw handled('This idea is already ' + idea.Stage__c.toLowerCase() + '.');
        }
        String next = ContentStageConfig.nextStage(idea.Stage__c, idea.Format__c);
        if (next == null) {
            throw handled('This idea is already at the last stage.');
        }
        ContentIdeaController.moveStage(ideaId, next);
        return message('Moved to ' + next + '.');
    }

    private static Result setTracking(Id postId, String status, String done) {
        Database.update(new Posted_Content__c(Id = postId, Tracking_Status__c = status, Tracking_Manual__c = true), AccessLevel.SYSTEM_MODE);
        return message(done);
    }

    private static Result resumeTracking(Id postId) {
        Posted_Content__c post = [
            SELECT Published_At__c, Social_Account__r.Platform_Config__c FROM Posted_Content__c WHERE Id = :postId WITH SYSTEM_MODE
        ];
        Integer days = post.Published_At__c == null ? 0 : post.Published_At__c.date().daysBetween(Date.today());
        String scheduled = SocialMetricsBatch.trackingStatus(days, SocialPlatformConfig.get(post.Social_Account__r.Platform_Config__c));
        if (scheduled == 'Stopped') {
            setTracking(postId, 'Weekly', null);
            return message('Weekly stat snapshots are back on for this post. Use Stop Tracking to end them.');
        }
        Database.update(new Posted_Content__c(Id = postId, Tracking_Status__c = scheduled, Tracking_Manual__c = false), AccessLevel.SYSTEM_MODE);
        return message('Tracking is back on its normal schedule: ' + scheduled.toLowerCase() + ' snapshots.');
    }

    private static Result setTripStatus(Id tripId, String status, String done) {
        Database.update(new Trip__c(Id = tripId, Status__c = status), AccessLevel.SYSTEM_MODE);
        return message(done);
    }

    private static Result activateGoal(Id goalId) {
        List<Fitness_Goal__c> others = [SELECT Id FROM Fitness_Goal__c WHERE Active__c = TRUE AND Id != :goalId WITH SYSTEM_MODE];
        for (Fitness_Goal__c other : others) {
            other.Active__c = false;
        }
        Database.update(others, AccessLevel.SYSTEM_MODE);
        Database.update(new Fitness_Goal__c(Id = goalId, Active__c = true), AccessLevel.SYSTEM_MODE);
        return message(others.isEmpty() ? 'This is now your active goal.' : 'This is now your active goal. The previous goal was switched off.');
    }

    private static To_Do__c requireTodo(Id todoId) {
        To_Do__c row = ToDoSelector.selectById(todoId);
        if (row == null) {
            throw handled('That to-do could not be found.');
        }
        return row;
    }

    private static Id requireId(String value, String prompt) {
        if (String.isBlank(value)) {
            throw handled(prompt);
        }
        return Id.valueOf(value);
    }

    private static Result message(String text) {
        Result result = new Result();
        result.message = text;
        return result;
    }

    private static Result open(Id recordId, String url) {
        Result result = new Result();
        result.openRecordId = recordId;
        result.openUrl = url;
        return result;
    }

    private static String messageFor(Exception ex) {
        if (ex instanceof DmlException && ((DmlException) ex).getNumDml() > 0) {
            return ((DmlException) ex).getDmlMessage(0);
        }
        return ex.getMessage();
    }

    private static AuraHandledException handled(String message) {
        AuraHandledException error = new AuraHandledException(message);
        error.setMessage(message);
        return error;
    }

    public class Result {
        @AuraEnabled public String message;
        @AuraEnabled public Id openRecordId;
        @AuraEnabled public String openUrl;
        @AuraEnabled public String name;
        @AuraEnabled public Decimal percent;
    }

    public class Option {
        @AuraEnabled public String label;
        @AuraEnabled public String value;

        public Option(String label, String value) {
            this.label = label;
            this.value = value;
        }
    }
}