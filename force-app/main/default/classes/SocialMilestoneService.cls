/**
 * Marks follower, view, and post-count milestones achieved and sends a notification the first time each is reached.
 */
public without sharing class SocialMilestoneService {
    /**
     * @param accountIds Accounts whose current values changed.
     */
    public static void evaluate(Set<Id> accountIds) {
        if (accountIds == null || accountIds.isEmpty()) {
            return;
        }
        List<Social_Milestone__c> pending = [
            SELECT
                Id, Name, Metric__c, Target_Value__c, Social_Account__c, Social_Account__r.Name,
                Social_Account__r.Current_Followers__c, Social_Account__r.Current_Total_Views__c, Social_Account__r.Total_Posts__c
            FROM Social_Milestone__c
            WHERE Social_Account__c IN :accountIds AND Is_Achieved__c = FALSE AND Target_Value__c != NULL
            WITH SYSTEM_MODE
        ];
        List<Social_Milestone__c> achieved = new List<Social_Milestone__c>();
        for (Social_Milestone__c milestone : pending) {
            Decimal current = currentValue(milestone);
            if (current != null && current >= milestone.Target_Value__c) {
                achieved.add(new Social_Milestone__c(Id = milestone.Id, Is_Achieved__c = true, Achieved_Date__c = Date.today()));
                SocialNotificationService.notifyOwner(
                    'Milestone reached: ' + milestone.Name,
                    milestone.Social_Account__r.Name + ' reached ' + milestone.Target_Value__c.format() + ' ' + milestone.Metric__c.toLowerCase() + '.',
                    milestone.Id
                );
            }
        }
        if (!achieved.isEmpty()) {
            Database.update(achieved, AccessLevel.SYSTEM_MODE);
        }
    }

    /**
     * @param milestone Milestone with its account values queried.
     * @return The account's current value for the milestone metric.
     */
    public static Decimal currentValue(Social_Milestone__c milestone) {
        switch on milestone.Metric__c {
            when 'Followers' {
                return milestone.Social_Account__r.Current_Followers__c;
            }
            when 'Total Views' {
                return milestone.Social_Account__r.Current_Total_Views__c;
            }
            when 'Posts' {
                return milestone.Social_Account__r.Total_Posts__c;
            }
            when else {
                return null;
            }
        }
    }
}