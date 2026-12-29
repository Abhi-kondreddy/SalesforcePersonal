/**
 * Cached reader for the content pipeline stages and the default tasks each stage creates.
 */
public inherited sharing class ContentStageConfig {
    public static final String FALLBACK_PRIORITY_STAGE = 'Prioritized';

    private static List<Content_Stage__mdt> cachedStages;
    private static List<Content_Task_Template__mdt> cachedTemplates;

    /**
     * @return Stages in board order.
     */
    public static List<Content_Stage__mdt> stages() {
        if (cachedStages == null) {
            cachedStages = [
                SELECT DeveloperName, MasterLabel, Stage_Value__c, Sort_Order__c, Is_Priority_Stage__c, Is_Terminal__c, Auto_Advance__c
                FROM Content_Stage__mdt
                ORDER BY Sort_Order__c ASC
            ];
        }
        return cachedStages;
    }

    /**
     * @param stageValue Content_Idea__c.Stage__c value.
     * @return The stage row, or null when the value is not configured.
     */
    public static Content_Stage__mdt stageFor(String stageValue) {
        if (String.isBlank(stageValue)) {
            return null;
        }
        for (Content_Stage__mdt stage : stages()) {
            if (stage.Stage_Value__c == stageValue) {
                return stage;
            }
        }
        return null;
    }

    /**
     * @return The stage that makes an idea a priority.
     */
    public static String priorityStage() {
        for (Content_Stage__mdt stage : stages()) {
            if (stage.Is_Priority_Stage__c) {
                return stage.Stage_Value__c;
            }
        }
        return FALLBACK_PRIORITY_STAGE;
    }

    /**
     * @return The last non-terminal stage before the priority stage, used when an idea stops being a priority.
     */
    public static String stageBeforePriority() {
        String previous;
        String priority = priorityStage();
        for (Content_Stage__mdt stage : stages()) {
            if (stage.Stage_Value__c == priority) {
                return previous;
            }
            if (!stage.Is_Terminal__c) {
                previous = stage.Stage_Value__c;
            }
        }
        return previous;
    }

    /**
     * @return Stage values marked terminal in the stage metadata, such as Posted, Archived, and Dropped.
     */
    public static Set<String> terminalStages() {
        Set<String> values = new Set<String>();
        for (Content_Stage__mdt stage : stages()) {
            if (stage.Is_Terminal__c) {
                values.add(stage.Stage_Value__c);
            }
        }
        return values;
    }

    public static Boolean isTerminal(String stageValue) {
        Content_Stage__mdt stage = stageFor(stageValue);
        return stage != null && stage.Is_Terminal__c;
    }

    public static Boolean isValidStage(String stageValue) {
        return stageFor(stageValue) != null;
    }

    /**
     * @param stageValue Stage to check.
     * @return True for the priority stage and every non-terminal stage after it.
     */
    public static Boolean isPriorityOrLater(String stageValue) {
        Content_Stage__mdt stage = stageFor(stageValue);
        Content_Stage__mdt priority = stageFor(priorityStage());
        if (stage == null || priority == null || stage.Is_Terminal__c) {
            return false;
        }
        return stage.Sort_Order__c >= priority.Sort_Order__c;
    }

    /**
     * @param stageValue Current stage.
     * @param format Idea format, used to skip auto-advance stages that have no tasks for it.
     * @return The stage an idea moves to when its current stage is finished, or null.
     */
    public static String nextStage(String stageValue, String format) {
        Content_Stage__mdt current = stageFor(stageValue);
        if (current == null) {
            return null;
        }
        Boolean passed = false;
        for (Content_Stage__mdt stage : stages()) {
            if (stage.Stage_Value__c == stageValue) {
                passed = true;
                continue;
            }
            if (!passed) {
                continue;
            }
            if (stage.Auto_Advance__c && !stage.Is_Terminal__c && templatesFor(stage.Stage_Value__c, format).isEmpty()) {
                continue;
            }
            return stage.Stage_Value__c;
        }
        return null;
    }

    /**
     * @param stageValue Stage being entered.
     * @param format Idea format.
     * @return Active templates for that stage that apply to the format.
     */
    public static List<Content_Task_Template__mdt> templatesFor(String stageValue, String format) {
        List<Content_Task_Template__mdt> matches = new List<Content_Task_Template__mdt>();
        for (Content_Task_Template__mdt template : templates()) {
            if (template.Content_Stage__r.Stage_Value__c != stageValue) {
                continue;
            }
            if (appliesTo(template.Applies_To_Format__c, format)) {
                matches.add(template);
            }
        }
        return matches;
    }

    private static List<Content_Task_Template__mdt> templates() {
        if (cachedTemplates == null) {
            cachedTemplates = [
                SELECT
                    DeveloperName, Task_Name__c, Applies_To_Format__c, To_Do_Sub_Type__c, Default_Priority__c,
                    Due_Offset_Days__c, Sort_Order__c, Content_Stage__r.Stage_Value__c
                FROM Content_Task_Template__mdt
                WHERE Is_Active__c = TRUE
                ORDER BY Sort_Order__c ASC
            ];
        }
        return cachedTemplates;
    }

    private static Boolean appliesTo(String formats, String format) {
        if (String.isBlank(formats)) {
            return true;
        }
        if (String.isBlank(format)) {
            return false;
        }
        for (String value : formats.split(';')) {
            if (value.trim() == format) {
                return true;
            }
        }
        return false;
    }
}