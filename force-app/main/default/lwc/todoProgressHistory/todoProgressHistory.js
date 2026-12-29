import { LightningElement, api } from 'lwc';
import { registerRefreshHandler, unregisterRefreshHandler } from 'lightning/refresh';
import getProgressHistory from '@salesforce/apex/ToDoController.getProgressHistory';

export default class TodoProgressHistory extends LightningElement {
    @api recordId;
    entries = [];
    errorMessage;
    isLoading = false;

    connectedCallback() {
        this.refreshHandlerId = registerRefreshHandler(this, this.load);
        this.load();
    }

    disconnectedCallback() {
        unregisterRefreshHandler(this.refreshHandlerId);
    }

    async load() {
        if (!this.recordId) {
            return;
        }
        this.isLoading = true;
        this.errorMessage = undefined;
        try {
            const rows = await getProgressHistory({ todoId: this.recordId });
            this.entries = (rows || []).map((entry) => {
                const statusLabel = entry.Status__c || entry.Entry_Type__c;
                const isBad = entry.Entry_Type__c === 'Auto Abandoned' || entry.Status__c === 'Missed';
                return {
                    id: entry.Id,
                    date: entry.Progress_Date__c,
                    statusLabel,
                    reason: entry.Reason__c,
                    percent:
                        entry.Progress_Percent__c === null || entry.Progress_Percent__c === undefined
                            ? ''
                            : `${entry.Progress_Percent__c}%`,
                    details: entry.Details__c,
                    minutes: entry.Time_Spent_Minutes__c ? `${entry.Time_Spent_Minutes__c} min` : '',
                    badgeClass: isBad ? 'badge badge-bad' : 'badge badge-good'
                };
            });
        } catch (error) {
            this.errorMessage = error?.body?.message || error?.message || 'Unable to load progress.';
        } finally {
            this.isLoading = false;
        }
    }

    get isEmpty() {
        return !this.isLoading && this.entries.length === 0;
    }
}