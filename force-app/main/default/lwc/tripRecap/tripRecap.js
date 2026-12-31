import { LightningElement, api, wire } from 'lwc';
import { refreshApex } from '@salesforce/apex';
import { registerRefreshHandler, unregisterRefreshHandler } from 'lightning/refresh';
import CURRENCY from '@salesforce/i18n/currency';
import getRecap from '@salesforce/apex/TripRecapController.getRecap';

const EXPENSE_COLUMNS = [
    { label: 'Merchant', fieldName: 'Merchant__c' },
    { label: 'Type', fieldName: 'Spend_Type__c' },
    { label: 'Date', fieldName: 'Expense_Date__c', type: 'date-local' },
    { label: 'Amount', fieldName: 'Amount__c', type: 'currency', cellAttributes: { alignment: 'left' } }
];

function percent(done, total) {
    return total > 0 ? Math.round((done / total) * 100) : 0;
}

export default class TripRecap extends LightningElement {
    @api recordId;
    currencyCode = CURRENCY;
    expenseColumns = EXPENSE_COLUMNS;
    recap;
    errorMessage;
    wiredRecap;

    connectedCallback() {
        this.refreshHandlerId = registerRefreshHandler(this, this.reloadFromPage);
    }

    disconnectedCallback() {
        unregisterRefreshHandler(this.refreshHandlerId);
    }

    reloadFromPage() {
        return this.wiredRecap ? refreshApex(this.wiredRecap) : Promise.resolve();
    }

    @wire(getRecap, { tripId: '$recordId' })
    handleRecap(result) {
        this.wiredRecap = result;
        if (result.data) {
            this.recap = result.data;
            this.errorMessage = undefined;
        } else if (result.error) {
            this.recap = undefined;
            this.errorMessage = result.error?.body?.message || 'Unable to load the recap.';
        }
    }

    get underBudget() {
        return this.recap.variance >= 0;
    }

    get varianceAbs() {
        return Math.abs(this.recap.variance || 0);
    }

    get varianceLabel() {
        return this.underBudget ? 'Under budget by' : 'Over budget by';
    }

    get budgetBadge() {
        if (!this.recap.totalBudget) {
            return 'No budget set';
        }
        return `${this.recap.budgetUsedPercent}% of budget used`;
    }

    get budgetBadgeClass() {
        if (!this.recap.totalBudget) {
            return '';
        }
        return this.underBudget ? 'slds-theme_success' : 'slds-theme_error';
    }

    get progressRows() {
        const r = this.recap;
        return [
            { key: 'places', label: 'Places visited', display: `${r.placesVisited} of ${r.placesPlanned}`, value: percent(r.placesVisited, r.placesPlanned) },
            { key: 'media', label: 'Media captured', display: `${r.mediaDone} of ${r.mediaPlanned}`, value: percent(r.mediaDone, r.mediaPlanned) },
            { key: 'todos', label: 'To-dos done', display: `${r.todosDone} of ${r.todosTotal}`, value: percent(r.todosDone, r.todosTotal) }
        ];
    }

    get hasSpendTypes() {
        return this.recap.bySpendType?.length > 0;
    }

    get spendRows() {
        return (this.recap.bySpendType || []).map((row) => ({ ...row, key: row.label || 'none', label: row.label || 'Untyped' }));
    }

    get hasTopExpenses() {
        return this.recap.topExpenses?.length > 0;
    }

    get inProgress() {
        return !this.recap.isOver;
    }

    handleRefresh() {
        refreshApex(this.wiredRecap);
    }
}