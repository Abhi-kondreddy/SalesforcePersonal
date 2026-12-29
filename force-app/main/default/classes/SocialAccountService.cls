/**
 * Creates a Social_Account__c for each active platform row that names an account, so setup is only metadata
 * plus the credential.
 */
public without sharing class SocialAccountService {
    /**
     * @return Accounts created in this call.
     */
    public static List<Social_Account__c> ensureAccounts() {
        Map<String, Social_Platform__mdt> byExternalId = new Map<String, Social_Platform__mdt>();
        for (Social_Platform__mdt config : SocialPlatformConfig.all().values()) {
            if (SocialPlatformConfig.canSync(config) && String.isNotBlank(config.Account_External_Id__c)) {
                byExternalId.put(config.Account_External_Id__c, config);
            }
        }
        List<Social_Account__c> created = new List<Social_Account__c>();
        if (byExternalId.isEmpty()) {
            return created;
        }
        for (Social_Account__c existing : [
            SELECT External_Id__c
            FROM Social_Account__c
            WHERE External_Id__c IN :byExternalId.keySet()
            WITH SYSTEM_MODE
        ]) {
            byExternalId.remove(existing.External_Id__c);
        }
        for (String externalId : byExternalId.keySet()) {
            Social_Platform__mdt config = byExternalId.get(externalId);
            created.add(new Social_Account__c(
                Name = config.MasterLabel + ' account',
                Platform__c = config.Platform_Type__c,
                Sync_Mode__c = 'API',
                Platform_Config__c = config.DeveloperName,
                External_Id__c = externalId,
                Is_Active__c = true
            ));
        }
        if (!created.isEmpty()) {
            Database.insert(created, AccessLevel.SYSTEM_MODE);
        }
        return created;
    }

    /**
     * @return Active accounts set to sync through the API.
     */
    public static List<Social_Account__c> syncableAccounts() {
        List<Social_Account__c> accounts = new List<Social_Account__c>();
        for (Social_Account__c account : [
            SELECT Id, Platform_Config__c
            FROM Social_Account__c
            WHERE Is_Active__c = TRUE AND Sync_Mode__c = 'API'
            WITH SYSTEM_MODE
            ORDER BY Name
        ]) {
            if (SocialPlatformConfig.canSync(SocialPlatformConfig.get(account.Platform_Config__c))) {
                accounts.add(account);
            }
        }
        return accounts;
    }
}