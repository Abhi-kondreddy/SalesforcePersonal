import { LightningElement, api, wire } from 'lwc';
import { refreshApex } from '@salesforce/apex';
import { registerRefreshHandler, unregisterRefreshHandler } from 'lightning/refresh';
import getGoalMilestones from '@salesforce/apex/FitnessTrackerController.getGoalMilestones';

export default class FitnessGoalMilestones extends LightningElement {
    @api recordId;
    board;

    connectedCallback() {
        this.refreshHandlerId = registerRefreshHandler(this, this.reloadFromPage);
    }

    disconnectedCallback() {
        unregisterRefreshHandler(this.refreshHandlerId);
    }

    reloadFromPage() {
        return this.wiredResult ? refreshApex(this.wiredResult) : Promise.resolve();
    }

    @wire(getGoalMilestones, { goalId: '$recordId' })
    wiredBoard(result) {
        this.wiredResult = result;
        const { data } = result;
        if (data) {
            this.board = {
                ...data,
                milestones: (data.milestones || []).map((step) => ({
                    ...step,
                    stepClass: `step step-${(step.Status__c || 'upcoming').toLowerCase()}`,
                    badgeClass: `badge badge-${(step.Status__c || 'upcoming').toLowerCase()}`
                }))
            };
        }
    }

    get headline() {
        return this.board?.headline || 'Six checkpoints will appear with your goal.';
    }

    get milestones() {
        return this.board?.milestones || [];
    }

    get hasMilestones() {
        return this.milestones.length > 0;
    }

    get progressStyle() {
        const total = this.board?.totalCount || 0;
        const achieved = this.board?.achievedCount || 0;
        const percent = total === 0 ? 0 : Math.round((achieved / total) * 100);
        return `width: ${percent}%;`;
    }
}