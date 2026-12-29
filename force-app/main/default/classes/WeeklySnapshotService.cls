/**
 * Builds one Weekly_Snapshot__c per Sunday-to-Saturday week from expenses, fitness logs, content, to-dos, and trips.
 * Headline numbers go into fields; daily series and breakdowns for the Charts tab go into Chart_Data__c as JSON.
 */
public without sharing class WeeklySnapshotService {
    private static final Date KNOWN_SUNDAY = Date.newInstance(1900, 1, 7);
    private static final Decimal DAYS_PER_MONTH = 30;

    /**
     * @param anyDay Any day inside the week to build.
     * @return The saved snapshot for that week.
     */
    public static Weekly_Snapshot__c build(Date anyDay) {
        Weekly_Snapshot__c record = preview(anyDay);
        Database.upsert(record, Weekly_Snapshot__c.Week_Key__c, true, AccessLevel.SYSTEM_MODE);
        return record;
    }

    /**
     * Calculates a week without saving it, for the live score of the week in progress.
     *
     * @param anyDay Any day inside the week.
     * @return The unsaved snapshot.
     */
    public static Weekly_Snapshot__c preview(Date anyDay) {
        Week week = new Week(weekStartFor(anyDay));
        collectExpenses(week);
        collectIncomeAndBills(week);
        collectFitness(week);
        collectContent(week);
        collectToDos(week);
        collectTravel(week);
        week.finish();
        return week.record;
    }

    /**
     * Rebuilds the given number of completed weeks before the current one, one week per batch transaction.
     *
     * @param weeks How many past weeks to build.
     * @return Batch job Id.
     */
    public static Id backfill(Integer weeks) {
        List<Date> starts = new List<Date>();
        Date current = weekStartFor(Date.today());
        for (Integer i = 1; i <= (weeks == null ? 0 : weeks); i++) {
            starts.add(current.addDays(-7 * i));
        }
        return Database.executeBatch(new WeeklySnapshotQueueable(starts), 1);
    }

    /**
     * @param day Any date.
     * @return The Sunday on or before that date.
     */
    public static Date weekStartFor(Date day) {
        Date value = day == null ? Date.today() : day;
        return value.addDays(-Math.mod(KNOWN_SUNDAY.daysBetween(value), 7));
    }

    /**
     * @param weekStart Sunday the week starts on.
     * @return Unique key for the week.
     */
    public static String weekKey(Date weekStart) {
        return String.valueOf(weekStart);
    }

    private static void collectExpenses(Week week) {
        Date ws = week.startDate;
        Date we = week.endDate;
        Decimal total = 0;
        Integer count = 0;
        Decimal largest = 0;
        List<Decimal> daily = week.zeros();
        for (AggregateResult row : [
            SELECT Expense_Date__c logDay, SUM(Amount__c) amount, COUNT(Id) cnt, MAX(Amount__c) largest
            FROM Expense__c
            WHERE Expense_Date__c >= :ws AND Expense_Date__c <= :we
            WITH SYSTEM_MODE
            GROUP BY Expense_Date__c
        ]) {
            Decimal amount = dec(row.get('amount'));
            daily[week.indexOf((Date) row.get('logDay'))] = amount;
            total += amount;
            count += (Integer) row.get('cnt');
            largest = Math.max(largest, dec(row.get('largest')));
        }

        List<Map<String, Object>> byCategory = new List<Map<String, Object>>();
        for (AggregateResult row : [
            SELECT Expense_Category__r.Name groupName, Expense_Category__r.Color_Hex__c color, SUM(Amount__c) amount
            FROM Expense__c
            WHERE Expense_Date__c >= :ws AND Expense_Date__c <= :we
            WITH SYSTEM_MODE
            GROUP BY Expense_Category__r.Name, Expense_Category__r.Color_Hex__c
            ORDER BY SUM(Amount__c) DESC
            LIMIT 12
        ]) {
            byCategory.add(slice((String) row.get('groupName'), dec(row.get('amount')), (String) row.get('color')));
        }

        List<Map<String, Object>> byPayment = new List<Map<String, Object>>();
        for (AggregateResult row : [
            SELECT Payment_Method__c method, SUM(Amount__c) amount
            FROM Expense__c
            WHERE Expense_Date__c >= :ws AND Expense_Date__c <= :we
            WITH SYSTEM_MODE
            GROUP BY Payment_Method__c
            ORDER BY SUM(Amount__c) DESC
            LIMIT 8
        ]) {
            String method = (String) row.get('method');
            byPayment.add(slice(String.isBlank(method) ? 'Not set' : method, dec(row.get('amount')), null));
        }

        Decimal monthlyBudget = dec([
            SELECT SUM(Monthly_Budget__c) total
            FROM Expense_Category__c
            WHERE Is_Active__c = TRUE
            WITH SYSTEM_MODE
        ][0].get('total'));
        Decimal weeklyBudget = (monthlyBudget * 7 / DAYS_PER_MONTH).setScale(2);

        Date prevStart = ws.addDays(-7);
        Date prevEnd = ws.addDays(-1);
        Decimal previous = MoneyMath.spentFor(prevStart, prevEnd.addDays(1));
        total = MoneyMath.spentFor(ws, we.addDays(1));

        Weekly_Snapshot__c rec = week.record;
        rec.Total_Spent__c = total;
        rec.Expense_Count__c = count;
        rec.Largest_Expense__c = largest;
        rec.Weekly_Budget__c = weeklyBudget;
        rec.Top_Category__c = byCategory.isEmpty() ? null : ((String) byCategory[0].get('label')).left(80);
        rec.Budget_Used_Percent__c = weeklyBudget > 0 ? (total * 100 / weeklyBudget).setScale(1) : null;
        rec.Spend_Change_Percent__c = previous > 0 ? ((total - previous) * 100 / previous).setScale(1) : null;
        if (weeklyBudget > 0) {
            Decimal used = total * 100 / weeklyBudget;
            rec.Expense_Score__c = used <= 100 ? 100 : Math.max(0, 200 - used).round(System.RoundingMode.HALF_UP);
        } else {
            rec.Expense_Score__c = null;
        }

        week.chart.put('expenses', new Map<String, Object>{
            'daily' => daily,
            'dailyBudget' => (weeklyBudget / 7).setScale(2),
            'previousTotal' => previous,
            'byCategory' => byCategory,
            'byPayment' => byPayment
        });
    }

    private static void collectIncomeAndBills(Week week) {
        Date ws = week.startDate;
        Date we = week.endDate;

        Decimal income = 0;
        List<Map<String, Object>> incomeByAccount = new List<Map<String, Object>>();
        for (AggregateResult row : [
            SELECT Deposited_Account__r.Name accountName, SUM(Amount__c) amount
            FROM Income__c
            WHERE Income_Date__c >= :ws AND Income_Date__c <= :we
            WITH SYSTEM_MODE
            GROUP BY Deposited_Account__r.Name
            ORDER BY SUM(Amount__c) DESC
            LIMIT 10
        ]) {
            Decimal amount = dec(row.get('amount'));
            income += amount;
            incomeByAccount.add(slice(accountLabel(row.get('accountName')), amount, null));
        }

        List<Map<String, Object>> spendByAccount = new List<Map<String, Object>>();
        for (AggregateResult row : [
            SELECT Paid_From_Account__r.Name accountName, SUM(Amount__c) amount
            FROM Expense__c
            WHERE Expense_Date__c >= :ws AND Expense_Date__c <= :we
            WITH SYSTEM_MODE
            GROUP BY Paid_From_Account__r.Name
            ORDER BY SUM(Amount__c) DESC
            LIMIT 10
        ]) {
            spendByAccount.add(slice(accountLabel(row.get('accountName')), dec(row.get('amount')), null));
        }

        AggregateResult paid = [
            SELECT SUM(Amount__c) amount, COUNT(Id) cnt
            FROM Expense__c
            WHERE Recurring_Bill__c != NULL AND Expense_Date__c >= :ws AND Expense_Date__c <= :we
            WITH SYSTEM_MODE
        ][0];

        Boolean finished = we < Date.today();
        Map<Id, Integer> paidAfterWeek = new Map<Id, Integer>();
        for (AggregateResult row : [
            SELECT Recurring_Bill__c bill, COUNT(Id) cnt
            FROM Expense__c
            WHERE Recurring_Bill__c != NULL AND Expense_Date__c > :we
            WITH SYSTEM_MODE
            GROUP BY Recurring_Bill__c
        ]) {
            paidAfterWeek.put((Id) row.get('bill'), (Integer) row.get('cnt'));
        }
        Integer overdue = 0;
        Date nextStart = we.addDays(1);
        Date nextEnd = we.addDays(7);
        Decimal dueNext = 0;
        List<Map<String, Object>> upcoming = new List<Map<String, Object>>();
        for (Recurring_Bill__c bill : [
            SELECT Id, Name, Amount__c, Next_Due_Date__c, Frequency__c, Due_Day__c
            FROM Recurring_Bill__c
            WHERE Active__c = TRUE AND Next_Due_Date__c != NULL
            WITH SYSTEM_MODE
            ORDER BY Next_Due_Date__c ASC
            LIMIT 500
        ]) {
            Date due = bill.Next_Due_Date__c;
            Integer later = paidAfterWeek.get(bill.Id) ?? 0;
            for (Integer i = 0; i < later; i++) {
                due = RecurringBillService.previousDueFor(bill, due);
            }
            if (finished ? due <= we : due < Date.today()) {
                overdue++;
            }
            if (due >= nextStart && due <= nextEnd && upcoming.size() < 20) {
                dueNext += dec(bill.Amount__c);
                upcoming.add(new Map<String, Object>{ 'name' => bill.Name, 'amount' => dec(bill.Amount__c), 'dueDate' => due });
            }
        }

        Weekly_Snapshot__c rec = week.record;
        Decimal net = income - dec(rec.Total_Spent__c);
        rec.Income_Received__c = income;
        rec.Net_Saved__c = net;
        rec.Savings_Rate__c = income > 0 ? Math.max(-999, (net * 100 / income)).setScale(1) : null;
        rec.Bills_Paid__c = dec(paid.get('amount'));
        rec.Bills_Paid_Count__c = (Integer) paid.get('cnt');
        rec.Bills_Overdue__c = overdue;
        rec.Bills_Due_Next_Week__c = dueNext;

        week.chart.put('money', new Map<String, Object>{
            'incomeByAccount' => incomeByAccount,
            'spendByAccount' => spendByAccount,
            'billsDueNext' => upcoming
        });
    }

    private static String accountLabel(Object name) {
        return String.isBlank((String) name) ? 'No account set' : (String) name;
    }

    private static void collectFitness(Week week) {
        Date ws = week.startDate;
        Date we = week.endDate;
        List<Decimal> calories = week.zeros();
        List<Decimal> protein = week.zeros();
        List<Decimal> cardio = week.zeros();
        List<Decimal> workout = week.zeros();
        List<Decimal> weight = week.blanks();
        Integer foodDays = 0;
        Decimal calorieSum = 0;
        Decimal proteinSum = 0;
        for (AggregateResult row : [
            SELECT Log_Date__c logDay, SUM(Calories__c) calories, SUM(Protein_g__c) protein
            FROM Food_Log__c
            WHERE Log_Date__c >= :ws AND Log_Date__c <= :we
            WITH SYSTEM_MODE
            GROUP BY Log_Date__c
        ]) {
            Integer i = week.indexOf((Date) row.get('logDay'));
            calories[i] = dec(row.get('calories'));
            protein[i] = dec(row.get('protein'));
            if (calories[i] > 0 || protein[i] > 0) {
                foodDays++;
                calorieSum += calories[i];
                proteinSum += protein[i];
            }
        }

        Integer sessions = 0;
        Decimal burned = 0;
        for (AggregateResult row : [
            SELECT Log_Date__c logDay, SUM(Duration_Minutes__c) minutes, SUM(Calories_Burned__c) burned, COUNT(Id) cnt
            FROM Cardio_Log__c
            WHERE Log_Date__c >= :ws AND Log_Date__c <= :we
            WITH SYSTEM_MODE
            GROUP BY Log_Date__c
        ]) {
            cardio[week.indexOf((Date) row.get('logDay'))] = dec(row.get('minutes'));
            burned += dec(row.get('burned'));
            sessions += (Integer) row.get('cnt');
        }
        for (AggregateResult row : [
            SELECT Log_Date__c logDay, SUM(Duration_Minutes__c) minutes, SUM(Calories_Burned__c) burned, COUNT(Id) cnt
            FROM Exercise_Log__c
            WHERE Log_Date__c >= :ws AND Log_Date__c <= :we
            WITH SYSTEM_MODE
            GROUP BY Log_Date__c
        ]) {
            workout[week.indexOf((Date) row.get('logDay'))] = dec(row.get('minutes'));
            burned += dec(row.get('burned'));
            sessions += (Integer) row.get('cnt');
        }

        Decimal startWeight;
        Decimal endWeight;
        for (Weight_Log__c row : [
            SELECT Log_Date__c, Weight__c
            FROM Weight_Log__c
            WHERE Log_Date__c >= :ws AND Log_Date__c <= :we AND Weight__c != NULL
            WITH SYSTEM_MODE
            ORDER BY Log_Date__c ASC, CreatedDate ASC
        ]) {
            weight[week.indexOf(row.Log_Date__c)] = row.Weight__c;
            if (startWeight == null) {
                startWeight = row.Weight__c;
            }
            endWeight = row.Weight__c;
        }

        List<Fitness_Goal__c> goals = [
            SELECT Goal_Type__c, Weight_Unit__c, Daily_Calorie_Target__c, Daily_Protein_Target_g__c,
                Daily_Cardio_Minutes_Target__c, Daily_Exercise_Minutes_Target__c
            FROM Fitness_Goal__c
            WHERE Active__c = TRUE
            WITH SYSTEM_MODE
            ORDER BY LastModifiedDate DESC
            LIMIT 1
        ];
        Fitness_Goal__c goal = goals.isEmpty() ? null : goals[0];
        List<Boolean> onTarget = new List<Boolean>();
        Integer daysOnTarget = 0;
        Boolean hasTargets = goal != null && (
            positive(goal.Daily_Calorie_Target__c) || positive(goal.Daily_Protein_Target_g__c)
            || positive(goal.Daily_Cardio_Minutes_Target__c) || positive(goal.Daily_Exercise_Minutes_Target__c)
        );
        for (Integer i = 0; i < 7; i++) {
            Boolean met = hasTargets
                && meets('Calories', calories[i], goal.Daily_Calorie_Target__c, goal.Goal_Type__c)
                && meets('Protein', protein[i], goal.Daily_Protein_Target_g__c, goal.Goal_Type__c)
                && meets('Cardio', cardio[i], goal.Daily_Cardio_Minutes_Target__c, goal.Goal_Type__c)
                && meets('Exercise', workout[i], goal.Daily_Exercise_Minutes_Target__c, goal.Goal_Type__c);
            onTarget.add(met);
            if (met) {
                daysOnTarget++;
            }
        }

        Weekly_Snapshot__c rec = week.record;
        rec.Avg_Calories__c = foodDays > 0 ? (calorieSum / foodDays).setScale(0) : null;
        rec.Avg_Protein_g__c = foodDays > 0 ? (proteinSum / foodDays).setScale(1) : null;
        rec.Cardio_Minutes__c = sum(cardio);
        rec.Workout_Minutes__c = sum(workout);
        rec.Workout_Sessions__c = sessions;
        rec.Calories_Burned__c = burned;
        rec.Start_Weight__c = startWeight;
        rec.End_Weight__c = endWeight;
        rec.Weight_Change__c = startWeight == null ? null : endWeight - startWeight;
        rec.Fitness_Days_On_Target__c = daysOnTarget;
        rec.Fitness_Score__c = hasTargets ? Math.round(daysOnTarget * 100.0 / 7) : null;

        week.chart.put('fitness', new Map<String, Object>{
            'calories' => calories,
            'protein' => protein,
            'cardio' => cardio,
            'workout' => workout,
            'weight' => weight,
            'onTarget' => onTarget,
            'goalType' => goal == null ? null : goal.Goal_Type__c,
            'weightUnit' => goal == null ? null : goal.Weight_Unit__c,
            'targets' => new Map<String, Object>{
                'calories' => goal == null ? null : goal.Daily_Calorie_Target__c,
                'protein' => goal == null ? null : goal.Daily_Protein_Target_g__c,
                'cardio' => goal == null ? null : goal.Daily_Cardio_Minutes_Target__c,
                'workout' => goal == null ? null : goal.Daily_Exercise_Minutes_Target__c
            }
        });
    }

    private static void collectContent(Week week) {
        Date ws = week.startDate;
        Date we = week.endDate;
        Datetime fromTime = week.startTime;
        Datetime toTime = week.endTime;

        Map<String, Decimal> byPlatform = new Map<String, Decimal>();
        List<Map<String, Object>> posts = new List<Map<String, Object>>();
        for (Posted_Content__c row : [
            SELECT Title__c, Platform__c, Views__c, Likes__c, Published_At__c, Post_Url__c
            FROM Posted_Content__c
            WHERE Published_At__c >= :fromTime AND Published_At__c < :toTime
            WITH SYSTEM_MODE
            ORDER BY Published_At__c ASC
            LIMIT 200
        ]) {
            String platform = String.isBlank(row.Platform__c) ? 'Other' : row.Platform__c;
            byPlatform.put(platform, (byPlatform.containsKey(platform) ? byPlatform.get(platform) : 0) + 1);
            posts.add(new Map<String, Object>{
                'title' => row.Title__c,
                'platform' => platform,
                'views' => dec(row.Views__c),
                'likes' => dec(row.Likes__c),
                'day' => week.indexOf(row.Published_At__c.date()),
                'url' => row.Post_Url__c
            });
        }

        List<Decimal> views = week.zeros();
        List<Decimal> followers = week.zeros();
        for (AggregateResult row : [
            SELECT Snapshot_Date__c logDay, SUM(Views_Delta__c) views, SUM(Followers_Delta__c) followers
            FROM Account_Snapshot__c
            WHERE Snapshot_Date__c >= :ws AND Snapshot_Date__c <= :we
            WITH SYSTEM_MODE
            GROUP BY Snapshot_Date__c
        ]) {
            Integer i = week.indexOf((Date) row.get('logDay'));
            views[i] = dec(row.get('views'));
            followers[i] = dec(row.get('followers'));
        }

        Decimal goal = dec([
            SELECT SUM(Posting_Goal_Per_Week__c) total
            FROM Social_Account__c
            WHERE Is_Active__c = TRUE
            WITH SYSTEM_MODE
        ][0].get('total'));
        Integer comments = [
            SELECT COUNT()
            FROM Content_Comment__c
            WHERE Published_At__c >= :fromTime AND Published_At__c < :toTime AND Is_Owner_Reply__c = FALSE
            WITH SYSTEM_MODE
        ];
        Integer ideasCreated = [
            SELECT COUNT()
            FROM Content_Idea__c
            WHERE CreatedDate >= :fromTime AND CreatedDate < :toTime
            WITH SYSTEM_MODE
        ];
        Integer ideasMoved = [
            SELECT COUNT()
            FROM Content_Idea__c
            WHERE Stage_Changed_Date__c >= :ws AND Stage_Changed_Date__c <= :we
            WITH SYSTEM_MODE
        ];

        Weekly_Snapshot__c rec = week.record;
        rec.Videos_Posted__c = posts.size();
        rec.Posting_Goal__c = goal;
        rec.Views_Gained__c = sum(views);
        rec.Followers_Gained__c = sum(followers);
        rec.Comments_Received__c = comments;
        rec.Ideas_Created__c = ideasCreated;
        rec.Ideas_Moved_Stage__c = ideasMoved;
        if (goal > 0) {
            rec.Content_Score__c = Math.min(100, Math.round(posts.size() * 100.0 / goal));
        } else {
            rec.Content_Score__c = posts.isEmpty() ? null : 100;
        }

        List<Map<String, Object>> platformSlices = new List<Map<String, Object>>();
        for (String platform : byPlatform.keySet()) {
            platformSlices.add(slice(platform, byPlatform.get(platform), null));
        }
        week.chart.put('content', new Map<String, Object>{
            'views' => views,
            'followers' => followers,
            'byPlatform' => platformSlices,
            'posts' => posts
        });
    }

    private static void collectToDos(Week week) {
        Date ws = week.startDate;
        Date we = week.endDate;
        Datetime fromTime = week.startTime;
        Datetime toTime = week.endTime;
        String fitnessSource = ToDoConstants.SOURCE_DAILY_FITNESS;

        List<Decimal> completedDaily = week.zeros();
        Map<String, Decimal> byType = new Map<String, Decimal>();
        Integer completed = 0;
        for (AggregateResult row : [
            SELECT Completed_Date__c logDay, Type__c todoType, COUNT(Id) cnt
            FROM To_Do__c
            WHERE Completed_Date__c >= :ws AND Completed_Date__c <= :we
                AND Status__c = :ToDoConstants.STATUS_COMPLETED
                AND Source__c != :fitnessSource
            WITH SYSTEM_MODE
            GROUP BY Completed_Date__c, Type__c
        ]) {
            Integer cnt = (Integer) row.get('cnt');
            Integer i = week.indexOf((Date) row.get('logDay'));
            completedDaily[i] += cnt;
            String type = String.isBlank((String) row.get('todoType')) ? 'Other' : (String) row.get('todoType');
            byType.put(type, (byType.containsKey(type) ? byType.get(type) : 0) + cnt);
            completed += cnt;
        }

        Integer created = [
            SELECT COUNT()
            FROM To_Do__c
            WHERE CreatedDate >= :fromTime AND CreatedDate < :toTime AND Source__c != :fitnessSource
            WITH SYSTEM_MODE
        ];

        List<Decimal> abandonedDaily = week.zeros();
        Integer abandoned = 0;
        Integer entries = 0;
        Decimal minutes = 0;
        for (AggregateResult row : [
            SELECT Progress_Date__c logDay, Entry_Type__c entryType, COUNT(Id) cnt, SUM(Time_Spent_Minutes__c) minutes
            FROM To_Do_Progress__c
            WHERE Progress_Date__c >= :ws AND Progress_Date__c <= :we
            WITH SYSTEM_MODE
            GROUP BY Progress_Date__c, Entry_Type__c
        ]) {
            Integer cnt = (Integer) row.get('cnt');
            String entryType = (String) row.get('entryType');
            if (entryType == ToDoConstants.ENTRY_ABANDONED) {
                abandonedDaily[week.indexOf((Date) row.get('logDay'))] += cnt;
                abandoned += cnt;
            } else if (entryType == ToDoConstants.ENTRY_USER) {
                entries += cnt;
                minutes += dec(row.get('minutes'));
            }
        }

        Integer recurringDue = 0;
        Integer recurringDone = 0;
        for (AggregateResult row : [
            SELECT Status__c status, COUNT(Id) cnt
            FROM To_Do__c
            WHERE Recurring_To_Do__c != NULL AND Due_Date__c >= :ws AND Due_Date__c <= :we
            WITH SYSTEM_MODE
            GROUP BY Status__c
        ]) {
            Integer cnt = (Integer) row.get('cnt');
            recurringDue += cnt;
            if ((String) row.get('status') == ToDoConstants.STATUS_COMPLETED) {
                recurringDone += cnt;
            }
        }

        Weekly_Snapshot__c rec = week.record;
        rec.ToDos_Completed__c = completed;
        rec.ToDos_Created__c = created;
        rec.ToDos_Abandoned__c = abandoned;
        rec.Progress_Entries__c = entries;
        rec.Time_Spent_Minutes__c = minutes;
        rec.Recurring_Due__c = recurringDue;
        rec.Recurring_Completed__c = recurringDone;

        List<Decimal> rates = new List<Decimal>();
        if (completed + abandoned > 0) {
            rates.add(completed * 100.0 / (completed + abandoned));
        }
        if (recurringDue > 0) {
            rates.add(recurringDone * 100.0 / recurringDue);
        }
        rec.ToDo_Score__c = rates.isEmpty() ? null : Math.round(sum(rates) / rates.size());

        List<Map<String, Object>> typeSlices = new List<Map<String, Object>>();
        for (String type : byType.keySet()) {
            typeSlices.add(slice(type, byType.get(type), null));
        }
        week.chart.put('todos', new Map<String, Object>{
            'completed' => completedDaily,
            'abandoned' => abandonedDaily,
            'byType' => typeSlices
        });
    }

    private static void collectTravel(Week week) {
        Date ws = week.startDate;
        Date we = week.endDate;
        Set<String> inactive = new Set<String>{ 'Cancelled' };

        Decimal tripSpend = 0;
        List<Map<String, Object>> byTrip = new List<Map<String, Object>>();
        for (AggregateResult row : [
            SELECT Trip__r.Name groupName, SUM(Amount__c) amount
            FROM Trip_Expense__c
            WHERE Expense_Date__c >= :ws AND Expense_Date__c <= :we
            WITH SYSTEM_MODE
            GROUP BY Trip__r.Name
            ORDER BY SUM(Amount__c) DESC
            LIMIT 10
        ]) {
            Decimal amount = dec(row.get('amount'));
            tripSpend += amount;
            byTrip.add(slice((String) row.get('groupName'), amount, null));
        }

        Integer active = [
            SELECT COUNT()
            FROM Trip__c
            WHERE Start_Date__c <= :we AND End_Date__c >= :ws AND Status__c NOT IN :inactive
            WITH SYSTEM_MODE
        ];

        Set<String> finished = new Set<String>{ 'Cancelled', 'Completed' };
        List<Trip__c> upcoming = [
            SELECT Name, Destination__c, Start_Date__c, End_Date__c, Status__c
            FROM Trip__c
            WHERE Start_Date__c > :we AND Status__c NOT IN :finished
            WITH SYSTEM_MODE
            ORDER BY Start_Date__c ASC
            LIMIT 1
        ];
        Map<String, Object> next;
        String nextLabel;
        if (!upcoming.isEmpty()) {
            Trip__c trip = upcoming[0];
            Integer daysAway = we.daysBetween(trip.Start_Date__c);
            String place = String.isBlank(trip.Destination__c) ? trip.Name : trip.Destination__c;
            nextLabel = (place + ' in ' + daysAway + (daysAway == 1 ? ' day' : ' days')).left(120);
            next = new Map<String, Object>{
                'name' => trip.Name,
                'destination' => place,
                'startDate' => trip.Start_Date__c,
                'endDate' => trip.End_Date__c,
                'status' => trip.Status__c,
                'daysAway' => daysAway
            };
        }

        Weekly_Snapshot__c rec = week.record;
        rec.Trip_Spend__c = tripSpend;
        rec.Trips_Active__c = active;
        rec.Next_Trip__c = nextLabel;
        week.chart.put('travel', new Map<String, Object>{ 'byTrip' => byTrip, 'nextTrip' => next });
    }

    private static Boolean meets(String subtype, Decimal actual, Decimal target, String goalType) {
        return !positive(target) || FitnessDailyToDoService.meetsTarget(subtype, actual, target, goalType);
    }

    private static Boolean positive(Decimal value) {
        return value != null && value > 0;
    }

    private static Map<String, Object> slice(String label, Decimal value, String color) {
        return new Map<String, Object>{ 'label' => String.isBlank(label) ? 'Uncategorized' : label, 'value' => value, 'color' => color };
    }

    private static Decimal dec(Object value) {
        return value == null ? 0 : (Decimal) value;
    }

    private static Decimal sum(List<Decimal> values) {
        Decimal total = 0;
        for (Decimal value : values) {
            total += value == null ? 0 : value;
        }
        return total;
    }

    private class Week {
        Date startDate;
        Date endDate;
        Datetime startTime;
        Datetime endTime;
        Weekly_Snapshot__c record;
        Map<String, Object> chart = new Map<String, Object>();

        Week(Date startDate) {
            this.startDate = startDate;
            this.endDate = startDate.addDays(6);
            this.startTime = Datetime.newInstance(startDate, Time.newInstance(0, 0, 0, 0));
            this.endTime = Datetime.newInstance(startDate.addDays(7), Time.newInstance(0, 0, 0, 0));
            String label = Datetime.newInstance(startDate, Time.newInstance(12, 0, 0, 0)).format('MMM d, yyyy');
            this.record = new Weekly_Snapshot__c(
                Name = 'Week of ' + label,
                Week_Start__c = startDate,
                Week_End__c = endDate,
                Week_Key__c = weekKey(startDate)
            );
            List<String> days = new List<String>();
            for (Integer i = 0; i < 7; i++) {
                days.add(String.valueOf(startDate.addDays(i)));
            }
            chart.put('days', days);
        }

        Integer indexOf(Date day) {
            Integer i = startDate.daysBetween(day);
            return Math.max(0, Math.min(6, i));
        }

        List<Decimal> zeros() {
            return new List<Decimal>{ 0, 0, 0, 0, 0, 0, 0 };
        }

        List<Decimal> blanks() {
            return new List<Decimal>{ null, null, null, null, null, null, null };
        }

        void finish() {
            List<Decimal> scores = new List<Decimal>();
            for (Decimal score : new List<Decimal>{
                record.Expense_Score__c, record.Fitness_Score__c, record.Content_Score__c, record.ToDo_Score__c
            }) {
                if (score != null) {
                    scores.add(score);
                }
            }
            record.Overall_Score__c = scores.isEmpty() ? null : Math.round(sum(scores) / scores.size());
            record.Last_Calculated__c = Datetime.now();
            record.Chart_Data__c = JSON.serialize(chart);
        }
    }
}