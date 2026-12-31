/**
 * Copies Trip_Expense__c records into Expense__c so trip spending counts toward the monthly budget.
 * Trip expenses stay the source of truth. Mirrored expenses are written with a sync bypass that is cleared
 * before the transaction finishes, and a static flag stops the link-back update from syncing again.
 * This class runs without sharing so the shared Travel category can be found or created even when the
 * running user can only read expense categories.
 */
public without sharing class TripExpenseSyncService {
    public static final String TRAVEL_CATEGORY_NAME = 'Travel';
    private static final Integer NOTES_LIMIT = 255;

    public static final String MIRROR_DELETE_ERROR =
        'This expense comes from a trip. Delete the trip expense instead.';

    @TestVisible
    private static Boolean isSyncing = false;

    /**
     * Blocks deleting a mirrored monthly expense directly. The trip expense must be deleted instead,
     * otherwise the trip still counts the money while the monthly budget does not.
     *
     * @param records Expenses about to be deleted.
     */
    public static void guardMirrorDelete(List<Expense__c> records) {
        if (isSyncing || records == null || Trip_Expense_Sync_Setting__c.getInstance().Bypass_Validation__c == true) {
            return;
        }
        for (Expense__c expense : records) {
            if (expense.Is_Trip_Expense__c == true) {
                expense.addError(MIRROR_DELETE_ERROR);
            }
        }
    }

    /**
     * Deleting a trip cascades to its trip expenses without running their triggers, so the mirrors are removed here.
     *
     * @param tripIds Trips about to be deleted.
     */
    public static void removeMirrorsForTrips(Set<Id> tripIds) {
        if (tripIds == null || tripIds.isEmpty()) {
            return;
        }
        syncAfterDelete([
            SELECT Id, Linked_Expense__c
            FROM Trip_Expense__c
            WHERE Trip__c IN :tripIds AND Linked_Expense__c != NULL
        ]);
    }

    /**
     * Undeleting a trip restores its trip expenses without running their triggers, so the mirrors are restored here.
     *
     * @param tripIds Trips that were undeleted.
     */
    public static void restoreMirrorsForTrips(Set<Id> tripIds) {
        if (tripIds == null || tripIds.isEmpty()) {
            return;
        }
        syncAfterUndelete([
            SELECT Id, Linked_Expense__c, Mirror_Expense_Id__c
            FROM Trip_Expense__c
            WHERE Trip__c IN :tripIds AND (Linked_Expense__c != NULL OR Mirror_Expense_Id__c != NULL)
        ]);
    }

    /**
     * Fills a blank expense category with the Travel category before save.
     *
     * @param records Trip expenses about to be inserted or updated.
     */
    public static void applyDefaultCategory(List<Trip_Expense__c> records) {
        if (records == null || records.isEmpty()) {
            return;
        }
        List<Trip_Expense__c> missingCategory = new List<Trip_Expense__c>();
        for (Trip_Expense__c expense : records) {
            if (expense.Expense_Category__c == null) {
                missingCategory.add(expense);
            }
        }
        if (missingCategory.isEmpty()) {
            return;
        }
        Id travelCategoryId = resolveTravelCategoryId();
        for (Trip_Expense__c expense : missingCategory) {
            expense.Expense_Category__c = travelCategoryId;
        }
    }

    /**
     * Inserts one monthly expense per new trip expense and stores the link.
     *
     * @param records Newly inserted trip expenses.
     */
    public static void syncAfterInsert(List<Trip_Expense__c> records) {
        if (isSyncing || records == null || records.isEmpty()) {
            return;
        }
        isSyncing = true;
        try {
            Map<Id, Trip__c> tripsById = loadTrips(records);
            List<Expense__c> mirrors = new List<Expense__c>();
            for (Trip_Expense__c expense : records) {
                mirrors.add(buildMirror(expense, tripsById.get(expense.Trip__c), null));
            }
            insert mirrors;
            clearBypass(mirrors);

            List<Trip_Expense__c> links = new List<Trip_Expense__c>();
            for (Integer index = 0; index < records.size(); index++) {
                links.add(
                    new Trip_Expense__c(
                        Id = records[index].Id,
                        Linked_Expense__c = mirrors[index].Id,
                        Mirror_Expense_Id__c = mirrors[index].Id
                    )
                );
            }
            update links;
        } finally {
            isSyncing = false;
        }
    }

    /**
     * Copies amount, date, category, merchant, payment method, paid-from account, and notes onto the linked monthly expense.
     *
     * @param records Updated trip expenses.
     * @param oldRecords Prior trip expenses keyed by Id.
     */
    public static void syncAfterUpdate(List<Trip_Expense__c> records, Map<Id, Trip_Expense__c> oldRecords) {
        if (isSyncing || records == null || records.isEmpty() || oldRecords == null) {
            return;
        }
        List<Trip_Expense__c> changed = new List<Trip_Expense__c>();
        for (Trip_Expense__c expense : records) {
            Trip_Expense__c previous = oldRecords.get(expense.Id);
            if (previous != null && mirrorFieldsChanged(expense, previous)) {
                changed.add(expense);
            }
        }
        if (changed.isEmpty()) {
            return;
        }

        isSyncing = true;
        try {
            Map<Id, Trip__c> tripsById = loadTrips(changed);
            List<Expense__c> mirrors = new List<Expense__c>();
            List<Trip_Expense__c> needsLink = new List<Trip_Expense__c>();
            List<Expense__c> created = new List<Expense__c>();
            for (Trip_Expense__c expense : changed) {
                if (expense.Linked_Expense__c == null) {
                    Expense__c mirror = buildMirror(expense, tripsById.get(expense.Trip__c), null);
                    created.add(mirror);
                    needsLink.add(expense);
                } else {
                    mirrors.add(buildMirror(expense, tripsById.get(expense.Trip__c), expense.Linked_Expense__c));
                }
            }
            if (!mirrors.isEmpty()) {
                update mirrors;
                clearBypass(mirrors);
            }
            if (!created.isEmpty()) {
                insert created;
                clearBypass(created);
                List<Trip_Expense__c> links = new List<Trip_Expense__c>();
                for (Integer index = 0; index < needsLink.size(); index++) {
                    links.add(
                        new Trip_Expense__c(
                            Id = needsLink[index].Id,
                            Linked_Expense__c = created[index].Id,
                            Mirror_Expense_Id__c = created[index].Id
                        )
                    );
                }
                update links;
            }
        } finally {
            isSyncing = false;
        }
    }

    /**
     * Deletes the monthly expenses that were created from the deleted trip expenses.
     *
     * @param records Deleted trip expenses.
     */
    public static void syncAfterDelete(List<Trip_Expense__c> records) {
        if (isSyncing || records == null || records.isEmpty()) {
            return;
        }
        Set<Id> expenseIds = collectLinkedExpenseIds(records);
        if (expenseIds.isEmpty()) {
            return;
        }
        isSyncing = true;
        try {
            List<Expense__c> mirrors = [SELECT Id FROM Expense__c WHERE Id IN :expenseIds];
            if (!mirrors.isEmpty()) {
                delete mirrors;
            }
        } finally {
            isSyncing = false;
        }
    }

    /**
     * Restores monthly expenses when their source trip expenses are undeleted.
     *
     * @param records Restored trip expenses.
     */
    public static void syncAfterUndelete(List<Trip_Expense__c> records) {
        if (isSyncing || records == null || records.isEmpty()) {
            return;
        }
        Set<Id> expenseIds = new Set<Id>();
        List<Trip_Expense__c> relinks = new List<Trip_Expense__c>();
        for (Trip_Expense__c expense : records) {
            Id mirrorId = expense.Linked_Expense__c;
            if (mirrorId == null && String.isNotBlank(expense.Mirror_Expense_Id__c)) {
                mirrorId = (Id) expense.Mirror_Expense_Id__c;
                relinks.add(new Trip_Expense__c(Id = expense.Id, Linked_Expense__c = mirrorId));
            }
            if (mirrorId != null) {
                expenseIds.add(mirrorId);
            }
        }
        if (expenseIds.isEmpty()) {
            return;
        }
        isSyncing = true;
        try {
            List<Expense__c> mirrors = [
                SELECT Id
                FROM Expense__c
                WHERE Id IN :expenseIds AND IsDeleted = TRUE
                ALL ROWS
            ];
            if (!mirrors.isEmpty()) {
                undelete mirrors;
            }
            if (!relinks.isEmpty()) {
                update relinks;
            }
        } finally {
            isSyncing = false;
        }
    }

    private static Expense__c buildMirror(Trip_Expense__c expense, Trip__c trip, Id mirrorId) {
        return new Expense__c(
            Id = mirrorId,
            Amount__c = expense.Amount__c,
            Expense_Date__c = expense.Expense_Date__c == null ? Date.today() : expense.Expense_Date__c,
            Expense_Category__c = expense.Expense_Category__c,
            Merchant__c = expense.Merchant__c,
            Payment_Method__c = expense.Payment_Method__c,
            Paid_From_Account__c = expense.Paid_From_Account__c,
            Notes__c = buildNotes(trip, expense),
            Trip__c = expense.Trip__c,
            Is_Trip_Expense__c = true,
            Sync_Bypass__c = true
        );
    }

    private static String buildNotes(Trip__c trip, Trip_Expense__c expense) {
        String tripName = trip == null || String.isBlank(trip.Name) ? 'Trip' : trip.Name;
        String notes = 'Trip: ' + tripName;
        if (String.isNotBlank(expense.Notes__c)) {
            notes += ' - ' + expense.Notes__c.trim();
        }
        return notes.length() > NOTES_LIMIT ? notes.substring(0, NOTES_LIMIT) : notes;
    }

    private static Boolean mirrorFieldsChanged(Trip_Expense__c newer, Trip_Expense__c older) {
        return newer.Amount__c != older.Amount__c ||
            newer.Expense_Date__c != older.Expense_Date__c ||
            newer.Expense_Category__c != older.Expense_Category__c ||
            newer.Merchant__c != older.Merchant__c ||
            newer.Payment_Method__c != older.Payment_Method__c ||
            newer.Paid_From_Account__c != older.Paid_From_Account__c ||
            newer.Notes__c != older.Notes__c ||
            newer.Trip__c != older.Trip__c;
    }

    private static Map<Id, Trip__c> loadTrips(List<Trip_Expense__c> records) {
        Set<Id> tripIds = new Set<Id>();
        for (Trip_Expense__c expense : records) {
            if (expense.Trip__c != null) {
                tripIds.add(expense.Trip__c);
            }
        }
        return new Map<Id, Trip__c>([SELECT Id, Name FROM Trip__c WHERE Id IN :tripIds]);
    }

    private static Id resolveTravelCategoryId() {
        Id currentUserId = UserInfo.getUserId();
        List<Expense_Category__c> existing = [
            SELECT Id
            FROM Expense_Category__c
            WHERE Name = :TRAVEL_CATEGORY_NAME AND OwnerId = :currentUserId
            LIMIT 1
        ];
        if (!existing.isEmpty()) {
            return existing[0].Id;
        }
        Expense_Category__c travel = new Expense_Category__c(
            Name = TRAVEL_CATEGORY_NAME,
            Category_Type__c = 'Need',
            Is_Active__c = true,
            Monthly_Budget__c = 0,
            Sort_Order__c = 90,
            Color_Hex__c = '#0E6BA8'
        );
        insert travel;
        return travel.Id;
    }

    private static void clearBypass(List<Expense__c> mirrors) {
        List<Expense__c> clearing = new List<Expense__c>();
        for (Expense__c mirror : mirrors) {
            if (mirror.Id != null) {
                clearing.add(new Expense__c(Id = mirror.Id, Sync_Bypass__c = false));
            }
        }
        if (!clearing.isEmpty()) {
            update clearing;
        }
    }

    private static Set<Id> collectLinkedExpenseIds(List<Trip_Expense__c> records) {
        Set<Id> expenseIds = new Set<Id>();
        for (Trip_Expense__c expense : records) {
            if (expense.Linked_Expense__c != null) {
                expenseIds.add(expense.Linked_Expense__c);
            }
        }
        return expenseIds;
    }
}