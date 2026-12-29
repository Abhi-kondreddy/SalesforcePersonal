import { LightningElement, api, wire } from 'lwc';
import { ShowToastEvent } from 'lightning/platformShowToastEvent';
import { refreshApex } from '@salesforce/apex';
import { RefreshEvent, registerRefreshHandler, unregisterRefreshHandler } from 'lightning/refresh';
import { notifyRecordUpdateAvailable } from 'lightning/uiRecordApi';
import CURRENCY from '@salesforce/i18n/currency';
import getCategorySummary from '@salesforce/apex/ExpenseTrackerController.getCategorySummary';
import logExpense from '@salesforce/apex/ExpenseTrackerController.logExpense';

export default class CategoryBudgetCard extends LightningElement {
    @api recordId;

    currencyCode = CURRENCY;
    summary;
    wiredSummaryResult;

    showQuickAdd = false;
    amount = '';
    expenseDate = this.getTodayIso();
    merchant = '';
    paymentMethod = '';
    isSaving = false;

    connectedCallback() {
        this.refreshHandlerId = registerRefreshHandler(this, this.reloadFromPage);
    }

    disconnectedCallback() {
        unregisterRefreshHandler(this.refreshHandlerId);
    }

    reloadFromPage() {
        return this.wiredSummaryResult ? refreshApex(this.wiredSummaryResult) : Promise.resolve();
    }

    @wire(getCategorySummary, { categoryId: '$recordId' })
    wiredSummary(result) {
        this.wiredSummaryResult = result;
        const { data, error } = result;
        if (data) {
            this.summary = data;
            if (!this.paymentMethod && data.paymentMethods && data.paymentMethods.length > 0) {
                this.paymentMethod = data.paymentMethods[0];
            }
        } else if (error) {
            this.showToast('Error', this.extractErrorMessage(error), 'error');
        }
    }

    get category() {
        return this.summary?.category;
    }

    get cardTitle() {
        return this.category ? `${this.category.Name} — Monthly Overview` : 'Category Overview';
    }

    get toggleButtonLabel() {
        return this.showQuickAdd ? 'Cancel' : '+ Log Expense';
    }

    get currentMonthSpent() {
        return this.category?.Current_Month_Spent__c ?? 0;
    }

    get monthlyBudget() {
        return this.category?.Monthly_Budget__c ?? 0;
    }

    get remainingBudget() {
        return this.category?.Remaining_Budget__c ?? 0;
    }

    get hasBudget() {
        return this.monthlyBudget > 0;
    }

    get budgetStatus() {
        return this.category?.Budget_Status__c || 'No Budget';
    }

    get statusBadgeClass() {
        if (this.budgetStatus === 'Over Budget') {
            return 'status-badge status-danger';
        }
        if (this.budgetStatus === 'Near Limit') {
            return 'status-badge status-warning';
        }
        if (this.budgetStatus === 'On Track') {
            return 'status-badge status-ok';
        }
        return 'status-badge status-neutral';
    }

    get percentUsed() {
        if (!this.hasBudget) {
            return 0;
        }
        return Math.round((this.currentMonthSpent / this.monthlyBudget) * 100);
    }

    get percentClamped() {
        return Math.min(this.percentUsed, 100);
    }

    get progressBarStyle() {
        return `width: ${this.percentClamped}%;`;
    }

    get progressBarClass() {
        if (this.percentUsed >= 100) {
            return 'progress-fill fill-danger';
        }
        if (this.percentUsed >= 80) {
            return 'progress-fill fill-warning';
        }
        return 'progress-fill fill-ok';
    }

    get allTimeSpent() {
        return this.category?.Total_All_Time_Spent__c ?? 0;
    }

    get expenseCount() {
        return this.category?.Expense_Count__c ?? 0;
    }

    get lastExpenseDateLabel() {
        return this.category?.Last_Expense_Date__c || '—';
    }

    get paymentMethodComboboxOptions() {
        const methods = this.summary?.paymentMethods || [];
        return methods.map((m) => ({ label: m, value: m }));
    }

    get isSaveDisabled() {
        const parsed = parseFloat(this.amount);
        return this.isSaving || Number.isNaN(parsed) || parsed <= 0;
    }

    handleToggleQuickAdd() {
        this.showQuickAdd = !this.showQuickAdd;
    }

    handleAmountChange(event) {
        this.amount = event.detail.value;
    }

    handleDateChange(event) {
        this.expenseDate = event.detail.value;
    }

    handleMerchantChange(event) {
        this.merchant = event.detail.value;
    }

    handlePaymentMethodChange(event) {
        this.paymentMethod = event.detail.value;
    }

    async handleSaveQuickExpense() {
        const parsedAmount = parseFloat(this.amount);
        if (Number.isNaN(parsedAmount) || parsedAmount <= 0) {
            this.showToast('Invalid Amount', 'Please enter an amount greater than zero.', 'warning');
            return;
        }
        this.isSaving = true;
        try {
            await logExpense({
                categoryId: this.recordId,
                amount: parsedAmount,
                expenseDate: this.expenseDate || this.getTodayIso(),
                merchant: this.merchant,
                paymentMethod: this.paymentMethod,
                notes: ''
            });
            this.showToast('Saved', 'Expense logged to this category.', 'success');
            this.amount = '';
            this.merchant = '';
            this.expenseDate = this.getTodayIso();
            this.showQuickAdd = false;
            await refreshApex(this.wiredSummaryResult);
            this.dispatchEvent(new RefreshEvent());
            await notifyRecordUpdateAvailable([{ recordId: this.recordId }]);
        } catch (error) {
            this.showToast('Save Failed', this.extractErrorMessage(error), 'error');
        } finally {
            this.isSaving = false;
        }
    }

    getTodayIso() {
        const now = new Date();
        const year = now.getFullYear();
        const month = String(now.getMonth() + 1).padStart(2, '0');
        const day = String(now.getDate()).padStart(2, '0');
        return `${year}-${month}-${day}`;
    }

    extractErrorMessage(error) {
        if (error?.body?.message) {
            return error.body.message;
        }
        return error?.message || 'An unexpected error occurred.';
    }

    showToast(title, message, variant) {
        this.dispatchEvent(new ShowToastEvent({ title, message, variant }));
    }
}