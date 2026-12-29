import { LightningElement, wire } from 'lwc';
import { NavigationMixin } from 'lightning/navigation';
import { refreshApex } from '@salesforce/apex';
import { RefreshEvent, registerRefreshHandler, unregisterRefreshHandler } from 'lightning/refresh';
import { ShowToastEvent } from 'lightning/platformShowToastEvent';
import CURRENCY from '@salesforce/i18n/currency';
import getOverview from '@salesforce/apex/MoneyController.getOverview';
import markBillPaid from '@salesforce/apex/MoneyController.markBillPaid';

function localTodayIso() {
    const now = new Date();
    const pad = (value) => String(value).padStart(2, '0');
    return `${now.getFullYear()}-${pad(now.getMonth() + 1)}-${pad(now.getDate())}`;
}

export default class MoneyOverview extends NavigationMixin(LightningElement) {
    currencyCode = CURRENCY;
    todayIso = localTodayIso();
    overview;
    errorMessage;
    wiredResult;

    billColumns = [
        { label: 'Bill', fieldName: 'name' },
        { label: 'Amount', fieldName: 'amount', type: 'currency', typeAttributes: { currencyCode: CURRENCY }, initialWidth: 120 },
        { label: 'Due', fieldName: 'dueDate', type: 'date-local', typeAttributes: { day: 'numeric', month: 'short' }, initialWidth: 90 },
        { label: 'When', fieldName: 'dueLabel' },
        { label: 'Paid from', fieldName: 'paidFrom' },
        {
            type: 'action',
            typeAttributes: {
                rowActions: [
                    { label: 'Mark paid', name: 'paid' },
                    { label: 'Open', name: 'open' }
                ]
            }
        }
    ];

    incomeColumns = [
        { label: 'Source', fieldName: 'Name' },
        { label: 'Amount', fieldName: 'Amount__c', type: 'currency', typeAttributes: { currencyCode: CURRENCY } },
        { label: 'Date', fieldName: 'Income_Date__c', type: 'date-local', typeAttributes: { day: 'numeric', month: 'short' } },
        { label: 'Type', fieldName: 'Income_Type__c' },
        { label: 'Account', fieldName: 'accountName' }
    ];

    accountColumns = [
        { label: 'Account', fieldName: 'account' },
        { label: 'Received', fieldName: 'amount', type: 'currency', typeAttributes: { currencyCode: CURRENCY } }
    ];

    connectedCallback() {
        this.refreshHandlerId = registerRefreshHandler(this, this.reloadFromPage);
    }

    disconnectedCallback() {
        unregisterRefreshHandler(this.refreshHandlerId);
    }

    reloadFromPage() {
        return this.wiredResult ? refreshApex(this.wiredResult) : Promise.resolve();
    }

    @wire(getOverview)
    wiredOverview(result) {
        this.wiredResult = result;
        if (result.data) {
            this.overview = result.data;
            this.errorMessage = undefined;
        } else if (result.error) {
            this.overview = undefined;
            this.errorMessage = result.error?.body?.message || 'Unable to load income and bills.';
        }
    }

    get hasBills() {
        return (this.overview?.bills || []).length > 0;
    }

    get hasIncome() {
        return this.incomeRows.length > 0;
    }

    get incomeRows() {
        return (this.overview?.recentIncome || []).map((row) => ({
            ...row,
            accountName: row.Deposited_Account__r?.Name || ''
        }));
    }

    get hasAccountTotals() {
        return (this.overview?.incomeByAccount || []).length > 0;
    }

    get hasSavingsRate() {
        return this.overview?.savingsRate !== null && this.overview?.savingsRate !== undefined;
    }

    get savingsRateFraction() {
        return (this.overview?.savingsRate || 0) / 100;
    }

    handleRefresh() {
        return refreshApex(this.wiredResult);
    }

    async handleBillAction(event) {
        const { name } = event.detail.action;
        const row = event.detail.row;
        if (name === 'open') {
            this[NavigationMixin.Navigate]({
                type: 'standard__recordPage',
                attributes: { recordId: row.id, objectApiName: 'Recurring_Bill__c', actionName: 'view' }
            });
            return;
        }
        try {
            await markBillPaid({ billId: row.id });
            this.toast('Bill paid', `${row.name} logged as an expense and moved to its next due date.`, 'success');
            await refreshApex(this.wiredResult);
            this.dispatchEvent(new RefreshEvent());
        } catch (error) {
            this.toast('Could not mark paid', error?.body?.message || 'Unexpected error.', 'error');
        }
    }

    handleNewBill() {
        this[NavigationMixin.Navigate]({
            type: 'standard__objectPage',
            attributes: { objectApiName: 'Recurring_Bill__c', actionName: 'new' }
        });
    }

    async handleIncomeSaved() {
        this.toast('Income saved', 'Your savings rate is updated.', 'success');
        this.template.querySelectorAll('lightning-input-field').forEach((field) => {
            if (field.fieldName !== 'Income_Date__c') {
                field.reset();
            }
        });
        await refreshApex(this.wiredResult);
        this.dispatchEvent(new RefreshEvent());
    }

    handleIncomeError() {
        this.toast('Could not save income', 'Check the highlighted fields.', 'error');
    }

    toast(title, message, variant) {
        this.dispatchEvent(new ShowToastEvent({ title, message, variant }));
    }
}