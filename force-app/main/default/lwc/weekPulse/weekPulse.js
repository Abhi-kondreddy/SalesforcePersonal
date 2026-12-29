import { LightningElement, wire } from 'lwc';
import { NavigationMixin } from 'lightning/navigation';
import { refreshApex } from '@salesforce/apex';
import { registerRefreshHandler, unregisterRefreshHandler } from 'lightning/refresh';
import CURRENCY from '@salesforce/i18n/currency';
import getCurrentWeek from '@salesforce/apex/WeeklySnapshotController.getCurrentWeek';

const AREAS = [
    { key: 'expense', label: 'Money', field: 'Expense_Score__c' },
    { key: 'fitness', label: 'Fitness', field: 'Fitness_Score__c' },
    { key: 'content', label: 'Content', field: 'Content_Score__c' },
    { key: 'todo', label: 'To-dos', field: 'ToDo_Score__c' }
];

function localTodayIso() {
    const now = new Date();
    const pad = (value) => String(value).padStart(2, '0');
    return `${now.getFullYear()}-${pad(now.getMonth() + 1)}-${pad(now.getDate())}`;
}

export default class WeekPulse extends NavigationMixin(LightningElement) {
    todayIso = localTodayIso();
    view;
    errorMessage;
    wiredResult;

    currencyCode = CURRENCY;

    connectedCallback() {
        this.refreshHandlerId = registerRefreshHandler(this, this.handleRefresh);
    }

    disconnectedCallback() {
        unregisterRefreshHandler(this.refreshHandlerId);
    }

    @wire(getCurrentWeek, { clientDate: '$todayIso' })
    wiredWeek(result) {
        this.wiredResult = result;
        if (result.data) {
            this.view = result.data;
            this.errorMessage = undefined;
        } else if (result.error) {
            this.view = undefined;
            this.errorMessage = result.error?.body?.message || 'Unable to score this week.';
        }
    }

    get overallLabel() {
        const score = this.view?.current?.Overall_Score__c;
        return score === null || score === undefined ? '—' : `${score}`;
    }

    get comparisonLabel() {
        const now = this.view?.current?.Overall_Score__c;
        const last = this.view?.lastWeekScore;
        if (last === null || last === undefined) {
            return 'No snapshot for last week yet.';
        }
        if (now === null || now === undefined) {
            return `Last week scored ${last}.`;
        }
        const diff = Math.round(now - last);
        if (diff === 0) {
            return `Level with last week (${last}).`;
        }
        return `${diff > 0 ? '+' : ''}${diff} vs last week (${last}).`;
    }

    get daysLeftLabel() {
        const days = this.view?.daysLeft;
        if (days === null || days === undefined) {
            return '';
        }
        return days === 0 ? 'Last day of the week.' : `${days} day${days === 1 ? '' : 's'} left in the week.`;
    }

    get areas() {
        const current = this.view?.current || {};
        return AREAS.map((area) => {
            const value = current[area.field];
            const has = value !== null && value !== undefined;
            return {
                key: area.key,
                label: area.label,
                value: has ? Math.max(0, Math.min(100, value)) : 0,
                display: has ? `${Math.round(value)}` : '—'
            };
        });
    }

    get showReviewPrompt() {
        return Boolean(this.view?.lastWeekId) && !this.view?.lastWeekReflected;
    }

    handleOpenLastWeek() {
        this[NavigationMixin.Navigate]({
            type: 'standard__recordPage',
            attributes: { recordId: this.view.lastWeekId, objectApiName: 'Weekly_Snapshot__c', actionName: 'view' }
        });
    }

    get money() {
        const current = this.view?.current;
        if (!current) {
            return null;
        }
        const overdue = current.Bills_Overdue__c || 0;
        return {
            income: current.Income_Received__c || 0,
            spent: current.Total_Spent__c || 0,
            net: current.Net_Saved__c || 0,
            dueNext: current.Bills_Due_Next_Week__c || 0,
            overdueLabel: overdue === 0 ? 'No bills overdue' : `${overdue} bill${overdue === 1 ? '' : 's'} overdue`,
            overdueClass: overdue === 0 ? 'slds-text-body_small' : 'slds-text-body_small slds-text-color_error'
        };
    }

    handleRefresh() {
        const today = localTodayIso();
        if (today !== this.todayIso) {
            this.todayIso = today;
            return Promise.resolve();
        }
        return this.wiredResult ? refreshApex(this.wiredResult) : Promise.resolve();
    }
}