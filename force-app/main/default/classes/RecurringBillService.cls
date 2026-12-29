/**
 * Logs recurring bills as expenses, moves their due dates forward, and sends due-date reminders.
 */
public with sharing class RecurringBillService {
    private static final Integer MAX_CATCH_UP = 12;
    private static final Integer OVERDUE_REPEAT_DAYS = 3;
    private static final Integer MAX_REMIND_DAYS = 99;

    /** True while this service writes bills or payments, so trigger rules for manual edits stay out of the way. */
    @TestVisible
    private static Boolean systemWrite = false;

    /**
     * @param due Current due date.
     * @param frequency Monthly, Quarterly, or Yearly.
     * @return The following due date.
     */
    public static Date nextDueAfter(Date due, String frequency) {
        return shift(due, frequency, null, 1);
    }

    /**
     * Next due date that keeps the bill's day of month, so a bill due on the 31st returns to the 31st after a
     * shorter month.
     *
     * @param bill Bill with Frequency__c and Due_Day__c.
     * @param due Current due date.
     * @return The following due date.
     */
    public static Date nextDueFor(Recurring_Bill__c bill, Date due) {
        return shift(due, bill.Frequency__c, dueDay(bill, due), 1);
    }

    /**
     * @param bill Bill with Frequency__c and Due_Day__c.
     * @param due Current due date.
     * @return The due date one period earlier.
     */
    public static Date previousDueFor(Recurring_Bill__c bill, Date due) {
        return shift(due, bill.Frequency__c, dueDay(bill, due), -1);
    }

    private static Integer dueDay(Recurring_Bill__c bill, Date due) {
        return bill.Due_Day__c == null ? due.day() : bill.Due_Day__c.intValue();
    }

    private static Date shift(Date due, String frequency, Integer day, Integer direction) {
        Integer months = frequency == 'Yearly' ? 12 : frequency == 'Quarterly' ? 3 : 1;
        Date moved = due.addMonths(months * direction);
        if (day == null) {
            return moved;
        }
        Integer lastDay = Date.daysInMonth(moved.year(), moved.month());
        return Date.newInstance(moved.year(), moved.month(), Math.min(day, lastDay));
    }

    /**
     * Before-save rules for bills edited by the user: remembers the day of month the bill is due, and when a paused
     * bill is resumed, moves a past due date forward to the next upcoming one so the paused periods are not logged.
     *
     * @param bills New bill values.
     * @param oldMap Previous values, null on insert.
     * @param today Current day.
     */
    public static void beforeSave(List<Recurring_Bill__c> bills, Map<Id, Recurring_Bill__c> oldMap, Date today) {
        if (systemWrite) {
            return;
        }
        for (Recurring_Bill__c bill : bills) {
            Recurring_Bill__c old = oldMap?.get(bill.Id);
            Boolean resumed = old != null && !old.Active__c && bill.Active__c;
            if (resumed && bill.Next_Due_Date__c != null && bill.Next_Due_Date__c < today) {
                if (bill.Due_Day__c == null) {
                    bill.Due_Day__c = bill.Next_Due_Date__c.day();
                }
                Date due = bill.Next_Due_Date__c;
                Integer guard = 0;
                while (due < today && guard < 1200) {
                    due = nextDueFor(bill, due);
                    guard++;
                }
                bill.Next_Due_Date__c = due;
                continue;
            }
            Boolean dateChanged = old == null || bill.Next_Due_Date__c != old.Next_Due_Date__c;
            if (bill.Next_Due_Date__c != null && (dateChanged || bill.Due_Day__c == null)) {
                bill.Due_Day__c = bill.Next_Due_Date__c.day();
            }
        }
    }

    /**
     * After-save rules for bills edited by the user: pausing a bill or moving its due date cancels its open "Pay"
     * to-do. The nightly run creates a new one for the new due date.
     *
     * @param bills New bill values.
     * @param oldMap Previous values.
     */
    public static void afterUpdate(List<Recurring_Bill__c> bills, Map<Id, Recurring_Bill__c> oldMap) {
        if (systemWrite) {
            return;
        }
        Set<Id> cancel = new Set<Id>();
        for (Recurring_Bill__c bill : bills) {
            Recurring_Bill__c old = oldMap.get(bill.Id);
            if ((old.Active__c && !bill.Active__c) || bill.Next_Due_Date__c != old.Next_Due_Date__c) {
                cancel.add(bill.Id);
            }
        }
        if (!cancel.isEmpty()) {
            closePayTodos(cancel, ToDoConstants.STATUS_CANCELLED, null);
        }
    }

    /**
     * Clears the bill link on expenses that were not logged by this service, such as a cloned bill payment.
     *
     * @param expenses Expenses being inserted.
     */
    public static void stripCopiedBillLinks(List<Expense__c> expenses) {
        if (systemWrite) {
            return;
        }
        for (Expense__c expense : expenses) {
            expense.Recurring_Bill__c = null;
        }
    }

    /**
     * Undoes deleted bill payments. When the deleted payments are the latest ones for a bill, the due date moves
     * back one period per payment and the matching "Pay" to-do reopens.
     *
     * @param deleted Deleted expenses.
     */
    public static void reversePayments(List<Expense__c> deleted) {
        Map<Id, List<Date>> datesByBill = datesByBill(deleted);
        if (datesByBill.isEmpty()) {
            return;
        }
        Map<Id, Date> latestRemaining = latestPayments(datesByBill.keySet());
        List<Recurring_Bill__c> updates = new List<Recurring_Bill__c>();
        Set<String> reopenKeys = new Set<String>();
        for (Recurring_Bill__c bill : selectBills(datesByBill.keySet())) {
            Date remaining = latestRemaining.get(bill.Id);
            Integer undo = 0;
            for (Date paid : datesByBill.get(bill.Id)) {
                if (remaining == null || paid >= remaining) {
                    undo++;
                }
            }
            if (undo == 0 || bill.Next_Due_Date__c == null) {
                continue;
            }
            Date due = bill.Next_Due_Date__c;
            for (Integer i = 0; i < undo; i++) {
                due = previousDueFor(bill, due);
            }
            updates.add(new Recurring_Bill__c(Id = bill.Id, Next_Due_Date__c = due, Last_Paid_Date__c = remaining));
            reopenKeys.add(todoKey(bill.Id, due));
        }
        writeBills(updates);

        List<To_Do__c> reopened = [
            SELECT Id
            FROM To_Do__c
            WHERE Recurrence_Key__c IN :reopenKeys AND Status__c = :ToDoConstants.STATUS_COMPLETED
            WITH SYSTEM_MODE
        ];
        for (To_Do__c row : reopened) {
            row.Status__c = ToDoConstants.STATUS_NEW;
            row.Completed_Date__c = null;
        }
        Database.update(reopened, AccessLevel.SYSTEM_MODE);
    }

    /**
     * Re-applies restored bill payments. A restored payment dated on or after the bill's last payment moves the due
     * date forward again and completes the open "Pay" to-do.
     *
     * @param restored Undeleted expenses.
     */
    public static void reapplyPayments(List<Expense__c> restored) {
        Map<Id, List<Date>> datesByBill = datesByBill(restored);
        if (datesByBill.isEmpty()) {
            return;
        }
        List<Recurring_Bill__c> updates = new List<Recurring_Bill__c>();
        Map<Id, Date> paidDay = new Map<Id, Date>();
        for (Recurring_Bill__c bill : selectBills(datesByBill.keySet())) {
            Date latest = bill.Last_Paid_Date__c;
            Integer redo = 0;
            for (Date paid : datesByBill.get(bill.Id)) {
                if (bill.Last_Paid_Date__c == null || paid >= bill.Last_Paid_Date__c) {
                    redo++;
                    latest = latest == null || paid > latest ? paid : latest;
                }
            }
            if (redo == 0 || bill.Next_Due_Date__c == null) {
                continue;
            }
            Date due = bill.Next_Due_Date__c;
            for (Integer i = 0; i < redo; i++) {
                due = nextDueFor(bill, due);
            }
            updates.add(new Recurring_Bill__c(Id = bill.Id, Next_Due_Date__c = due, Last_Paid_Date__c = latest));
            paidDay.put(bill.Id, latest);
        }
        writeBills(updates);
        closePayTodos(paidDay, ToDoConstants.STATUS_COMPLETED);
    }

    /**
     * Logs one payment for the bill and moves its due date forward.
     *
     * @param billId Bill to pay.
     * @param paidDate Day the payment is logged for. Defaults to today.
     * @return The created expense Id.
     */
    public static Id markPaid(Id billId, Date paidDate) {
        return payBills(new Map<Id, Date>{ billId => paidDate }).get(billId);
    }

    /**
     * Moves the bill to its next due date without logging a payment and cancels its open "Pay" to-do.
     *
     * @param billId Bill to skip.
     * @return The new due date.
     */
    public static Date skip(Id billId) {
        Recurring_Bill__c bill = selectBills(new Set<Id>{ billId })[0];
        Date next = nextDueFor(bill, bill.Next_Due_Date__c);
        writeBills(new List<Recurring_Bill__c>{ new Recurring_Bill__c(Id = billId, Next_Due_Date__c = next) });
        closePayTodos(new Set<Id>{ billId }, ToDoConstants.STATUS_CANCELLED, null);
        return next;
    }

    /**
     * Logs one payment per bill and moves each due date forward.
     *
     * @param dayByBill Payment day per bill. A null day means today.
     * @return Created expense Id per bill.
     */
    public static Map<Id, Id> payBills(Map<Id, Date> dayByBill) {
        Map<Id, Expense__c> expenseByBill = new Map<Id, Expense__c>();
        List<Recurring_Bill__c> updates = new List<Recurring_Bill__c>();
        Map<Id, Date> paidDay = new Map<Id, Date>();
        for (Recurring_Bill__c bill : selectBills(dayByBill.keySet())) {
            Date day = dayByBill.get(bill.Id) ?? Date.today();
            expenseByBill.put(bill.Id, buildExpense(bill, day));
            updates.add(new Recurring_Bill__c(
                Id = bill.Id,
                Last_Paid_Date__c = day,
                Next_Due_Date__c = nextDueFor(bill, bill.Next_Due_Date__c)
            ));
            paidDay.put(bill.Id, day);
        }
        insertPayments(expenseByBill.values());
        writeBills(updates);
        closePayTodos(paidDay, ToDoConstants.STATUS_COMPLETED);
        Map<Id, Id> result = new Map<Id, Id>();
        for (Id billId : expenseByBill.keySet()) {
            result.put(billId, expenseByBill.get(billId).Id);
        }
        return result;
    }

    /**
     * Logs automatic bills that are due and reminds about the rest. Runs once a day.
     *
     * @param today Day being processed.
     */
    public static void processDue(Date today) {
        cancelStaleTodos();
        List<Recurring_Bill__c> bills = [
            SELECT Id, Name, Amount__c, Expense_Category__c, Frequency__c, Next_Due_Date__c, Payment_Method__c,
                Merchant__c, Auto_Log__c, Remind_Days_Before__c, Paid_From_Account__c, Due_Day__c
            FROM Recurring_Bill__c
            WHERE Active__c = TRUE AND Next_Due_Date__c <= :today.addDays(MAX_REMIND_DAYS)
            WITH SYSTEM_MODE
            ORDER BY Next_Due_Date__c ASC
            LIMIT 500
        ];
        List<Recurring_Bill__c> manual = new List<Recurring_Bill__c>();
        List<Recurring_Bill__c> autoDue = new List<Recurring_Bill__c>();
        for (Recurring_Bill__c bill : bills) {
            if (!bill.Auto_Log__c && today.daysBetween(bill.Next_Due_Date__c) <= remindDays(bill)) {
                manual.add(bill);
            } else if (bill.Auto_Log__c && bill.Next_Due_Date__c <= today) {
                autoDue.add(bill);
            }
        }
        autoLog(autoDue, today);
        Set<Id> newTodos = createPayTodos(manual);
        for (Recurring_Bill__c bill : manual) {
            remind(bill, today, newTodos.contains(bill.Id));
        }
    }

    private static void autoLog(List<Recurring_Bill__c> bills, Date today) {
        if (bills.isEmpty()) {
            return;
        }
        List<Expense__c> expenses = new List<Expense__c>();
        List<Recurring_Bill__c> updates = new List<Recurring_Bill__c>();
        Map<Id, Date> paidDay = new Map<Id, Date>();
        List<String> logged = new List<String>();
        for (Recurring_Bill__c bill : bills) {
            Date due = bill.Next_Due_Date__c;
            Date lastPaid;
            Integer guard = 0;
            while (due <= today && guard < MAX_CATCH_UP) {
                expenses.add(buildExpense(bill, due));
                lastPaid = due;
                due = nextDueFor(bill, due);
                guard++;
            }
            updates.add(new Recurring_Bill__c(Id = bill.Id, Next_Due_Date__c = due, Last_Paid_Date__c = lastPaid));
            paidDay.put(bill.Id, today);
            logged.add(bill.Name + ' ' + bill.Amount__c.setScale(0, System.RoundingMode.HALF_UP).format());
        }
        Savepoint sp = Database.setSavepoint();
        try {
            insertPayments(expenses);
            writeBills(updates);
            closePayTodos(paidDay, ToDoConstants.STATUS_COMPLETED);
        } catch (Exception ex) {
            Database.rollback(sp);
            TrackerNotificationService.notifyOwner(
                'Automatic bills were not logged',
                'Nothing was logged tonight because of an error: ' + ex.getMessage() + '. It will try again tomorrow.',
                null
            );
            return;
        }
        TrackerNotificationService.notifyOwner(
            logged.size() == 1 ? 'Bill logged' : logged.size() + ' bills logged',
            'Logged automatically: ' + String.join(logged, ', ') + '.',
            updates.size() == 1 ? updates[0].Id : null
        );
    }

    /**
     * Closes the open "Pay" to-dos of the given bills.
     *
     * @param billIds Bills whose to-dos to close.
     * @param status Completed when the bill was paid, Cancelled when the payment was skipped.
     * @param day Completion date for completed to-dos.
     */
    public static void closePayTodos(Set<Id> billIds, String status, Date day) {
        Map<Id, Date> dayByBill = new Map<Id, Date>();
        for (Id billId : billIds) {
            dayByBill.put(billId, day);
        }
        closePayTodos(dayByBill, status);
    }

    private static void closePayTodos(Map<Id, Date> dayByBill, String status) {
        if (dayByBill.isEmpty()) {
            return;
        }
        Set<Id> billIds = dayByBill.keySet();
        List<To_Do__c> open = [
            SELECT Id, Recurring_Bill__c
            FROM To_Do__c
            WHERE Recurring_Bill__c IN :billIds AND Status__c NOT IN :ToDoConstants.CLOSED_STATUSES
            WITH SYSTEM_MODE
        ];
        for (To_Do__c row : open) {
            row.Status__c = status;
            row.Is_Priority__c = false;
            if (status == ToDoConstants.STATUS_COMPLETED) {
                row.Completed_Date__c = dayByBill.get(row.Recurring_Bill__c) ?? Date.today();
            }
        }
        Database.update(open, AccessLevel.SYSTEM_MODE);
    }

    /**
     * Marks bills paid when their "Pay" to-do for the current due date is completed, even if the to-do was snoozed
     * to another day.
     *
     * @param rows Completed bill to-dos.
     */
    public static void payFromTodos(List<To_Do__c> rows) {
        Map<Id, To_Do__c> byBill = new Map<Id, To_Do__c>();
        for (To_Do__c row : rows) {
            byBill.put(row.Recurring_Bill__c, row);
        }
        Map<Id, Date> toPay = new Map<Id, Date>();
        for (Recurring_Bill__c bill : [
            SELECT Id, Next_Due_Date__c
            FROM Recurring_Bill__c
            WHERE Id IN :byBill.keySet()
            WITH SYSTEM_MODE
        ]) {
            To_Do__c row = byBill.get(bill.Id);
            if (bill.Next_Due_Date__c != null && row.Recurrence_Key__c == todoKey(bill.Id, bill.Next_Due_Date__c)) {
                toPay.put(bill.Id, row.Completed_Date__c);
            }
        }
        if (!toPay.isEmpty()) {
            payBills(toPay);
        }
    }

    private static void cancelStaleTodos() {
        List<To_Do__c> open = [
            SELECT Id, Recurring_Bill__c, Recurrence_Key__c, Recurring_Bill__r.Active__c, Recurring_Bill__r.Next_Due_Date__c
            FROM To_Do__c
            WHERE Source__c = :ToDoConstants.SOURCE_BILL AND Status__c NOT IN :ToDoConstants.CLOSED_STATUSES
            WITH SYSTEM_MODE
            LIMIT 500
        ];
        List<To_Do__c> stale = new List<To_Do__c>();
        for (To_Do__c row : open) {
            Boolean current = row.Recurring_Bill__c != null && row.Recurring_Bill__r.Active__c
                && row.Recurrence_Key__c == todoKey(row.Recurring_Bill__c, row.Recurring_Bill__r.Next_Due_Date__c);
            if (!current) {
                stale.add(new To_Do__c(Id = row.Id, Status__c = ToDoConstants.STATUS_CANCELLED, Is_Priority__c = false));
            }
        }
        Database.update(stale, AccessLevel.SYSTEM_MODE);
    }

    private static Set<Id> createPayTodos(List<Recurring_Bill__c> bills) {
        Map<String, Recurring_Bill__c> byKey = new Map<String, Recurring_Bill__c>();
        for (Recurring_Bill__c bill : bills) {
            byKey.put(todoKey(bill.Id, bill.Next_Due_Date__c), bill);
        }
        Set<Id> created = new Set<Id>();
        if (byKey.isEmpty()) {
            return created;
        }
        for (To_Do__c existing : [SELECT Recurrence_Key__c FROM To_Do__c WHERE Recurrence_Key__c IN :byKey.keySet() WITH SYSTEM_MODE]) {
            byKey.remove(existing.Recurrence_Key__c);
        }
        List<To_Do__c> rows = new List<To_Do__c>();
        for (String key : byKey.keySet()) {
            Recurring_Bill__c bill = byKey.get(key);
            String amount = bill.Amount__c.setScale(0, System.RoundingMode.HALF_UP).format();
            rows.add(new To_Do__c(
                Name = ('Pay ' + bill.Name).left(80),
                Description__c = amount + ' due on ' + bill.Next_Due_Date__c.format() + '. Completing this to-do marks the bill paid and logs the expense.',
                Type__c = 'Personal',
                Status__c = ToDoConstants.STATUS_NEW,
                Source__c = ToDoConstants.SOURCE_BILL,
                Due_Date__c = bill.Next_Due_Date__c,
                Recurring_Bill__c = bill.Id,
                Recurrence_Key__c = key
            ));
            created.add(bill.Id);
        }
        Database.insert(rows, AccessLevel.SYSTEM_MODE);
        return created;
    }

    private static String todoKey(Id billId, Date due) {
        return 'BILL-' + billId + '-' + String.valueOf(due);
    }

    private static Integer remindDays(Recurring_Bill__c bill) {
        return bill.Remind_Days_Before__c == null ? 3 : bill.Remind_Days_Before__c.intValue();
    }

    private static void remind(Recurring_Bill__c bill, Date today, Boolean firstTime) {
        Integer daysLeft = today.daysBetween(bill.Next_Due_Date__c);
        Integer remindAt = remindDays(bill);
        String amount = bill.Amount__c.setScale(0, System.RoundingMode.HALF_UP).format();
        String title;
        if (daysLeft > 0 && (daysLeft == remindAt || firstTime)) {
            title = bill.Name + ' is due in ' + daysLeft + ' day' + (daysLeft == 1 ? '' : 's');
        } else if (daysLeft == 0) {
            title = bill.Name + ' is due today';
        } else if (daysLeft < 0 && Math.mod(-daysLeft - 1, OVERDUE_REPEAT_DAYS) == 0) {
            Integer late = -daysLeft;
            title = bill.Name + ' is overdue by ' + late + ' day' + (late == 1 ? '' : 's');
        }
        if (title != null) {
            TrackerNotificationService.notifyOwner(title, amount + ' due on ' + bill.Next_Due_Date__c.format() + '. Mark it paid to log the expense.', bill.Id);
        }
    }

    private static Map<Id, List<Date>> datesByBill(List<Expense__c> expenses) {
        Map<Id, List<Date>> result = new Map<Id, List<Date>>();
        for (Expense__c expense : expenses) {
            if (expense.Recurring_Bill__c != null) {
                if (!result.containsKey(expense.Recurring_Bill__c)) {
                    result.put(expense.Recurring_Bill__c, new List<Date>());
                }
                result.get(expense.Recurring_Bill__c).add(expense.Expense_Date__c);
            }
        }
        return result;
    }

    private static Map<Id, Date> latestPayments(Set<Id> billIds) {
        Map<Id, Date> latest = new Map<Id, Date>();
        for (AggregateResult row : [
            SELECT Recurring_Bill__c bill, MAX(Expense_Date__c) latest
            FROM Expense__c
            WHERE Recurring_Bill__c IN :billIds
            WITH SYSTEM_MODE
            GROUP BY Recurring_Bill__c
        ]) {
            latest.put((Id) row.get('bill'), (Date) row.get('latest'));
        }
        return latest;
    }

    private static void insertPayments(List<Expense__c> expenses) {
        systemWrite = true;
        try {
            Database.insert(expenses, AccessLevel.SYSTEM_MODE);
        } finally {
            systemWrite = false;
        }
    }

    private static void writeBills(List<Recurring_Bill__c> bills) {
        systemWrite = true;
        try {
            Database.update(bills, AccessLevel.SYSTEM_MODE);
        } finally {
            systemWrite = false;
        }
    }

    private static Expense__c buildExpense(Recurring_Bill__c bill, Date day) {
        return new Expense__c(
            Expense_Category__c = bill.Expense_Category__c,
            Amount__c = bill.Amount__c,
            Expense_Date__c = day,
            Merchant__c = String.isBlank(bill.Merchant__c) ? bill.Name : bill.Merchant__c,
            Payment_Method__c = bill.Payment_Method__c,
            Paid_From_Account__c = bill.Paid_From_Account__c,
            Recurring_Bill__c = bill.Id,
            Notes__c = 'Recurring bill: ' + bill.Name
        );
    }

    /**
     * @param ids Bills to read. Pass null for all active bills.
     * @return Bills ordered by due date.
     */
    public static List<Recurring_Bill__c> selectBills(Set<Id> ids) {
        if (ids == null) {
            return [
                SELECT Id, Name, Amount__c, Expense_Category__c, Expense_Category__r.Name, Frequency__c, Next_Due_Date__c,
                    Payment_Method__c, Merchant__c, Auto_Log__c, Last_Paid_Date__c, Remind_Days_Before__c, Paid_From_Account__c,
                    Paid_From_Account__r.Name, Due_Day__c
                FROM Recurring_Bill__c
                WHERE Active__c = TRUE
                WITH SYSTEM_MODE
                ORDER BY Next_Due_Date__c ASC
                LIMIT 200
            ];
        }
        return [
            SELECT Id, Name, Amount__c, Expense_Category__c, Expense_Category__r.Name, Frequency__c, Next_Due_Date__c,
                Payment_Method__c, Merchant__c, Auto_Log__c, Last_Paid_Date__c, Remind_Days_Before__c, Paid_From_Account__c,
                Paid_From_Account__r.Name, Due_Day__c
            FROM Recurring_Bill__c
            WHERE Id IN :ids
            WITH SYSTEM_MODE
        ];
    }
}