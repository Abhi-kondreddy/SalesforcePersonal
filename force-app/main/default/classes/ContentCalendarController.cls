/**
 * Publishing calendar for content ideas: what is scheduled, what slipped, and posting cadence.
 */
public with sharing class ContentCalendarController {
    private static final Integer LOOKBACK_DAYS = 28;
    private static final Integer LOOKAHEAD_DAYS = 60;

    /**
     * @param clientDate The user's local date.
     * @return Scheduled ideas from the last 28 days to 60 days ahead, plus cadence counts.
     */
    @AuraEnabled(cacheable=true)
    public static ScheduleDTO getSchedule(Date clientDate) {
        Date today = clientDate == null ? Date.today() : clientDate;
        try {
            Set<String> closedStages = ContentStageConfig.terminalStages();
            ScheduleDTO schedule = new ScheduleDTO();
            Date windowStart = today.addDays(-LOOKBACK_DAYS);
            Date windowEnd = today.addDays(LOOKAHEAD_DAYS);
            for (Content_Idea__c idea : [
                SELECT Id, Name, Stage__c, Format__c, Target_Publish_Date__c, Open_Tasks__c, Is_Priority__c
                FROM Content_Idea__c
                WHERE Target_Publish_Date__c >= :windowStart AND Target_Publish_Date__c <= :windowEnd
                    AND Stage__c NOT IN :closedStages
                WITH SYSTEM_MODE
                ORDER BY Target_Publish_Date__c ASC, Name ASC
                LIMIT 200
            ]) {
                schedule.rows.add(new RowDTO(idea, today));
            }
            for (RowDTO row : schedule.rows) {
                if (row.daysLeft < 0) {
                    schedule.overdueCount++;
                } else if (row.daysLeft < 7) {
                    schedule.thisWeekCount++;
                }
            }
            schedule.unscheduledCount = [
                SELECT COUNT()
                FROM Content_Idea__c
                WHERE Target_Publish_Date__c = null AND Stage__c NOT IN :closedStages
                    AND Stage__c NOT IN ('Idea', 'Concept')
                WITH SYSTEM_MODE
            ];
            Datetime since = Datetime.newInstance(today.addDays(-LOOKBACK_DAYS), Time.newInstance(0, 0, 0, 0));
            schedule.postedLast28Days = [
                SELECT COUNT() FROM Posted_Content__c WHERE Published_At__c >= :since WITH SYSTEM_MODE
            ];
            schedule.scheduledNext28Days = 0;
            for (RowDTO row : schedule.rows) {
                if (row.daysLeft >= 0 && row.daysLeft < LOOKBACK_DAYS) {
                    schedule.scheduledNext28Days++;
                }
            }
            return schedule;
        } catch (Exception ex) {
            throw handled('Unable to load the publishing calendar: ' + ex.getMessage());
        }
    }

    /**
     * @param changes Ideas with their new Target_Publish_Date__c.
     */
    @AuraEnabled
    public static void saveDates(List<Content_Idea__c> changes) {
        if (changes == null || changes.isEmpty()) {
            return;
        }
        List<Content_Idea__c> updates = new List<Content_Idea__c>();
        for (Content_Idea__c change : changes) {
            if (change.Id == null) {
                throw handled('Choose an idea to reschedule.');
            }
            updates.add(new Content_Idea__c(Id = change.Id, Target_Publish_Date__c = change.Target_Publish_Date__c));
        }
        try {
            Database.update(updates, AccessLevel.SYSTEM_MODE);
        } catch (Exception ex) {
            throw handled('Unable to save the new dates: ' + ex.getMessage());
        }
    }

    private static AuraHandledException handled(String message) {
        AuraHandledException ex = new AuraHandledException(message);
        ex.setMessage(message);
        return ex;
    }

    /**
     * Calendar view.
     */
    public class ScheduleDTO {
        @AuraEnabled public List<RowDTO> rows = new List<RowDTO>();
        @AuraEnabled public Integer overdueCount = 0;
        @AuraEnabled public Integer thisWeekCount = 0;
        @AuraEnabled public Integer unscheduledCount = 0;
        @AuraEnabled public Integer postedLast28Days = 0;
        @AuraEnabled public Integer scheduledNext28Days = 0;
    }

    /**
     * One scheduled idea.
     */
    public class RowDTO {
        @AuraEnabled public Id id;
        @AuraEnabled public String name;
        @AuraEnabled public String stage;
        @AuraEnabled public String format;
        @AuraEnabled public Date publishDate;
        @AuraEnabled public Integer daysLeft;
        @AuraEnabled public String whenLabel;
        @AuraEnabled public Integer openTasks;
        @AuraEnabled public Boolean isPriority;

        RowDTO(Content_Idea__c idea, Date today) {
            id = idea.Id;
            name = idea.Name;
            stage = idea.Stage__c;
            format = idea.Format__c;
            publishDate = idea.Target_Publish_Date__c;
            daysLeft = today.daysBetween(idea.Target_Publish_Date__c);
            openTasks = idea.Open_Tasks__c == null ? 0 : idea.Open_Tasks__c.intValue();
            isPriority = idea.Is_Priority__c;
            if (daysLeft < 0) {
                whenLabel = (-daysLeft) + (daysLeft == -1 ? ' day late' : ' days late');
            } else if (daysLeft == 0) {
                whenLabel = 'Today';
            } else if (daysLeft == 1) {
                whenLabel = 'Tomorrow';
            } else {
                whenLabel = 'In ' + daysLeft + ' days';
            }
        }
    }
}