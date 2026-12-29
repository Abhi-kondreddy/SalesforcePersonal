/**
 * Cached reader for Social_Platform__mdt rows, with defaults for the tracking windows.
 */
public inherited sharing class SocialPlatformConfig {
    public static final Integer DEFAULT_DAILY_DAYS = 30;
    public static final Integer DEFAULT_WEEKLY_DAYS = 90;
    public static final Integer DEFAULT_COMMENT_DAYS = 90;
    public static final Integer DEFAULT_MAX_PAGES = 40;

    @TestVisible
    private static Map<String, Social_Platform__mdt> cached;

    /**
     * @return Every platform row keyed by DeveloperName.
     */
    public static Map<String, Social_Platform__mdt> all() {
        if (cached == null) {
            cached = new Map<String, Social_Platform__mdt>();
            for (Social_Platform__mdt row : [
                SELECT
                    DeveloperName, MasterLabel, Is_Active__c, Platform_Type__c, Named_Credential__c, Account_External_Id__c,
                    API_Version__c, Provider_Class__c, Daily_Tracking_Days__c, Weekly_Tracking_Days__c, Sync_Comments__c,
                    Comment_Sync_Days__c, Batch_Size__c, Max_Pages_Per_Run__c, Sort_Order__c
                FROM Social_Platform__mdt
                ORDER BY Sort_Order__c ASC
            ]) {
                cached.put(row.DeveloperName, row);
            }
        }
        return cached;
    }

    public static Social_Platform__mdt get(String developerName) {
        return String.isBlank(developerName) ? null : all().get(developerName);
    }

    /**
     * @return True when the row is active and names a client class.
     */
    public static Boolean canSync(Social_Platform__mdt config) {
        return config != null && config.Is_Active__c && String.isNotBlank(config.Provider_Class__c);
    }

    public static Integer dailyDays(Social_Platform__mdt config) {
        return intOr(config == null ? null : config.Daily_Tracking_Days__c, DEFAULT_DAILY_DAYS);
    }

    public static Integer weeklyDays(Social_Platform__mdt config) {
        return intOr(config == null ? null : config.Weekly_Tracking_Days__c, DEFAULT_WEEKLY_DAYS);
    }

    public static Integer commentDays(Social_Platform__mdt config) {
        return intOr(config == null ? null : config.Comment_Sync_Days__c, DEFAULT_COMMENT_DAYS);
    }

    public static Integer maxPages(Social_Platform__mdt config) {
        Integer pages = intOr(config == null ? null : config.Max_Pages_Per_Run__c, DEFAULT_MAX_PAGES);
        return Math.max(1, Math.min(pages, 90));
    }

    /**
     * @param account Account being synced.
     * @param config Its platform row.
     * @return Values the client needs for callouts.
     */
    public static SocialSyncModels.ClientContext contextFor(Social_Account__c account, Social_Platform__mdt config) {
        SocialSyncModels.ClientContext context = new SocialSyncModels.ClientContext();
        context.namedCredential = config.Named_Credential__c;
        context.apiVersion = config.API_Version__c;
        context.accountExternalId = String.isNotBlank(account.External_Id__c) ? account.External_Id__c : config.Account_External_Id__c;
        context.uploadsPlaylistId = account.Uploads_Playlist_Id__c;
        return context;
    }

    /**
     * @param config Platform row naming an Apex class that implements SocialPlatformClient.
     * @return A new client instance.
     */
    public static SocialPlatformClient clientFor(Social_Platform__mdt config) {
        if (!canSync(config)) {
            throw new SocialSyncModels.SyncException('This platform is not set up for automatic sync.');
        }
        Type clientType = Type.forName(config.Provider_Class__c);
        Object instance = clientType == null ? null : clientType.newInstance();
        if (!(instance instanceof SocialPlatformClient)) {
            throw new SocialSyncModels.SyncException(config.Provider_Class__c + ' does not implement SocialPlatformClient.');
        }
        return (SocialPlatformClient) instance;
    }

    private static Integer intOr(Decimal value, Integer fallback) {
        return value == null ? fallback : value.intValue();
    }
}