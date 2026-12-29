/**
 * Moves trips through their status by date, logs paid bookings as trip expenses, and sends trip reminders.
 */
public with sharing class TripAutomationService {
    public static final String PAID = 'Paid';
    public static final String REFUNDED = 'Refunded';
    public static final String AUTO_NOTE = 'Booking paid';
    public static final Set<String> STARTABLE = new Set<String>{ 'Planning', 'Booked' };
    public static final Set<Integer> REMINDER_DAYS = new Set<Integer>{ 7, 1 };
    public static final Set<Integer> CANCEL_WARNING_DAYS = new Set<Integer>{ 2, 1 };

    /**
     * Keeps the auto-logged trip expense in step with its booking. A booking that is Paid with a cost has exactly one
     * auto expense carrying its cost, account and spend type; any other state removes it. Manually logged expenses on
     * the booking, such as a deposit, are left alone.
     *
     * @param bookings Inserted or updated bookings.
     * @param oldById Prior state, or null on insert.
     */
    public static void syncBookingExpenses(List<Booking__c> bookings, Map<Id, Booking__c> oldById) {
        Map<Id, Booking__c> changed = new Map<Id, Booking__c>();
        for (Booking__c booking : bookings) {
            Booking__c old = oldById?.get(booking.Id);
            if (old == null ? shouldLog(booking) : affectsExpense(booking, old)) {
                changed.put(booking.Id, booking);
            }
        }
        if (changed.isEmpty()) {
            return;
        }
        Map<Id, Trip_Expense__c> autoByBooking = new Map<Id, Trip_Expense__c>();
        for (Trip_Expense__c existing : [
            SELECT Id, Booking__c, Amount__c, Paid_From_Account__c, Trip_Spend_Type__c, Spend_Type__c, Trip__c
            FROM Trip_Expense__c
            WHERE Booking__c IN :changed.keySet() AND Auto_From_Booking__c = TRUE
            WITH SYSTEM_MODE
        ]) {
            autoByBooking.put(existing.Booking__c, existing);
        }
        List<Trip_Expense__c> inserts = new List<Trip_Expense__c>();
        List<Trip_Expense__c> updates = new List<Trip_Expense__c>();
        List<Trip_Expense__c> deletes = new List<Trip_Expense__c>();
        for (Booking__c booking : changed.values()) {
            Trip_Expense__c existing = autoByBooking.get(booking.Id);
            if (!shouldLog(booking)) {
                if (existing != null) {
                    deletes.add(existing);
                }
                continue;
            }
            Trip_Expense__c target = new Trip_Expense__c(
                Amount__c = booking.Cost__c,
                Paid_From_Account__c = booking.Paid_From_Account__c,
                Spend_Type__c = String.isBlank(booking.Spend_Type__c) ? 'Misc' : booking.Spend_Type__c,
                Trip_Spend_Type__c = booking.Trip_Spend_Type__c
            );
            if (existing == null) {
                target.Trip__c = booking.Trip__c;
                target.Booking__c = booking.Id;
                target.Auto_From_Booking__c = true;
                target.Expense_Date__c = Date.today();
                target.Merchant__c = booking.Name;
                target.Notes__c = AUTO_NOTE + (String.isBlank(booking.Confirmation_Number__c) ? '' : ' · ' + booking.Confirmation_Number__c);
                inserts.add(target);
            } else if (existing.Amount__c != target.Amount__c
                    || existing.Paid_From_Account__c != target.Paid_From_Account__c
                    || existing.Spend_Type__c != target.Spend_Type__c
                    || existing.Trip_Spend_Type__c != target.Trip_Spend_Type__c) {
                target.Id = existing.Id;
                updates.add(target);
            }
        }
        if (!deletes.isEmpty()) {
            Database.delete(deletes, AccessLevel.SYSTEM_MODE);
        }
        if (!updates.isEmpty()) {
            Database.update(updates, AccessLevel.SYSTEM_MODE);
        }
        if (!inserts.isEmpty()) {
            Database.insert(inserts, AccessLevel.SYSTEM_MODE);
        }
    }

    private static Boolean shouldLog(Booking__c booking) {
        return booking.Payment_Status__c == PAID && booking.Trip__c != null && booking.Cost__c != null && booking.Cost__c > 0;
    }

    private static Boolean affectsExpense(Booking__c booking, Booking__c old) {
        return booking.Payment_Status__c != old.Payment_Status__c
            || booking.Cost__c != old.Cost__c
            || booking.Paid_From_Account__c != old.Paid_From_Account__c
            || booking.Spend_Type__c != old.Spend_Type__c
            || booking.Trip_Spend_Type__c != old.Trip_Spend_Type__c;
    }

    /**
     * Starts trips whose first day has arrived and completes trips whose last day has passed.
     *
     * @param today Day being processed.
     * @return Number of trips changed.
     */
    public static Integer updateStatuses(Date today) {
        List<Trip__c> updates = new List<Trip__c>();
        for (Trip__c trip : [
            SELECT Id, Name, Destination__c, Status__c, Start_Date__c, End_Date__c
            FROM Trip__c
            WHERE Start_Date__c != null AND End_Date__c != null
                AND ((Status__c IN :STARTABLE AND Start_Date__c <= :today)
                    OR (Status__c = 'In Progress' AND End_Date__c < :today))
            WITH SYSTEM_MODE
            LIMIT 200
        ]) {
            String place = String.isBlank(trip.Destination__c) ? trip.Name : trip.Destination__c;
            if (trip.End_Date__c < today) {
                updates.add(new Trip__c(Id = trip.Id, Status__c = 'Completed'));
                if (trip.Status__c == 'Planning') {
                    TrackerNotificationService.notifyOwner(
                        place + ' dates have passed',
                        'The trip was still in Planning, so it is now marked completed. Set it to Cancelled if you did not go.',
                        trip.Id
                    );
                } else {
                    TrackerNotificationService.notifyOwner(
                        'Welcome back from ' + place,
                        'The trip is marked completed. Open it for your recap: spend against budget, places, and shots.',
                        trip.Id
                    );
                }
                continue;
            }
            updates.add(new Trip__c(Id = trip.Id, Status__c = 'In Progress'));
            TrackerNotificationService.notifyOwner('Day 1 in ' + place, 'The trip is now in progress. Today\'s plan is on the Trip Planner home.', trip.Id);
        }
        if (!updates.isEmpty()) {
            Database.update(updates, AccessLevel.SYSTEM_MODE);
        }
        return updates.size();
    }

    /**
     * Reminds about trips starting in a week or tomorrow, and about free cancellation that is about to end.
     *
     * @param today Day being processed.
     */
    public static void sendReminders(Date today) {
        List<Date> startDays = new List<Date>();
        for (Integer days : REMINDER_DAYS) {
            startDays.add(today.addDays(days));
        }
        List<Trip__c> upcoming = [
            SELECT Id, Name, Destination__c, Start_Date__c,
                (SELECT Id FROM To_Dos__r WHERE Status__c NOT IN :ToDoConstants.CLOSED_STATUSES),
                (SELECT Id FROM Bookings__r WHERE Payment_Status__c != :PAID AND Payment_Status__c != 'Refunded')
            FROM Trip__c
            WHERE Start_Date__c IN :startDays AND Status__c NOT IN ('Cancelled', 'Completed', 'Idea')
            WITH SYSTEM_MODE
        ];
        for (Trip__c trip : upcoming) {
            Integer days = today.daysBetween(trip.Start_Date__c);
            String place = String.isBlank(trip.Destination__c) ? trip.Name : trip.Destination__c;
            List<String> open = new List<String>();
            if (!trip.To_Dos__r.isEmpty()) {
                open.add(trip.To_Dos__r.size() + ' open to-do' + (trip.To_Dos__r.size() == 1 ? '' : 's'));
            }
            if (!trip.Bookings__r.isEmpty()) {
                open.add(trip.Bookings__r.size() + ' unpaid booking' + (trip.Bookings__r.size() == 1 ? '' : 's'));
            }
            String body = open.isEmpty() ? 'Everything is paid and done. Check the packing list.' : 'Still to do: ' + String.join(open, ', ') + '.';
            TrackerNotificationService.notifyOwner(
                place + (days == 1 ? ' starts tomorrow' : ' starts in ' + days + ' days'),
                body,
                trip.Id
            );
        }

        List<Date> deadlines = new List<Date>();
        for (Integer days : CANCEL_WARNING_DAYS) {
            deadlines.add(today.addDays(days));
        }
        for (Booking__c booking : [
            SELECT Id, Name, Cancellation_Deadline__c, Trip__r.Name
            FROM Booking__c
            WHERE Cancellation_Deadline__c IN :deadlines AND Payment_Status__c != 'Refunded'
                AND Trip__r.Status__c NOT IN ('Cancelled', 'Completed')
            WITH SYSTEM_MODE
        ]) {
            Integer days = today.daysBetween(booking.Cancellation_Deadline__c);
            TrackerNotificationService.notifyOwner(
                'Free cancellation ' + (days == 1 ? 'ends tomorrow' : 'ends in ' + days + ' days') + ': ' + booking.Name,
                'Decide whether to keep this booking for ' + booking.Trip__r.Name + '.',
                booking.Id
            );
        }
    }
}