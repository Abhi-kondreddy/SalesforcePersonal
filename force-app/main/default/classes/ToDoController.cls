/**
 * Entry point for the Main app home page, master to-do list, priority graduation, and daily progress.
 */
public with sharing class ToDoController {
    /**
     * @param clientDate The user's local date. Today's fitness to-dos are created when they do not exist yet.
     * @return Counts and cards for the home page.
     */
    @AuraEnabled
    public static HomeSnapshot getHomeSnapshot(Date clientDate) {
        try {
            Date snapshotDate = clientDate == null ? Date.today() : clientDate;
            FitnessDailyToDoService.ensureDailyItems(snapshotDate);
            RecurringToDoService.generateDue(snapshotDate);
            List<To_Do__c> priorityRows = ToDoSelector.selectPriorityItems();
            List<To_Do__c> fitnessRows = orderFitness(ToDoSelector.selectFitnessForDate(snapshotDate));
            List<To_Do__c> travelRows = ToDoSelector.selectTravelBoard();

            Set<Id> progressIds = new Map<Id, To_Do__c>(priorityRows).keySet();
            Map<Id, ProgressRollup> rollups = rollupsFor(progressIds, snapshotDate);

            HomeSnapshot snapshot = new HomeSnapshot();
            snapshot.snapshotDate = snapshotDate;
            snapshot.userName = UserInfo.getFirstName();
            snapshot.priorityItems = sortPriority(toCards(priorityRows, rollups, snapshotDate));
            snapshot.fitnessItems = toCards(fitnessRows, new Map<Id, ProgressRollup>(), snapshotDate);
            snapshot.travelItems = toCards(travelRows, new Map<Id, ProgressRollup>(), snapshotDate);
            List<To_Do__c> billRows = ToDoSelector.selectBillTodos(snapshotDate.addDays(7));
            Map<Id, To_Do__c> billRowById = new Map<Id, To_Do__c>(billRows);
            snapshot.billItems = toCards(billRows, new Map<Id, ProgressRollup>(), snapshotDate);
            for (ToDoCard card : snapshot.billItems) {
                To_Do__c row = billRowById.get(card.recordId);
                card.billId = row.Recurring_Bill__c;
                card.billAmount = row.Recurring_Bill__r?.Amount__c;
            }
            snapshot.priorityCount = snapshot.priorityItems.size();
            Integer needsUpdate = 0;
            for (ToDoCard card : snapshot.priorityItems) {
                if (card.needsUpdate == true) {
                    needsUpdate++;
                }
            }
            snapshot.needsUpdateCount = needsUpdate;
            Integer fitnessCompleted = 0;
            for (ToDoCard card : snapshot.fitnessItems) {
                if (card.status == ToDoConstants.STATUS_COMPLETED) {
                    fitnessCompleted++;
                }
            }
            snapshot.fitnessCompletedCount = fitnessCompleted;
            snapshot.fitnessTotalCount = snapshot.fitnessItems.size();
            snapshot.unreadCommentCount = [
                SELECT COUNT()
                FROM Content_Comment__c
                WHERE Status__c = 'New' AND Is_Owner_Reply__c = FALSE
                WITH SYSTEM_MODE
            ];
            return snapshot;
        } catch (AuraHandledException ex) {
            throw ex;
        } catch (Exception ex) {
            throw handled('Unable to load the home page: ' + messageFor(ex));
        }
    }

    /**
     * @param searchText Optional title, subtype, or description search.
     * @param typeFilter Optional type.
     * @param statusFilter Optional status.
     * @return Master-list cards. Daily fitness items are not included.
     */
    @AuraEnabled
    public static List<ToDoCard> getMasterList(String searchText, String typeFilter, String statusFilter) {
        try {
            List<To_Do__c> rows = ToDoSelector.selectMaster(searchText, typeFilter, statusFilter);
            Map<Id, ProgressRollup> rollups = rollupsFor(new Map<Id, To_Do__c>(rows).keySet(), Date.today());
            return toCards(rows, rollups, Date.today());
        } catch (AuraHandledException ex) {
            throw ex;
        } catch (Exception ex) {
            throw handled('Unable to load the to-do list: ' + messageFor(ex));
        }
    }

    /**
     * @param input Values for the new to-do.
     * @return Id of the created to-do.
     */
    @AuraEnabled
    public static Id createToDo(ToDoInput input) {
        try {
            requireInput(input);
            To_Do__c row = new To_Do__c(
                Name = input.name.trim(),
                Description__c = input.description,
                Type__c = input.type,
                Sub_Type__c = blankToNull(input.subType),
                Status__c = ToDoConstants.STATUS_NEW,
                Source__c = ToDoConstants.SOURCE_MANUAL,
                Due_Date__c = input.dueDate,
                Priority_Level__c = blankToNull(input.priorityLevel),
                Priority_Start_Date__c = input.priorityStartDate,
                Trip__c = input.tripId,
                Content_Idea__c = input.contentIdeaId
            );
            if (input.moveToPriority == true) {
                applyPriority(row, Date.today());
            }
            Database.insert(row, AccessLevel.SYSTEM_MODE);
            return row.Id;
        } catch (AuraHandledException ex) {
            throw ex;
        } catch (Exception ex) {
            throw handled('Unable to add the to-do: ' + messageFor(ex));
        }
    }

    /**
     * @param input Fields to save.
     * @return Id of the updated to-do.
     */
    @AuraEnabled
    public static Id updateToDo(ToDoInput input) {
        try {
            if (input == null || input.recordId == null) {
                throw handled('Choose a to-do to update.');
            }
            To_Do__c row = requireTodo(input.recordId);
            if (String.isBlank(input.name) || String.isBlank(input.type)) {
                throw handled('Title and type are required.');
            }
            row.Name = input.name.trim();
            row.Description__c = input.description;
            row.Type__c = input.type;
            row.Sub_Type__c = blankToNull(input.subType);
            row.Due_Date__c = input.dueDate;
            row.Priority_Level__c = blankToNull(input.priorityLevel);
            row.Priority_Start_Date__c = input.priorityStartDate;
            row.Trip__c = input.tripId;
            if (input.contentIdeaId != null) {
                row.Content_Idea__c = input.contentIdeaId;
            }
            if (String.isNotBlank(input.status)) {
                row.Status__c = input.status;
            }
            if (input.moveToPriority == true && row.Is_Priority__c != true) {
                applyPriority(row, Date.today());
            }
            if (row.Status__c == ToDoConstants.STATUS_COMPLETED) {
                if (row.Completed_Date__c == null) {
                    row.Completed_Date__c = Date.today();
                }
            } else {
                row.Completed_Date__c = null;
            }
            Database.update(writableTodo(row), AccessLevel.SYSTEM_MODE);
            return row.Id;
        } catch (AuraHandledException ex) {
            throw ex;
        } catch (Exception ex) {
            throw handled('Unable to update the to-do: ' + messageFor(ex));
        }
    }

    /**
     * @param todoId To-do to move onto the priority list.
     */
    @AuraEnabled
    public static void graduateToPriority(Id todoId) {
        try {
            To_Do__c row = requireTodo(todoId);
            if (ToDoConstants.CLOSED_STATUSES.contains(row.Status__c)) {
                throw handled('Completed or cancelled to-dos cannot move to Priority.');
            }
            applyPriority(row, Date.today());
            Database.update(
                new To_Do__c(
                    Id = row.Id,
                    Is_Priority__c = true,
                    Priority_Since__c = row.Priority_Since__c,
                    Status__c = row.Status__c
                ),
                AccessLevel.SYSTEM_MODE
            );
        } catch (AuraHandledException ex) {
            throw ex;
        } catch (Exception ex) {
            throw handled('Unable to move the to-do to Priority: ' + messageFor(ex));
        }
    }

    /**
     * @param todoId To-do to cancel.
     */
    @AuraEnabled
    public static void cancelToDo(Id todoId) {
        try {
            To_Do__c row = requireTodo(todoId);
            Database.update(new To_Do__c(Id = row.Id, Status__c = ToDoConstants.STATUS_CANCELLED), AccessLevel.SYSTEM_MODE);
        } catch (AuraHandledException ex) {
            throw ex;
        } catch (Exception ex) {
            throw handled('Unable to cancel the to-do: ' + messageFor(ex));
        }
    }

    /**
     * Saves the user's progress for one day. One hundred percent, or Mark Complete, finishes the to-do.
     *
     * @param todoId Priority to-do.
     * @param progressPercent Completion percent from 0 to 100.
     * @param details What was done.
     * @param timeSpentMinutes Minutes spent. Optional.
     * @param markComplete Finish the to-do even when the percent is below 100.
     * @param progressDate Day being logged. Defaults to today.
     * @return Id of the progress entry.
     */
    @AuraEnabled
    public static Id logProgress(
        Id todoId,
        Decimal progressPercent,
        String details,
        Decimal timeSpentMinutes,
        Boolean markComplete,
        Date progressDate,
        String status,
        String reason
    ) {
        try {
            To_Do__c row = requireTodo(todoId);
            if (row.Status__c == ToDoConstants.STATUS_COMPLETED) {
                throw handled('This to-do is completed. Change the status if you want to log progress again.');
            }
            if (row.Status__c == ToDoConstants.STATUS_CANCELLED) {
                throw handled('Cancelled to-dos cannot take progress.');
            }
            if (progressPercent != null && (progressPercent < 0 || progressPercent > 100)) {
                throw handled('Progress percent must be between 0 and 100.');
            }
            if (timeSpentMinutes != null && timeSpentMinutes < 0) {
                throw handled('Time spent cannot be negative.');
            }
            Date activityDate = progressDate == null ? Date.today() : progressDate;
            if (activityDate > Date.today()) {
                throw handled('Progress cannot be logged for a future date.');
            }
            Boolean complete =
                markComplete == true ||
                status == ToDoConstants.STATUS_COMPLETED ||
                (progressPercent != null && progressPercent >= 100);
            String resolvedStatus = complete
                ? ToDoConstants.STATUS_COMPLETED
                : (String.isBlank(status) ? ToDoConstants.STATUS_IN_PROGRESS : status);
            To_Do_Progress__c entry = new To_Do_Progress__c(
                Unique_Key__c = ToDoConstants.progressKey(todoId, activityDate),
                To_Do__c = todoId,
                Progress_Date__c = activityDate,
                Status__c = resolvedStatus,
                Reason__c = blankToNull(reason),
                Progress_Percent__c = progressPercent,
                Details__c = details,
                Time_Spent_Minutes__c = timeSpentMinutes,
                Entry_Type__c = ToDoConstants.ENTRY_USER,
                Mark_Complete__c = complete
            );
            Database.upsert(entry, To_Do_Progress__c.Unique_Key__c, true, AccessLevel.SYSTEM_MODE);
            return entry.Id;
        } catch (AuraHandledException ex) {
            throw ex;
        } catch (Exception ex) {
            throw handled('Unable to log progress: ' + messageFor(ex));
        }
    }

    /**
     * @param todoId Parent to-do.
     * @return Progress timeline, newest first.
     */
    @AuraEnabled
    public static List<To_Do_Progress__c> getProgressHistory(Id todoId) {
        try {
            return ToDoSelector.selectHistory(todoId);
        } catch (Exception ex) {
            throw handled('Unable to load progress: ' + messageFor(ex));
        }
    }

    private static To_Do__c writableTodo(To_Do__c source) {
        return new To_Do__c(
            Id = source.Id,
            Name = source.Name,
            Description__c = source.Description__c,
            Type__c = source.Type__c,
            Sub_Type__c = source.Sub_Type__c,
            Status__c = source.Status__c,
            Is_Priority__c = source.Is_Priority__c,
            Priority_Level__c = source.Priority_Level__c,
            Priority_Since__c = source.Priority_Since__c,
            Priority_Start_Date__c = source.Priority_Start_Date__c,
            Due_Date__c = source.Due_Date__c,
            Trip__c = source.Trip__c,
            Content_Idea__c = source.Content_Idea__c,
            Completed_Date__c = source.Completed_Date__c
        );
    }

    /**
     * Puts a to-do on the priority list and reopens it when it was parked, missed, or abandoned.
     *
     * @param row To-do to change in memory.
     * @param priorityDate Date it joins the priority list when it has no date yet.
     */
    public static void applyPriority(To_Do__c row, Date priorityDate) {
        row.Is_Priority__c = true;
        if (row.Priority_Since__c == null) {
            row.Priority_Since__c = priorityDate == null ? Date.today() : priorityDate;
        }
        if (ToDoConstants.REOPEN_TO_PRIORITY.contains(row.Status__c) || String.isBlank(row.Status__c)) {
            row.Status__c = ToDoConstants.STATUS_PRIORITIZED;
        }
    }

    private static To_Do__c requireTodo(Id todoId) {
        To_Do__c row = ToDoSelector.selectById(todoId);
        if (row == null) {
            throw handled('That to-do could not be found.');
        }
        return row;
    }

    private static void requireInput(ToDoInput input) {
        if (input == null || String.isBlank(input.name) || String.isBlank(input.type)) {
            throw handled('Title and type are required.');
        }
    }

    private static String blankToNull(String value) {
        return String.isBlank(value) ? null : value;
    }

    private static Map<Id, ProgressRollup> rollupsFor(Set<Id> todoIds, Date snapshotDate) {
        Map<Id, ProgressRollup> rollups = new Map<Id, ProgressRollup>();
        for (To_Do_Progress__c entry : ToDoSelector.selectUserProgress(todoIds)) {
            if (!rollups.containsKey(entry.To_Do__c)) {
                ProgressRollup rollup = new ProgressRollup();
                rollup.percent = entry.Progress_Percent__c;
                rollups.put(entry.To_Do__c, rollup);
            }
            if (entry.Progress_Date__c == snapshotDate) {
                rollups.get(entry.To_Do__c).loggedOnDate = true;
            }
        }
        return rollups;
    }

    private static List<To_Do__c> orderFitness(List<To_Do__c> rows) {
        Map<String, To_Do__c> bySubtype = new Map<String, To_Do__c>();
        List<To_Do__c> extras = new List<To_Do__c>();
        for (To_Do__c row : rows) {
            if (ToDoConstants.FITNESS_SUBTYPES.contains(row.Sub_Type__c) && !bySubtype.containsKey(row.Sub_Type__c)) {
                bySubtype.put(row.Sub_Type__c, row);
            } else {
                extras.add(row);
            }
        }
        List<To_Do__c> ordered = new List<To_Do__c>();
        for (String subtype : ToDoConstants.FITNESS_SUBTYPES) {
            if (bySubtype.containsKey(subtype)) {
                ordered.add(bySubtype.get(subtype));
            }
        }
        ordered.addAll(extras);
        return ordered;
    }

    private static List<ToDoCard> toCards(List<To_Do__c> rows, Map<Id, ProgressRollup> rollups, Date snapshotDate) {
        List<ToDoCard> cards = new List<ToDoCard>();
        for (To_Do__c row : rows) {
            ProgressRollup rollup = rollups.get(row.Id);
            ToDoCard card = new ToDoCard();
            card.recordId = row.Id;
            card.name = row.Name;
            card.description = row.Description__c;
            card.type = row.Type__c;
            card.subType = row.Sub_Type__c;
            card.status = row.Status__c;
            card.priorityLevel = row.Priority_Level__c;
            card.isPriority = row.Is_Priority__c;
            card.prioritySince = row.Priority_Since__c;
            card.priorityStartDate = row.Priority_Start_Date__c;
            card.dueDate = row.Due_Date__c;
            card.toDoDate = row.To_Do_Date__c;
            card.targetValue = row.Target_Value__c;
            card.actualValue = row.Actual_Value__c;
            card.unit = row.Unit__c;
            card.tripId = row.Trip__c;
            card.tripName = row.Trip__r == null ? null : row.Trip__r.Name;
            card.contentIdeaId = row.Content_Idea__c;
            card.contentIdeaName = row.Content_Idea__r == null ? null : row.Content_Idea__r.Name;
            card.source = row.Source__c;
            card.progressPercent = rollup == null ? null : rollup.percent;
            card.loggedToday = rollup != null && rollup.loggedOnDate == true;
            card.needsUpdate = ToDoConstants.needsDailyUpdate(row) && card.loggedToday != true;
            if (row.Priority_Start_Date__c != null) {
                card.daysUntilPriority = snapshotDate == null
                    ? Date.today().daysBetween(row.Priority_Start_Date__c)
                    : snapshotDate.daysBetween(row.Priority_Start_Date__c);
            }
            cards.add(card);
        }
        return cards;
    }

    private static List<ToDoCard> sortPriority(List<ToDoCard> cards) {
        List<ToDoCard> remaining = new List<ToDoCard>();
        remaining.addAll(cards);
        List<ToDoCard> sorted = new List<ToDoCard>();
        while (!remaining.isEmpty()) {
            Integer bestIndex = 0;
            for (Integer index = 1; index < remaining.size(); index++) {
                if (priorityBefore(remaining[index], remaining[bestIndex])) {
                    bestIndex = index;
                }
            }
            sorted.add(remaining.remove(bestIndex));
        }
        return sorted;
    }

    private static Boolean priorityBefore(ToDoCard left, ToDoCard right) {
        Integer leftNeed = left.needsUpdate == true ? 0 : 1;
        Integer rightNeed = right.needsUpdate == true ? 0 : 1;
        if (leftNeed != rightNeed) {
            return leftNeed < rightNeed;
        }
        Integer levelGap = levelRank(left.priorityLevel) - levelRank(right.priorityLevel);
        if (levelGap != 0) {
            return levelGap < 0;
        }
        String leftName = left.name == null ? '' : left.name;
        String rightName = right.name == null ? '' : right.name;
        return leftName.toLowerCase() < rightName.toLowerCase();
    }

    private static Integer levelRank(String level) {
        if (level == 'High') {
            return 0;
        }
        if (level == 'Medium') {
            return 1;
        }
        if (level == 'Low') {
            return 2;
        }
        return 3;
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

    private class ProgressRollup {
        public Decimal percent;
        public Boolean loggedOnDate = false;
    }

    /**
     * Home page payload.
     */
    public class HomeSnapshot {
        @AuraEnabled public Date snapshotDate;
        @AuraEnabled public String userName;
        @AuraEnabled public Integer priorityCount;
        @AuraEnabled public Integer needsUpdateCount;
        @AuraEnabled public Integer fitnessCompletedCount;
        @AuraEnabled public Integer fitnessTotalCount;
        @AuraEnabled public Integer unreadCommentCount;
        @AuraEnabled public List<ToDoCard> priorityItems;
        @AuraEnabled public List<ToDoCard> fitnessItems;
        @AuraEnabled public List<ToDoCard> travelItems;
        @AuraEnabled public List<ToDoCard> billItems;
    }

    /**
     * Card shown in the mobile lists.
     */
    public class ToDoCard {
        @AuraEnabled public Id recordId;
        @AuraEnabled public String name;
        @AuraEnabled public String description;
        @AuraEnabled public String type;
        @AuraEnabled public String subType;
        @AuraEnabled public String status;
        @AuraEnabled public String priorityLevel;
        @AuraEnabled public Boolean isPriority;
        @AuraEnabled public Date prioritySince;
        @AuraEnabled public Date priorityStartDate;
        @AuraEnabled public Date dueDate;
        @AuraEnabled public Date toDoDate;
        @AuraEnabled public Decimal targetValue;
        @AuraEnabled public Decimal actualValue;
        @AuraEnabled public String unit;
        @AuraEnabled public Id tripId;
        @AuraEnabled public String tripName;
        @AuraEnabled public Id contentIdeaId;
        @AuraEnabled public String contentIdeaName;
        @AuraEnabled public String source;
        @AuraEnabled public Decimal progressPercent;
        @AuraEnabled public Boolean loggedToday;
        @AuraEnabled public Boolean needsUpdate;
        @AuraEnabled public Integer daysUntilPriority;
        @AuraEnabled public Id billId;
        @AuraEnabled public Decimal billAmount;
    }

    /**
     * Create and edit payload from the mobile form.
     */
    public class ToDoInput {
        @AuraEnabled public Id recordId;
        @AuraEnabled public String name;
        @AuraEnabled public String description;
        @AuraEnabled public String type;
        @AuraEnabled public String subType;
        @AuraEnabled public String status;
        @AuraEnabled public String priorityLevel;
        @AuraEnabled public Date dueDate;
        @AuraEnabled public Date priorityStartDate;
        @AuraEnabled public Id tripId;
        @AuraEnabled public Id contentIdeaId;
        @AuraEnabled public Boolean moveToPriority;
    }
}