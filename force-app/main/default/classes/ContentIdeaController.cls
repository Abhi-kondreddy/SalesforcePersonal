/**
 * Entry point for the content pipeline board, the idea record page, and the Create Task button.
 */
public with sharing class ContentIdeaController {
    private static final Integer POSTED_WINDOW_DAYS = 30;

    /**
     * @param includeClosed Show Archived and Dropped columns and every posted idea.
     * @return Columns in stage order with their idea cards.
     */
    @AuraEnabled
    public static Pipeline getPipeline(Boolean includeClosed) {
        try {
            Boolean showClosed = includeClosed == true;
            Pipeline pipeline = new Pipeline();
            Map<String, StageColumn> columns = new Map<String, StageColumn>();
            for (Content_Stage__mdt stage : ContentStageConfig.stages()) {
                if (stage.Is_Terminal__c && stage.Stage_Value__c != 'Posted' && !showClosed) {
                    continue;
                }
                StageColumn column = new StageColumn();
                column.value = stage.Stage_Value__c;
                column.label = stage.MasterLabel;
                column.isPriorityStage = stage.Is_Priority_Stage__c;
                column.isTerminal = stage.Is_Terminal__c;
                columns.put(column.value, column);
                pipeline.columns.add(column);
            }
            Date postedSince = showClosed ? Date.newInstance(1900, 1, 1) : Date.today().addDays(-POSTED_WINDOW_DAYS);
            Set<String> stageValues = columns.keySet();
            for (Content_Idea__c idea : [
                SELECT
                    Id, Name, Stage__c, Format__c, Hook__c, Is_Priority__c, Priority_Level__c, Days_In_Stage__c,
                    Open_Tasks__c, Completed_Tasks__c, Target_Publish_Date__c, Stage_Changed_Date__c
                FROM Content_Idea__c
                WHERE Stage__c IN :stageValues
                    AND (Stage__c != 'Posted' OR Stage_Changed_Date__c = NULL OR Stage_Changed_Date__c >= :postedSince)
                WITH SYSTEM_MODE
                ORDER BY Is_Priority__c DESC, Target_Publish_Date__c ASC NULLS LAST, LastModifiedDate DESC
                LIMIT 500
            ]) {
                if (!showClosed && idea.Stage__c == 'Posted' && idea.Stage_Changed_Date__c != null && idea.Stage_Changed_Date__c < postedSince) {
                    continue;
                }
                StageColumn column = columns.get(idea.Stage__c);
                column.ideas.add(toCard(idea));
                column.count = column.ideas.size();
            }
            for (Content_Stage__mdt stage : ContentStageConfig.stages()) {
                pipeline.stageOptions.add(new Option(stage.MasterLabel, stage.Stage_Value__c));
            }
            return pipeline;
        } catch (Exception ex) {
            throw handled('Unable to load the pipeline: ' + messageFor(ex));
        }
    }

    /**
     * @param name Working title.
     * @param format Format__c value. Optional.
     * @param hook Opening hook. Optional.
     * @return Id of the new idea.
     */
    @AuraEnabled
    public static Id quickAddIdea(String name, String format, String hook) {
        try {
            if (String.isBlank(name)) {
                throw handled('Add a title for the idea.');
            }
            Content_Idea__c idea = new Content_Idea__c(
                Name = name.trim().left(80),
                Format__c = String.isBlank(format) ? null : format,
                Hook__c = String.isBlank(hook) ? null : hook.trim().left(255),
                Stage__c = 'Idea',
                Source__c = 'Own'
            );
            Database.insert(idea, AccessLevel.SYSTEM_MODE);
            return idea.Id;
        } catch (AuraHandledException ex) {
            throw ex;
        } catch (Exception ex) {
            throw handled('Unable to add the idea: ' + messageFor(ex));
        }
    }

    /**
     * @param ideaId Idea to move.
     * @param stage Target Stage__c value.
     */
    @AuraEnabled
    public static void moveStage(Id ideaId, String stage) {
        try {
            requireIdea(ideaId);
            if (!ContentStageConfig.isValidStage(stage)) {
                throw handled('Choose a valid stage.');
            }
            Database.update(new Content_Idea__c(Id = ideaId, Stage__c = stage), AccessLevel.SYSTEM_MODE);
        } catch (AuraHandledException ex) {
            throw ex;
        } catch (Exception ex) {
            throw handled('Unable to move the idea: ' + messageFor(ex));
        }
    }

    /**
     * @param ideaId Idea to change.
     * @param isPriority True moves the idea into the priority stage and creates its tasks.
     */
    @AuraEnabled
    public static void setPriority(Id ideaId, Boolean isPriority) {
        try {
            Content_Idea__c idea = requireIdea(ideaId);
            if (isPriority == true && ContentStageConfig.isTerminal(idea.Stage__c)) {
                throw handled('Posted, archived, or dropped ideas cannot become a priority.');
            }
            Database.update(new Content_Idea__c(Id = ideaId, Is_Priority__c = isPriority == true), AccessLevel.SYSTEM_MODE);
        } catch (AuraHandledException ex) {
            throw ex;
        } catch (Exception ex) {
            throw handled('Unable to change the priority: ' + messageFor(ex));
        }
    }

    /**
     * @param ideaId Idea record Id.
     * @return Idea summary, its stages, tasks, and posted versions.
     */
    @AuraEnabled
    public static IdeaDetail getIdeaDetail(Id ideaId) {
        try {
            Content_Idea__c idea = requireIdea(ideaId);
            IdeaDetail detail = new IdeaDetail();
            detail.idea = toCard(idea);
            detail.totalMinutes = idea.Total_Time_Spent_Minutes__c == null ? 0 : idea.Total_Time_Spent_Minutes__c;
            for (Content_Stage__mdt stage : ContentStageConfig.stages()) {
                detail.stageOptions.add(new Option(stage.MasterLabel, stage.Stage_Value__c));
            }
            for (To_Do__c row : [
                SELECT Id, Name, Status__c, Sub_Type__c, Due_Date__c, Priority_Level__c, Is_Priority__c, Content_Stage__c, Source__c
                FROM To_Do__c
                WHERE Content_Idea__c = :ideaId AND Source__c != :ToDoConstants.SOURCE_CONTENT_COMMENT
                WITH SYSTEM_MODE
                ORDER BY Due_Date__c ASC NULLS LAST, CreatedDate ASC
                LIMIT 200
            ]) {
                TaskRow task = new TaskRow();
                task.recordId = row.Id;
                task.name = row.Name;
                task.status = row.Status__c;
                task.subType = row.Sub_Type__c;
                task.dueDate = row.Due_Date__c;
                task.priorityLevel = row.Priority_Level__c;
                task.stage = row.Content_Stage__c;
                task.isClosed = ToDoConstants.CLOSED_STATUSES.contains(row.Status__c);
                task.isCompleted = row.Status__c == ToDoConstants.STATUS_COMPLETED;
                detail.tasks.add(task);
                if (task.isCompleted) {
                    detail.completedCount++;
                }
                if (row.Status__c != ToDoConstants.STATUS_CANCELLED) {
                    detail.totalCount++;
                }
            }
            for (Posted_Content__c post : [
                SELECT Id, Name, Title__c, Post_Url__c, Platform__c, Availability__c, Views__c, Published_At__c
                FROM Posted_Content__c
                WHERE Content_Idea__c = :ideaId
                WITH SYSTEM_MODE
                ORDER BY Published_At__c DESC
                LIMIT 20
            ]) {
                detail.posts.add(PostedContentController.toRow(post));
            }
            return detail;
        } catch (AuraHandledException ex) {
            throw ex;
        } catch (Exception ex) {
            throw handled('Unable to load the idea: ' + messageFor(ex));
        }
    }

    /**
     * The Create Task button. The new to-do joins the priority list straight away when the idea is a priority.
     *
     * @param input Task values.
     * @return Id of the new to-do.
     */
    @AuraEnabled
    public static Id createTask(ContentTaskInput input) {
        try {
            if (input == null || input.ideaId == null || String.isBlank(input.name)) {
                throw handled('Add a task title.');
            }
            Content_Idea__c idea = requireIdea(input.ideaId);
            To_Do__c row = new To_Do__c(
                Name = input.name.trim().left(80),
                Description__c = input.description,
                Type__c = ToDoConstants.TYPE_CONTENT,
                Sub_Type__c = String.isBlank(input.subType) ? null : input.subType,
                Source__c = ToDoConstants.SOURCE_MANUAL,
                Status__c = ToDoConstants.STATUS_NEW,
                Due_Date__c = input.dueDate,
                Priority_Level__c = String.isBlank(input.priorityLevel) ? null : input.priorityLevel,
                Content_Idea__c = idea.Id
            );
            if (idea.Is_Priority__c == true || input.moveToPriority == true) {
                ToDoController.applyPriority(row, Date.today());
            }
            Database.insert(row, AccessLevel.SYSTEM_MODE);
            return row.Id;
        } catch (AuraHandledException ex) {
            throw ex;
        } catch (Exception ex) {
            throw handled('Unable to add the task: ' + messageFor(ex));
        }
    }

    /**
     * @param commentId Comment to turn into a new idea.
     * @return Id of the new idea.
     */
    @AuraEnabled
    public static Id convertCommentToIdea(Id commentId) {
        try {
            List<Content_Comment__c> comments = [
                SELECT Id, Comment_Text__c, Author_Name__c, Converted_To_Idea__c, Status__c, Posted_Content__r.Social_Account__c
                FROM Content_Comment__c
                WHERE Id = :commentId
                WITH SYSTEM_MODE
                LIMIT 1
            ];
            if (comments.isEmpty()) {
                throw handled('That comment could not be found.');
            }
            Content_Comment__c comment = comments[0];
            String text = String.isBlank(comment.Comment_Text__c) ? 'Idea from a comment' : comment.Comment_Text__c.normalizeSpace();
            Content_Idea__c idea = new Content_Idea__c(
                Name = text.left(80),
                Concept__c = 'Suggested by ' + (String.isBlank(comment.Author_Name__c) ? 'a viewer' : comment.Author_Name__c) + ':\n' + comment.Comment_Text__c,
                Stage__c = 'Idea',
                Source__c = 'Comment',
                Source_Comment__c = comment.Id
            );
            Database.insert(idea, AccessLevel.SYSTEM_MODE);
            Content_Comment__c commentUpdate = new Content_Comment__c(Id = comment.Id, Converted_To_Idea__c = true);
            if (comment.Status__c == 'New') {
                commentUpdate.Status__c = 'Reviewed';
            }
            Database.update(commentUpdate, AccessLevel.SYSTEM_MODE);
            CommentTriageService.refreshReplyToDos(new Set<Id>{ comment.Posted_Content__r.Social_Account__c });
            return idea.Id;
        } catch (AuraHandledException ex) {
            throw ex;
        } catch (Exception ex) {
            throw handled('Unable to create the idea: ' + messageFor(ex));
        }
    }

    private static Content_Idea__c requireIdea(Id ideaId) {
        if (ideaId == null) {
            throw handled('Choose an idea.');
        }
        List<Content_Idea__c> rows = [
            SELECT
                Id, Name, Stage__c, Format__c, Hook__c, Is_Priority__c, Priority_Level__c, Days_In_Stage__c,
                Open_Tasks__c, Completed_Tasks__c, Target_Publish_Date__c, Stage_Changed_Date__c, Total_Time_Spent_Minutes__c
            FROM Content_Idea__c
            WHERE Id = :ideaId
            WITH SYSTEM_MODE
            LIMIT 1
        ];
        if (rows.isEmpty()) {
            throw handled('That idea could not be found.');
        }
        return rows[0];
    }

    private static IdeaCard toCard(Content_Idea__c idea) {
        IdeaCard card = new IdeaCard();
        card.recordId = idea.Id;
        card.name = idea.Name;
        card.stage = idea.Stage__c;
        card.format = idea.Format__c;
        card.hook = idea.Hook__c;
        card.isPriority = idea.Is_Priority__c == true;
        card.priorityLevel = idea.Priority_Level__c;
        card.daysInStage = idea.Days_In_Stage__c == null ? 0 : idea.Days_In_Stage__c.intValue();
        card.openTasks = idea.Open_Tasks__c == null ? 0 : idea.Open_Tasks__c.intValue();
        card.completedTasks = idea.Completed_Tasks__c == null ? 0 : idea.Completed_Tasks__c.intValue();
        card.targetPublishDate = idea.Target_Publish_Date__c;
        card.isTerminal = ContentStageConfig.isTerminal(idea.Stage__c);
        return card;
    }

    private static String messageFor(Exception ex) {
        if (ex instanceof DmlException && ((DmlException) ex).getNumDml() > 0) {
            return ((DmlException) ex).getDmlMessage(0);
        }
        return ex.getMessage();
    }

    private static AuraHandledException handled(String message) {
        AuraHandledException error = new AuraHandledException(message);
        error.setMessage(message);
        return error;
    }

    public class Pipeline {
        @AuraEnabled public List<StageColumn> columns = new List<StageColumn>();
        @AuraEnabled public List<Option> stageOptions = new List<Option>();
    }

    public class StageColumn {
        @AuraEnabled public String value;
        @AuraEnabled public String label;
        @AuraEnabled public Boolean isPriorityStage;
        @AuraEnabled public Boolean isTerminal;
        @AuraEnabled public Integer count = 0;
        @AuraEnabled public List<IdeaCard> ideas = new List<IdeaCard>();
    }

    public class IdeaCard {
        @AuraEnabled public Id recordId;
        @AuraEnabled public String name;
        @AuraEnabled public String stage;
        @AuraEnabled public String format;
        @AuraEnabled public String hook;
        @AuraEnabled public Boolean isPriority;
        @AuraEnabled public String priorityLevel;
        @AuraEnabled public Integer daysInStage;
        @AuraEnabled public Integer openTasks;
        @AuraEnabled public Integer completedTasks;
        @AuraEnabled public Date targetPublishDate;
        @AuraEnabled public Boolean isTerminal;
    }

    public class IdeaDetail {
        @AuraEnabled public IdeaCard idea;
        @AuraEnabled public Decimal totalMinutes = 0;
        @AuraEnabled public Integer completedCount = 0;
        @AuraEnabled public Integer totalCount = 0;
        @AuraEnabled public List<Option> stageOptions = new List<Option>();
        @AuraEnabled public List<TaskRow> tasks = new List<TaskRow>();
        @AuraEnabled public List<PostedContentController.PostRow> posts = new List<PostedContentController.PostRow>();
    }

    public class TaskRow {
        @AuraEnabled public Id recordId;
        @AuraEnabled public String name;
        @AuraEnabled public String status;
        @AuraEnabled public String subType;
        @AuraEnabled public Date dueDate;
        @AuraEnabled public String priorityLevel;
        @AuraEnabled public String stage;
        @AuraEnabled public Boolean isClosed;
        @AuraEnabled public Boolean isCompleted;
    }

    public class Option {
        @AuraEnabled public String label;
        @AuraEnabled public String value;

        public Option(String label, String value) {
            this.label = label;
            this.value = value;
        }
    }

    public class ContentTaskInput {
        @AuraEnabled public Id ideaId;
        @AuraEnabled public String name;
        @AuraEnabled public String description;
        @AuraEnabled public String subType;
        @AuraEnabled public String priorityLevel;
        @AuraEnabled public Date dueDate;
        @AuraEnabled public Boolean moveToPriority;
    }
}