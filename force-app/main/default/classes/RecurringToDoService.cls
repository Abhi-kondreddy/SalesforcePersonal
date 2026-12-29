/**
 * Schedules recurring to-do rules and creates one linked to-do per occurrence.
 * A rule creates at most one to-do per run: the latest occurrence on or before the run date.
 * Missed days while nothing ran are not back-filled.
 */
public without sharing class RecurringToDoService {
    public static final String FREQUENCY_DAILY = 'Daily';
    public static final String FREQUENCY_WEEKLY = 'Weekly';
    public static final String FREQUENCY_MONTHLY = 'Monthly';

    public static final List<String> WEEKDAYS = new List<String>{
        'Monday', 'Tuesday', 'Wednesday', 'Thursday', 'Friday', 'Saturday', 'Sunday'
    };

    private static final Date KNOWN_MONDAY = Date.newInstance(1900, 1, 1);
    private static final Integer MAX_CATCH_UP_STEPS = 400;
    private static Boolean isGenerating = false;
    private static Boolean markMissed = true;

    /**
     * Fills schedule defaults, the readable summary, and the next occurrence before a rule is saved.
     *
     * @param rules Trigger.new for before insert and before update.
     * @param today The user's current day.
     */
    public static void prepare(List<Recurring_To_Do__c> rules, Date today) {
        for (Recurring_To_Do__c rule : rules) {
            if (rule.Start_Date__c == null) {
                continue;
            }
            if (rule.Frequency__c == FREQUENCY_WEEKLY && String.isBlank(rule.Days_Of_Week__c)) {
                rule.Days_Of_Week__c = weekdayName(rule.Start_Date__c);
            }
            if (rule.Frequency__c == FREQUENCY_MONTHLY && rule.Day_Of_Month__c == null) {
                rule.Day_Of_Month__c = rule.Start_Date__c.day();
            }
            rule.Schedule_Summary__c = summarize(rule);
            rule.Next_Occurrence_Date__c = rule.Is_Active__c == true ? nextOccurrence(rule, firstOpenDay(rule, today)) : null;
        }
    }

    /**
     * Creates to-dos for rules saved by the user, when today is one of their days.
     *
     * @param ruleIds Rules that were just inserted or updated.
     * @param today The user's current day.
     */
    public static void generateForRules(Set<Id> ruleIds, Date today) {
        if (isGenerating || ruleIds == null || ruleIds.isEmpty()) {
            return;
        }
        generate(today, ruleIds);
    }

    /**
     * Creates the rule's next to-do ahead of schedule. Earlier open to-dos are left as they are, because they are
     * still current.
     *
     * @param ruleId Rule to generate for.
     * @param occurrence The occurrence to create.
     */
    public static void generateEarly(Id ruleId, Date occurrence) {
        markMissed = false;
        try {
            generateForRules(new Set<Id>{ ruleId }, occurrence);
        } finally {
            markMissed = true;
        }
    }

    /**
     * Creates to-dos for every active rule that is due on or before the given day.
     *
     * @param today The day to generate for.
     * @return Number of to-dos created.
     */
    public static Integer generateDue(Date today) {
        if (isGenerating) {
            return 0;
        }
        return generate(today == null ? Date.today() : today, null);
    }

    private static Integer generate(Date today, Set<Id> onlyIds) {
        String soql =
            'SELECT Id, Name, Description__c, Type__c, Frequency__c, Repeat_Every__c, Days_Of_Week__c, ' +
            'Day_Of_Month__c, Start_Date__c, End_Date__c, Is_Active__c, Add_To_Priority__c, Priority_Level__c, ' +
            'Mark_Previous_Missed__c, Next_Occurrence_Date__c, Last_Generated_Date__c ' +
            'FROM Recurring_To_Do__c ' +
            'WHERE Is_Active__c = TRUE AND Next_Occurrence_Date__c != NULL AND Next_Occurrence_Date__c <= :today' +
            (onlyIds == null ? '' : ' AND Id IN :onlyIds') +
            ' WITH SYSTEM_MODE LIMIT 2000';
        List<Recurring_To_Do__c> rules = Database.query(soql);
        if (rules.isEmpty()) {
            return 0;
        }

        Map<String, To_Do__c> todoByKey = new Map<String, To_Do__c>();
        Map<Id, Date> occurrenceByRule = new Map<Id, Date>();
        for (Recurring_To_Do__c rule : rules) {
            Date occurrence = latestOccurrence(rule, rule.Next_Occurrence_Date__c, today);
            if (occurrence == null) {
                continue;
            }
            occurrenceByRule.put(rule.Id, occurrence);
            To_Do__c row = buildToDo(rule, occurrence);
            todoByKey.put(row.Recurrence_Key__c, row);
        }

        for (To_Do__c existing : [
            SELECT Recurrence_Key__c
            FROM To_Do__c
            WHERE Recurrence_Key__c IN :todoByKey.keySet()
            WITH SYSTEM_MODE
        ]) {
            todoByKey.remove(existing.Recurrence_Key__c);
        }

        isGenerating = true;
        try {
            if (markMissed) {
                markPreviousMissed(rules, occurrenceByRule);
            }
            if (!todoByKey.isEmpty()) {
                Database.insert(todoByKey.values(), AccessLevel.SYSTEM_MODE);
            }
            List<Recurring_To_Do__c> updates = new List<Recurring_To_Do__c>();
            for (Recurring_To_Do__c rule : rules) {
                Date occurrence = occurrenceByRule.get(rule.Id);
                updates.add(new Recurring_To_Do__c(
                    Id = rule.Id,
                    Last_Generated_Date__c = occurrence == null ? rule.Last_Generated_Date__c : occurrence,
                    Next_Occurrence_Date__c = nextOccurrence(rule, today.addDays(1))
                ));
            }
            Database.update(updates, AccessLevel.SYSTEM_MODE);
        } finally {
            isGenerating = false;
        }
        return todoByKey.size();
    }

    private static To_Do__c buildToDo(Recurring_To_Do__c rule, Date occurrence) {
        To_Do__c row = new To_Do__c(
            Name = rule.Name,
            Description__c = rule.Description__c,
            Type__c = String.isBlank(rule.Type__c) ? 'Personal' : rule.Type__c,
            Status__c = ToDoConstants.STATUS_NEW,
            Source__c = ToDoConstants.SOURCE_RECURRING,
            Due_Date__c = occurrence,
            To_Do_Date__c = occurrence,
            Priority_Level__c = rule.Priority_Level__c,
            Recurring_To_Do__c = rule.Id,
            Recurrence_Key__c = recurrenceKey(rule.Id, occurrence)
        );
        if (row.Type__c == ToDoConstants.TYPE_TRAVEL) {
            row.Priority_Start_Date__c = occurrence;
        }
        if (rule.Add_To_Priority__c == true) {
            ToDoController.applyPriority(row, occurrence);
        }
        return row;
    }

    private static void markPreviousMissed(List<Recurring_To_Do__c> rules, Map<Id, Date> occurrenceByRule) {
        Set<Id> ruleIds = new Set<Id>();
        for (Recurring_To_Do__c rule : rules) {
            if (rule.Mark_Previous_Missed__c == true && occurrenceByRule.containsKey(rule.Id)) {
                ruleIds.add(rule.Id);
            }
        }
        if (ruleIds.isEmpty()) {
            return;
        }
        Set<String> skipStatuses = new Set<String>(ToDoConstants.CLOSED_STATUSES);
        skipStatuses.add(ToDoConstants.STATUS_MISSED);
        List<To_Do__c> stale = new List<To_Do__c>();
        for (To_Do__c row : [
            SELECT Id, Recurring_To_Do__c, Due_Date__c
            FROM To_Do__c
            WHERE Recurring_To_Do__c IN :ruleIds AND Status__c NOT IN :skipStatuses
            WITH SYSTEM_MODE
        ]) {
            if (row.Due_Date__c != null && row.Due_Date__c < occurrenceByRule.get(row.Recurring_To_Do__c)) {
                stale.add(new To_Do__c(Id = row.Id, Status__c = ToDoConstants.STATUS_MISSED, Is_Priority__c = false));
            }
        }
        if (!stale.isEmpty()) {
            Database.update(stale, AccessLevel.SYSTEM_MODE);
        }
    }

    /**
     * @param ruleId Recurring rule Id.
     * @param occurrence Occurrence date.
     * @return External id that allows one to-do per rule per occurrence.
     */
    public static String recurrenceKey(Id ruleId, Date occurrence) {
        return 'REC-' + String.valueOf(ruleId) + '-' + String.valueOf(occurrence);
    }

    /**
     * @param rule Recurring rule.
     * @param day Day to test.
     * @return True when the rule has an occurrence on that day.
     */
    public static Boolean occursOn(Recurring_To_Do__c rule, Date day) {
        if (day == null || rule.Start_Date__c == null || day < rule.Start_Date__c) {
            return false;
        }
        if (rule.End_Date__c != null && day > rule.End_Date__c) {
            return false;
        }
        Integer interval = intervalOf(rule);
        if (rule.Frequency__c == FREQUENCY_WEEKLY) {
            Integer weeks = mondayOf(rule.Start_Date__c).daysBetween(mondayOf(day)) / 7;
            return Math.mod(weeks, interval) == 0 && weekdaysOf(rule).contains(weekdayName(day));
        }
        if (rule.Frequency__c == FREQUENCY_MONTHLY) {
            Integer months = monthsBetween(rule.Start_Date__c, day);
            return Math.mod(months, interval) == 0 && day.day() == dayInMonth(rule, day);
        }
        return Math.mod(rule.Start_Date__c.daysBetween(day), interval) == 0;
    }

    /**
     * @param rule Recurring rule.
     * @param fromDay First day to consider.
     * @return First occurrence on or after fromDay, or null when the rule has ended.
     */
    public static Date nextOccurrence(Recurring_To_Do__c rule, Date fromDay) {
        if (rule.Start_Date__c == null || fromDay == null) {
            return null;
        }
        Date base = fromDay < rule.Start_Date__c ? rule.Start_Date__c : fromDay;
        Integer interval = intervalOf(rule);
        Date candidate;
        if (rule.Frequency__c == FREQUENCY_WEEKLY) {
            for (Integer i = 0; i < 7 * interval + 7; i++) {
                Date day = base.addDays(i);
                if (occursOn(rule, day) || (rule.End_Date__c != null && day > rule.End_Date__c)) {
                    candidate = day;
                    break;
                }
            }
        } else if (rule.Frequency__c == FREQUENCY_MONTHLY) {
            Date firstOfMonth = base.toStartOfMonth();
            for (Integer m = 0; m <= 2 * interval + 1; m++) {
                Date month = firstOfMonth.addMonths(m);
                if (Math.mod(monthsBetween(rule.Start_Date__c, month), interval) != 0) {
                    continue;
                }
                Date day = Date.newInstance(month.year(), month.month(), dayInMonth(rule, month));
                if (day >= base) {
                    candidate = day;
                    break;
                }
            }
        } else {
            Integer remainder = Math.mod(rule.Start_Date__c.daysBetween(base), interval);
            candidate = remainder == 0 ? base : base.addDays(interval - remainder);
        }
        if (candidate == null || (rule.End_Date__c != null && candidate > rule.End_Date__c)) {
            return null;
        }
        return candidate;
    }

    private static Date latestOccurrence(Recurring_To_Do__c rule, Date floor, Date today) {
        Date latest;
        Date cursor = nextOccurrence(rule, floor);
        Integer steps = 0;
        while (cursor != null && cursor <= today && steps < MAX_CATCH_UP_STEPS) {
            latest = cursor;
            cursor = nextOccurrence(rule, cursor.addDays(1));
            steps++;
        }
        return latest;
    }

    private static Date firstOpenDay(Recurring_To_Do__c rule, Date today) {
        Date fromDay = today == null ? Date.today() : today;
        if (rule.Last_Generated_Date__c != null && rule.Last_Generated_Date__c >= fromDay) {
            fromDay = rule.Last_Generated_Date__c.addDays(1);
        }
        return fromDay;
    }

    /**
     * @param rule Recurring rule.
     * @return Readable schedule, for example "Every 2 weeks on Mon, Thu".
     */
    public static String summarize(Recurring_To_Do__c rule) {
        Integer interval = intervalOf(rule);
        String text;
        if (rule.Frequency__c == FREQUENCY_WEEKLY) {
            List<String> shortDays = new List<String>();
            Set<String> chosen = weekdaysOf(rule);
            for (String day : WEEKDAYS) {
                if (chosen.contains(day)) {
                    shortDays.add(day.left(3));
                }
            }
            text = (interval == 1 ? 'Weekly' : 'Every ' + interval + ' weeks') + ' on ' + String.join(shortDays, ', ');
        } else if (rule.Frequency__c == FREQUENCY_MONTHLY) {
            Integer day = rule.Day_Of_Month__c == null ? rule.Start_Date__c.day() : rule.Day_Of_Month__c.intValue();
            text = (interval == 1 ? 'Monthly' : 'Every ' + interval + ' months')
                + (day >= 31 ? ' on the last day' : ' on day ' + day + (day > 28 ? ' (or last day)' : ''));
        } else {
            text = interval == 1 ? 'Daily' : 'Every ' + interval + ' days';
        }
        if (rule.End_Date__c != null) {
            text += ' until ' + rule.End_Date__c.format();
        }
        return text.left(255);
    }

    /**
     * @param day Any date.
     * @return English weekday name matching the Days of Week picklist.
     */
    public static String weekdayName(Date day) {
        return WEEKDAYS[Math.mod(KNOWN_MONDAY.daysBetween(day), 7)];
    }

    private static Date mondayOf(Date day) {
        return day.addDays(-Math.mod(KNOWN_MONDAY.daysBetween(day), 7));
    }

    private static Integer monthsBetween(Date startDay, Date day) {
        return (day.year() - startDay.year()) * 12 + day.month() - startDay.month();
    }

    private static Integer dayInMonth(Recurring_To_Do__c rule, Date anyDayInMonth) {
        Integer wanted = rule.Day_Of_Month__c == null ? rule.Start_Date__c.day() : rule.Day_Of_Month__c.intValue();
        return Math.min(wanted, Date.daysInMonth(anyDayInMonth.year(), anyDayInMonth.month()));
    }

    private static Integer intervalOf(Recurring_To_Do__c rule) {
        return rule.Repeat_Every__c == null || rule.Repeat_Every__c < 1 ? 1 : rule.Repeat_Every__c.intValue();
    }

    private static Set<String> weekdaysOf(Recurring_To_Do__c rule) {
        if (String.isBlank(rule.Days_Of_Week__c)) {
            return new Set<String>{ weekdayName(rule.Start_Date__c) };
        }
        return new Set<String>(rule.Days_Of_Week__c.split(';'));
    }
}