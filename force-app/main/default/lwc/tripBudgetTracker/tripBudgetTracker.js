import { LightningElement, api, wire } from 'lwc';
import { refreshApex } from '@salesforce/apex';
import { RefreshEvent, registerRefreshHandler, unregisterRefreshHandler } from 'lightning/refresh';
import { ShowToastEvent } from 'lightning/platformShowToastEvent';
import CURRENCY from '@salesforce/i18n/currency';
import getBudgetSummary from '@salesforce/apex/TripPlannerController.getBudgetSummary';
import createSpendType from '@salesforce/apex/TripPlannerController.createSpendType';

export default class TripBudgetTracker extends LightningElement {
    @api recordId;
    currencyCode = CURRENCY;
    summary;
    errorMessage;
    wiredResult;
    showForm = false;
    saving = false;
    newTypeName = '';
    budgetAmount = '';

    connectedCallback() {
        this.refreshHandlerId = registerRefreshHandler(this, this.reloadFromPage);
    }

    disconnectedCallback() {
        unregisterRefreshHandler(this.refreshHandlerId);
    }

    reloadFromPage() {
        return this.wiredResult ? refreshApex(this.wiredResult) : Promise.resolve();
    }

    @wire(getBudgetSummary, { tripId: '$recordId' })
    wiredBudget(result) {
        this.wiredResult = result;
        const { data, error } = result;
        if (data) {
            this.summary = data;
            this.errorMessage = undefined;
        } else if (error) {
            this.errorMessage = error?.body?.message || 'Unable to load the budget.';
        }
    }

    get usedLabel() {
        return `${this.percentPoints(this.summary?.budgetUsedPercent)}% of budget spent`;
    }

    get rows() {
        return (this.summary?.byType || []).map((row) => ({
            spendType: row.spendType,
            budget: Number(row.budget) || 0,
            spent: Number(row.spent) || 0,
            remaining: Number(row.remaining) || 0
        }));
    }

    get expenses() {
        return (this.summary?.expenses || []).map((row) => ({
            id: row.Id,
            date: row.Expense_Date__c || '',
            merchant: row.Merchant__c || '',
            amount: row.Amount__c,
            category: row.Trip_Spend_Type__r?.Name || 'Uncategorized'
        }));
    }

    get hasCategories() {
        return this.rows.length > 0;
    }

    get hasExpenses() {
        return this.expenses.length > 0;
    }

    toggleForm() {
        this.showForm = !this.showForm;
    }

    handleNewType(event) {
        this.newTypeName = event.detail.value;
    }

    handleBudget(event) {
        this.budgetAmount = event.detail.value;
    }

    async saveType() {
        this.saving = true;
        try {
            await createSpendType({
                tripId: this.recordId,
                typeName: this.newTypeName,
                budgetAmount: this.budgetAmount === '' ? null : Number(this.budgetAmount)
            });
            this.newTypeName = '';
            this.budgetAmount = '';
            this.showForm = false;
            await refreshApex(this.wiredResult);
            this.dispatchEvent(new RefreshEvent());
            this.dispatchEvent(
                new ShowToastEvent({ title: 'Category added', message: 'It is available on this trip only.', variant: 'success' })
            );
        } catch (error) {
            this.dispatchEvent(
                new ShowToastEvent({
                    title: 'Could not add the category',
                    message: error?.body?.message || 'Enter a name.',
                    variant: 'error'
                })
            );
        } finally {
            this.saving = false;
        }
    }

    percentPoints(value) {
        return Math.round(Number(value) || 0);
    }
}