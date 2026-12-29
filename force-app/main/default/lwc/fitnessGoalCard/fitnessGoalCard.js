import { LightningElement, api, wire } from 'lwc';
import { refreshApex } from '@salesforce/apex';
import { registerRefreshHandler, unregisterRefreshHandler } from 'lightning/refresh';
import getGoalCardSummary from '@salesforce/apex/FitnessTrackerController.getGoalCardSummary';

export default class FitnessGoalCard extends LightningElement {
    @api recordId;
    goal;

    connectedCallback() {
        this.refreshHandlerId = registerRefreshHandler(this, this.reloadFromPage);
    }

    disconnectedCallback() {
        unregisterRefreshHandler(this.refreshHandlerId);
    }

    reloadFromPage() {
        return this.wiredResult ? refreshApex(this.wiredResult) : Promise.resolve();
    }

    @wire(getGoalCardSummary, { goalId: '$recordId' })
    wiredGoal(result) {
        this.wiredResult = result;
        const { data } = result;
        if (data) {
            this.goal = data;
        }
    }

    get unit() { return this.goal?.Weight_Unit__c || 'kg'; }
    get currentWeight() { return this.goal?.Current_Weight__c ?? this.goal?.Start_Weight__c ?? '-'; }
    get progressPercent() { return Math.round(this.goal?.Goal_Progress_Percent__c || 0); }
    get progressStyle() { return `width: ${Math.min(100, Math.max(0, this.progressPercent))}%;`; }
}