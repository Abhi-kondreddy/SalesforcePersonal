/**
 * Fills the unique key and day-over-day deltas on account snapshots, copies the newest values to the account,
 * and checks milestones. Saving or deleting a snapshot also recalculates the delta on the snapshot that follows it.
 */
public without sharing class AccountSnapshotTriggerHandler {
    private static Boolean refreshingNext = false;

    public static String snapshotKey(Id accountId, Date snapshotDate) {
        return accountId + '-' + String.valueOf(snapshotDate);
    }

    public static void handleBefore(List<Account_Snapshot__c> rows) {
        Set<Id> accountIds = new Set<Id>();
        Date earliest;
        for (Account_Snapshot__c row : rows) {
            if (row.Snapshot_Date__c == null) {
                row.Snapshot_Date__c = Date.today();
            }
            row.Unique_Key__c = snapshotKey(row.Social_Account__c, row.Snapshot_Date__c);
            accountIds.add(row.Social_Account__c);
            if (earliest == null || row.Snapshot_Date__c < earliest) {
                earliest = row.Snapshot_Date__c;
            }
        }
        Date latest = rowsLatest(rows);
        Date oldest = earliest.addDays(-400);
        Map<Id, List<Account_Snapshot__c>> history = new Map<Id, List<Account_Snapshot__c>>();
        for (Account_Snapshot__c previous : [
            SELECT Social_Account__c, Snapshot_Date__c, Followers__c, Total_Views__c
            FROM Account_Snapshot__c
            WHERE Social_Account__c IN :accountIds AND Snapshot_Date__c < :latest AND Snapshot_Date__c >= :oldest
            WITH SYSTEM_MODE
            ORDER BY Snapshot_Date__c DESC
        ]) {
            if (!history.containsKey(previous.Social_Account__c)) {
                history.put(previous.Social_Account__c, new List<Account_Snapshot__c>());
            }
            history.get(previous.Social_Account__c).add(previous);
        }
        for (Account_Snapshot__c row : rows) {
            if (!history.containsKey(row.Social_Account__c)) {
                history.put(row.Social_Account__c, new List<Account_Snapshot__c>());
            }
            history.get(row.Social_Account__c).add(row);
        }
        for (Account_Snapshot__c row : rows) {
            Account_Snapshot__c previous = latestBefore(history.get(row.Social_Account__c), row.Snapshot_Date__c);
            row.Followers_Delta__c = delta(row.Followers__c, previous?.Followers__c);
            row.Views_Delta__c = delta(row.Total_Views__c, previous?.Total_Views__c);
        }
    }

    public static void handleAfter(List<Account_Snapshot__c> rows) {
        Map<Id, Account_Snapshot__c> newestByAccount = new Map<Id, Account_Snapshot__c>();
        for (Account_Snapshot__c row : rows) {
            Account_Snapshot__c current = newestByAccount.get(row.Social_Account__c);
            if (current == null || row.Snapshot_Date__c > current.Snapshot_Date__c) {
                newestByAccount.put(row.Social_Account__c, row);
            }
        }
        Map<Id, Date> latestStored = new Map<Id, Date>();
        for (AggregateResult result : [
            SELECT Social_Account__c accountId, MAX(Snapshot_Date__c) latest
            FROM Account_Snapshot__c
            WHERE Social_Account__c IN :newestByAccount.keySet()
            WITH SYSTEM_MODE
            GROUP BY Social_Account__c
        ]) {
            latestStored.put((Id) result.get('accountId'), (Date) result.get('latest'));
        }
        List<Social_Account__c> updates = new List<Social_Account__c>();
        for (Account_Snapshot__c row : newestByAccount.values()) {
            Date latest = latestStored.get(row.Social_Account__c);
            if (latest != null && row.Snapshot_Date__c < latest) {
                continue;
            }
            Social_Account__c account = new Social_Account__c(Id = row.Social_Account__c);
            Boolean changed = false;
            if (row.Followers__c != null) {
                account.Current_Followers__c = row.Followers__c;
                changed = true;
            }
            if (row.Total_Views__c != null) {
                account.Current_Total_Views__c = row.Total_Views__c;
                changed = true;
            }
            if (changed) {
                updates.add(account);
            }
        }
        if (!updates.isEmpty()) {
            Database.update(updates, AccessLevel.SYSTEM_MODE);
        }
        SocialMilestoneService.evaluate(newestByAccount.keySet());
        refreshNextDeltas(rows);
    }

    /**
     * Recalculates the delta on the next snapshot after each saved or deleted one, so back-dated entries and
     * corrections flow into the following day.
     *
     * @param rows Saved or deleted snapshots.
     */
    public static void refreshNextDeltas(List<Account_Snapshot__c> rows) {
        if (refreshingNext) {
            return;
        }
        Set<Id> accountIds = new Set<Id>();
        Set<Id> savedIds = new Set<Id>();
        Date earliest;
        for (Account_Snapshot__c row : rows) {
            accountIds.add(row.Social_Account__c);
            savedIds.add(row.Id);
            if (earliest == null || row.Snapshot_Date__c < earliest) {
                earliest = row.Snapshot_Date__c;
            }
        }
        Map<Id, List<Account_Snapshot__c>> laterByAccount = new Map<Id, List<Account_Snapshot__c>>();
        for (Account_Snapshot__c later : [
            SELECT Id, Social_Account__c, Snapshot_Date__c
            FROM Account_Snapshot__c
            WHERE Social_Account__c IN :accountIds AND Snapshot_Date__c > :earliest AND Id NOT IN :savedIds
            WITH SYSTEM_MODE
            ORDER BY Snapshot_Date__c ASC
        ]) {
            if (!laterByAccount.containsKey(later.Social_Account__c)) {
                laterByAccount.put(later.Social_Account__c, new List<Account_Snapshot__c>());
            }
            laterByAccount.get(later.Social_Account__c).add(later);
        }
        Map<Id, Account_Snapshot__c> touch = new Map<Id, Account_Snapshot__c>();
        for (Account_Snapshot__c row : rows) {
            for (Account_Snapshot__c later : laterByAccount.get(row.Social_Account__c) ?? new List<Account_Snapshot__c>()) {
                if (later.Snapshot_Date__c > row.Snapshot_Date__c) {
                    touch.put(later.Id, new Account_Snapshot__c(Id = later.Id));
                    break;
                }
            }
        }
        if (touch.isEmpty()) {
            return;
        }
        refreshingNext = true;
        try {
            Database.update(touch.values(), AccessLevel.SYSTEM_MODE);
        } finally {
            refreshingNext = false;
        }
    }

    private static Date rowsLatest(List<Account_Snapshot__c> rows) {
        Date latest;
        for (Account_Snapshot__c row : rows) {
            if (latest == null || row.Snapshot_Date__c > latest) {
                latest = row.Snapshot_Date__c;
            }
        }
        return latest;
    }

    private static Account_Snapshot__c latestBefore(List<Account_Snapshot__c> history, Date snapshotDate) {
        if (history == null) {
            return null;
        }
        Account_Snapshot__c latest;
        for (Account_Snapshot__c previous : history) {
            if (previous.Snapshot_Date__c < snapshotDate && (latest == null || previous.Snapshot_Date__c > latest.Snapshot_Date__c)) {
                latest = previous;
            }
        }
        return latest;
    }

    private static Decimal delta(Decimal current, Decimal previous) {
        return current == null || previous == null ? null : current - previous;
    }
}