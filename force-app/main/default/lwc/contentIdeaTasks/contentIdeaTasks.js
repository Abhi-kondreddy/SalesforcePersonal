import { LightningElement, api } from 'lwc';
import { RefreshEvent, registerRefreshHandler, unregisterRefreshHandler } from 'lightning/refresh';
import { notifyRecordUpdateAvailable } from 'lightning/uiRecordApi';
import getIdeaDetail from '@salesforce/apex/ContentIdeaController.getIdeaDetail';
import createTask from '@salesforce/apex/ContentIdeaController.createTask';
import moveStage from '@salesforce/apex/ContentIdeaController.moveStage';
import setPriority from '@salesforce/apex/ContentIdeaController.setPriority';

const SUBTYPES = ['Script', 'Shoot', 'Edit', 'Thumbnail', 'Upload', 'Promote'];
const LEVELS = ['High', 'Medium', 'Low'];

const TASK_COLUMNS = [
    { label: 'Task', fieldName: 'url', type: 'url', typeAttributes: { label: { fieldName: 'name' }, target: '_self' } },
    { label: 'Status', fieldName: 'status', initialWidth: 120 },
    { label: 'Kind', fieldName: 'subType', initialWidth: 110 },
    { label: 'Due', fieldName: 'dueDate', type: 'date-local', initialWidth: 120 },
    { label: 'Level', fieldName: 'priorityLevel', initialWidth: 90 }
];

const POST_COLUMNS = [
    { label: 'Post', fieldName: 'url', type: 'url', typeAttributes: { label: { fieldName: 'title' }, target: '_self' } },
    { label: 'Platform', fieldName: 'platform', initialWidth: 110 },
    { label: 'Status', fieldName: 'availability', initialWidth: 100 },
    { label: 'Views', fieldName: 'views', type: 'number', initialWidth: 110 }
];

export default class ContentIdeaTasks extends LightningElement {
    @api recordId;
    detail;
    errorMessage;
    isLoading = true;
    showForm = false;
    isSaving = false;
    taskColumns = TASK_COLUMNS;
    postColumns = POST_COLUMNS;

    taskName = '';
    taskDescription = '';
    subType = '';
    priorityLevel = 'Medium';
    dueDate = '';
    moveToPriority = false;

    connectedCallback() {
        this.refreshHandlerId = registerRefreshHandler(this, this.reloadFromPage);
        this.load();
    }

    disconnectedCallback() {
        unregisterRefreshHandler(this.refreshHandlerId);
    }

    reloadFromPage() {
        return this.load();
    }

    async load() {
        this.isLoading = true;
        try {
            this.detail = await getIdeaDetail({ ideaId: this.recordId });
        } catch (error) {
            this.errorMessage = message(error, 'Unable to load the idea.');
        } finally {
            this.isLoading = false;
        }
    }

    get idea() {
        return this.detail?.idea;
    }

    get isPriority() {
        return this.idea?.isPriority === true;
    }

    get stageOptions() {
        return this.detail?.stageOptions || [];
    }

    get progressLabel() {
        return `${this.detail?.completedCount || 0} of ${this.detail?.totalCount || 0} tasks done`;
    }

    get progressPercent() {
        const total = this.detail?.totalCount || 0;
        return total === 0 ? 0 : Math.round(((this.detail?.completedCount || 0) / total) * 100);
    }

    get timeLabel() {
        const minutes = Number(this.detail?.totalMinutes || 0);
        if (!minutes) {
            return '';
        }
        const hours = Math.floor(minutes / 60);
        const rest = Math.round(minutes % 60);
        return hours ? `${hours}h ${rest}m logged` : `${rest}m logged`;
    }

    get tasks() {
        return (this.detail?.tasks || []).map((task) => ({ ...task, url: `/lightning/r/To_Do__c/${task.recordId}/view` }));
    }

    get hasTasks() {
        return this.tasks.length > 0;
    }

    get posts() {
        return (this.detail?.posts || []).map((post) => ({ ...post, url: `/lightning/r/Posted_Content__c/${post.recordId}/view` }));
    }

    get hasPosts() {
        return this.posts.length > 0;
    }

    get subTypeOptions() {
        return SUBTYPES.map((value) => ({ label: value, value }));
    }

    get levelOptions() {
        return LEVELS.map((value) => ({ label: value, value }));
    }

    toggleForm() {
        this.showForm = !this.showForm;
        this.errorMessage = undefined;
    }

    handleTaskName(event) {
        this.taskName = event.target.value;
    }

    handleTaskDescription(event) {
        this.taskDescription = event.target.value;
    }

    handleSubType(event) {
        this.subType = event.detail.value;
    }

    handleLevel(event) {
        this.priorityLevel = event.detail.value;
    }

    handleDueDate(event) {
        this.dueDate = event.target.value;
    }

    handleMoveToPriority(event) {
        this.moveToPriority = event.target.checked;
    }

    async handleCreateTask() {
        this.errorMessage = undefined;
        if (!this.taskName || !this.taskName.trim()) {
            this.errorMessage = 'Add a task title.';
            return;
        }
        this.isSaving = true;
        try {
            await createTask({
                input: {
                    ideaId: this.recordId,
                    name: this.taskName.trim(),
                    description: this.taskDescription,
                    subType: this.subType,
                    priorityLevel: this.priorityLevel,
                    dueDate: this.dueDate || null,
                    moveToPriority: this.moveToPriority
                }
            });
            this.taskName = '';
            this.taskDescription = '';
            this.subType = '';
            this.dueDate = '';
            this.moveToPriority = false;
            this.showForm = false;
            await this.refresh();
        } catch (error) {
            this.errorMessage = message(error, 'Unable to add the task.');
        } finally {
            this.isSaving = false;
        }
    }

    async handleStage(event) {
        const stage = event.detail.value;
        if (stage === this.idea?.stage) {
            return;
        }
        await this.run(() => moveStage({ ideaId: this.recordId, stage }), 'Unable to move the idea.');
    }

    async handlePriority(event) {
        await this.run(() => setPriority({ ideaId: this.recordId, isPriority: event.target.checked }), 'Unable to change priority.');
    }

    async run(action, fallback) {
        this.errorMessage = undefined;
        try {
            await action();
            await this.refresh();
        } catch (error) {
            this.errorMessage = message(error, fallback);
        }
    }

    async refresh() {
        await this.load();
        await notifyRecordUpdateAvailable([{ recordId: this.recordId }]);
        this.dispatchEvent(new RefreshEvent());
    }
}

function message(error, fallback) {
    return error?.body?.message || error?.message || fallback;
}