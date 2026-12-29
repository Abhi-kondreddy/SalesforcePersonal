import { LightningElement } from 'lwc';
import { RefreshEvent, registerRefreshHandler, unregisterRefreshHandler } from 'lightning/refresh';
import getPipeline from '@salesforce/apex/ContentIdeaController.getPipeline';
import moveStage from '@salesforce/apex/ContentIdeaController.moveStage';
import setPriority from '@salesforce/apex/ContentIdeaController.setPriority';

export default class ContentPipelineBoard extends LightningElement {
    pipeline;
    includeClosed = false;
    showQuickAdd = false;
    selectedStage;
    errorMessage;
    isLoading = true;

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
        this.errorMessage = undefined;
        try {
            this.pipeline = await getPipeline({ includeClosed: this.includeClosed });
            const values = this.pipeline.columns.map((column) => column.value);
            if (!this.selectedStage || !values.includes(this.selectedStage)) {
                const firstWithIdeas = this.pipeline.columns.find((column) => column.count > 0);
                this.selectedStage = (firstWithIdeas || this.pipeline.columns[0])?.value;
            }
        } catch (error) {
            this.errorMessage = message(error, 'Unable to load the pipeline.');
        } finally {
            this.isLoading = false;
        }
    }

    get columns() {
        const columns = this.pipeline?.columns || [];
        return columns.map((column, index) => {
            const next = columns[index + 1];
            return {
                ...column,
                tabLabel: `${column.label} (${column.count})`,
                isEmpty: column.ideas.length === 0,
                ideas: column.ideas.map((idea) => {
                    const total = idea.openTasks + idea.completedTasks;
                    const actions = [];
                    if (!idea.isTerminal) {
                        actions.push(
                            idea.isPriority
                                ? { label: 'Remove priority', value: 'unpriority', iconName: 'utility:dash' }
                                : { label: 'Make priority', value: 'priority', iconName: 'utility:priority' }
                        );
                        if (next) {
                            actions.push({ label: `Move to ${next.label}`, value: `stage:${next.value}`, iconName: 'utility:forward' });
                        }
                    }
                    return {
                        ...idea,
                        url: `/lightning/r/Content_Idea__c/${idea.recordId}/view`,
                        actions,
                        daysLabel: `${idea.daysInStage}d in stage`,
                        hasTasks: total > 0,
                        taskLabel: `${idea.completedTasks} of ${total} tasks done`,
                        taskPercent: total === 0 ? 0 : Math.round((idea.completedTasks / total) * 100)
                    };
                })
            };
        });
    }

    get cardTitle() {
        const total = (this.pipeline?.columns || []).reduce((sum, column) => sum + column.count, 0);
        return `Content pipeline · ${total} ideas`;
    }

    get closedLabel() {
        return this.includeClosed ? 'Hide archived' : 'Show archived';
    }

    handleSelectStage(event) {
        this.selectedStage = event.target.value;
    }

    toggleQuickAdd() {
        this.showQuickAdd = !this.showQuickAdd;
    }

    async handleIdeaSaved() {
        this.showQuickAdd = false;
        await this.load();
    }

    async toggleClosed() {
        this.includeClosed = !this.includeClosed;
        await this.load();
    }

    async handleTileAction(event) {
        const ideaId = event.currentTarget.dataset.id;
        const action = event.detail.action.value;
        if (action.startsWith('stage:')) {
            await this.run(() => moveStage({ ideaId, stage: action.substring(6) }), 'Unable to move the idea.');
        } else {
            await this.run(() => setPriority({ ideaId, isPriority: action === 'priority' }), 'Unable to change priority.');
        }
    }

    async run(action, fallback) {
        this.errorMessage = undefined;
        try {
            await action();
            await this.load();
            this.dispatchEvent(new RefreshEvent());
        } catch (error) {
            this.errorMessage = message(error, fallback);
        }
    }
}

function message(error, fallback) {
    return error?.body?.message || error?.message || fallback;
}