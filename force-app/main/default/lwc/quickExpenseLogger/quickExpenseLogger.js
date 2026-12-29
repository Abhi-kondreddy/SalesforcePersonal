import { LightningElement, api, wire } from 'lwc';
import { NavigationMixin } from 'lightning/navigation';
import { ShowToastEvent } from 'lightning/platformShowToastEvent';
import { refreshApex } from '@salesforce/apex';
import { RefreshEvent, registerRefreshHandler, unregisterRefreshHandler } from 'lightning/refresh';
import LightningConfirm from 'lightning/confirm';
import CURRENCY from '@salesforce/i18n/currency';
import getTrackerSnapshot from '@salesforce/apex/ExpenseTrackerController.getTrackerSnapshot';
import logExpense from '@salesforce/apex/ExpenseTrackerController.logExpense';
import deleteExpense from '@salesforce/apex/ExpenseTrackerController.deleteExpense';

const HEX_COLOR_PATTERN = /^#[0-9A-Fa-f]{6}$/;
const DEFAULT_ACCENT = '#2E844A';

export default class QuickExpenseLogger extends NavigationMixin(LightningElement) {
    currencyCode = CURRENCY;
    snapshot;
    wiredSnapshotResult;

    amount = '';
    selectedCategoryId = '';
    selectedPaymentMethod = '';
    selectedAccountId = '';
    dateMode = 'today';
    expenseDate = this.formatDateOffset(0);
    merchant = '';
    notes = '';
    showNotes = false;
    showCategoryForm = false;

    isLoading = true;
    isSaving = false;

    @api
    get categoryId() {
        return this.selectedCategoryId;
    }
    set categoryId(value) {
        if (value) {
            this.selectedCategoryId = value;
        }
    }

    connectedCallback() {
        this.refreshHandlerId = registerRefreshHandler(this, this.reloadFromPage);
    }

    disconnectedCallback() {
        unregisterRefreshHandler(this.refreshHandlerId);
    }

    reloadFromPage() {
        return this.wiredSnapshotResult ? refreshApex(this.wiredSnapshotResult) : Promise.resolve();
    }

    @wire(getTrackerSnapshot)
    wiredSnapshot(result) {
        this.wiredSnapshotResult = result;
        const { data, error } = result;
        this.isLoading = false;
        if (data) {
            this.snapshot = data;
            if (!this.selectedCategoryId && data.categories && data.categories.length > 0) {
                this.selectedCategoryId = data.categories[0].Id;
            }
            if (!this.selectedPaymentMethod && data.paymentMethods && data.paymentMethods.length > 0) {
                this.selectedPaymentMethod = data.paymentMethods[0];
            }
        } else if (error) {
            this.showToast('Error', this.extractErrorMessage(error), 'error');
        }
    }

    get todayTotal() {
        return this.snapshot?.todayTotal ?? 0;
    }

    get monthTotal() {
        return this.snapshot?.monthTotal ?? 0;
    }

    get totalMonthlyBudget() {
        return this.snapshot?.totalMonthlyBudget ?? 0;
    }

    get hasOverallBudget() {
        return this.totalMonthlyBudget > 0;
    }

    get overallBudgetPercent() {
        if (!this.hasOverallBudget) {
            return 0;
        }
        return Math.round(((this.snapshot?.budgetedMonthTotal ?? 0) / this.totalMonthlyBudget) * 100);
    }

    get overallBudgetPercentClamped() {
        return Math.min(this.overallBudgetPercent, 100);
    }

    get overallBudgetPercentLabel() {
        return `${this.overallBudgetPercent}%`;
    }

    get overallProgressBarStyle() {
        return `width: ${this.overallBudgetPercentClamped}%;`;
    }

    get overallProgressBarClass() {
        if (this.overallBudgetPercent >= 100) {
            return 'progress-fill progress-danger';
        }
        if (this.overallBudgetPercent >= 80) {
            return 'progress-fill progress-warning';
        }
        return 'progress-fill progress-ok';
    }

    get hasCategories() {
        return (this.snapshot?.categories?.length ?? 0) > 0;
    }

    get categoryOptions() {
        if (!this.hasCategories) {
            return [];
        }
        return this.snapshot.categories.map((cat) => ({
            label: cat.Name,
            value: cat.Id
        }));
    }

    get hasPaymentMethods() {
        return (this.snapshot?.paymentMethods?.length ?? 0) > 0;
    }

    get paymentMethodOptions() {
        if (!this.hasPaymentMethods) {
            return [];
        }
        return this.snapshot.paymentMethods.map((value) => {
            const isSelected = value === this.selectedPaymentMethod;
            return {
                value,
                isSelected,
                chipClass: isSelected ? 'pill-chip pill-chip_selected' : 'pill-chip'
            };
        });
    }

    get hasAccounts() {
        return (this.snapshot?.accounts?.length ?? 0) > 0;
    }

    get accountOptions() {
        return [
            { label: 'Not set', value: '' },
            ...(this.snapshot?.accounts || []).map((account) => ({
                label: account.Account_Type__c ? `${account.Name} (${account.Account_Type__c})` : account.Name,
                value: account.Id
            }))
        ];
    }

    handleAccountChange(event) {
        this.selectedAccountId = event.detail.value;
    }

    get isTodaySelected() {
        return this.dateMode === 'today';
    }

    get isYesterdaySelected() {
        return this.dateMode === 'yesterday';
    }

    get isCustomDateSelected() {
        return this.dateMode === 'custom';
    }

    get todayChipClass() {
        return this.isTodaySelected ? 'pill-chip pill-chip_selected' : 'pill-chip';
    }

    get yesterdayChipClass() {
        return this.isYesterdaySelected ? 'pill-chip pill-chip_selected' : 'pill-chip';
    }

    get customDateChipClass() {
        return this.isCustomDateSelected ? 'pill-chip pill-chip_selected' : 'pill-chip';
    }

    get notesToggleLabel() {
        return this.showNotes ? '− Hide Notes' : '+ Add Notes';
    }

    get isSubmitDisabled() {
        const parsedAmount = parseFloat(this.amount);
        return (
            this.isSaving ||
            !this.selectedCategoryId ||
            Number.isNaN(parsedAmount) ||
            parsedAmount <= 0
        );
    }

    get hasRecentExpenses() {
        return (this.snapshot?.recentExpenses?.length ?? 0) > 0;
    }

    get recentExpenses() {
        if (!this.hasRecentExpenses) {
            return [];
        }
        return this.snapshot.recentExpenses.map((exp) => {
            const categoryName = exp.Expense_Category__r?.Name || 'Uncategorized';
            const color = HEX_COLOR_PATTERN.test(exp.Expense_Category__r?.Color_Hex__c || '')
                ? exp.Expense_Category__r.Color_Hex__c
                : DEFAULT_ACCENT;
            const title = exp.Merchant__c ? exp.Merchant__c : categoryName;
            const metaParts = [categoryName, exp.Expense_Date__c];
            if (exp.Payment_Method__c) {
                metaParts.push(exp.Payment_Method__c);
            }
            return {
                id: exp.Id,
                title,
                subtitle: metaParts.join(' • '),
                amount: exp.Amount__c,
                billName: exp.Recurring_Bill__c ? exp.Recurring_Bill__r?.Name || 'a bill' : null,
                dotStyle: `background-color: ${color};`
            };
        });
    }

    handleAmountChange(event) {
        this.amount = event.target.value;
    }

    handleCategoryChange(event) {
        this.selectedCategoryId = event.detail.value;
    }

    handleDateModeSelect(event) {
        const mode = event.currentTarget.dataset.mode;
        this.dateMode = mode;
        if (mode === 'today') {
            this.expenseDate = this.formatDateOffset(0);
        } else if (mode === 'yesterday') {
            this.expenseDate = this.formatDateOffset(-1);
        }
    }

    handleCustomDateChange(event) {
        this.expenseDate = event.detail.value;
    }

    handlePaymentMethodSelect(event) {
        const value = event.currentTarget.dataset.value;
        this.selectedPaymentMethod = this.selectedPaymentMethod === value ? '' : value;
    }

    handleMerchantChange(event) {
        this.merchant = event.detail.value;
    }

    handleNotesChange(event) {
        this.notes = event.detail.value;
    }

    handleToggleNotes() {
        this.showNotes = !this.showNotes;
    }

    async handleLogExpense() {
        const parsedAmount = parseFloat(this.amount);
        if (!this.selectedCategoryId || Number.isNaN(parsedAmount) || parsedAmount <= 0) {
            this.showToast('Check Input', 'Enter a positive amount and select a category.', 'warning');
            return;
        }

        this.isSaving = true;
        try {
            await logExpense({
                categoryId: this.selectedCategoryId,
                amount: parsedAmount,
                expenseDate: this.expenseDate || this.formatDateOffset(0),
                merchant: this.merchant,
                paymentMethod: this.selectedPaymentMethod,
                notes: this.notes,
                paidFromAccountId: this.selectedAccountId || null
            });
            this.showToast('Expense Logged', 'Your expense has been saved.', 'success');
            this.resetFormAfterSave();
            await refreshApex(this.wiredSnapshotResult);
            this.dispatchEvent(new RefreshEvent());
        } catch (error) {
            this.showToast('Could Not Save', this.extractErrorMessage(error), 'error');
        } finally {
            this.isSaving = false;
        }
    }

    async handleDeleteExpense(event) {
        event.stopPropagation();
        const expenseId = event.currentTarget.dataset.id;
        if (!expenseId) {
            return;
        }
        const billName = this.recentExpenses.find((exp) => exp.id === expenseId)?.billName;
        const confirmed = await LightningConfirm.open({
            message: billName
                ? `This expense paid ${billName}. Deleting it moves the bill's due date back and reopens its Pay to-do. Monthly totals will be updated.`
                : 'Delete this expense? Monthly totals will be updated.',
            label: 'Delete expense',
            theme: 'warning'
        });
        if (!confirmed) {
            return;
        }
        this.isSaving = true;
        try {
            await deleteExpense({ expenseId });
            this.showToast('Deleted', 'Expense removed and monthly totals updated.', 'success');
            await refreshApex(this.wiredSnapshotResult);
            this.dispatchEvent(new RefreshEvent());
        } catch (error) {
            this.showToast('Delete Failed', this.extractErrorMessage(error), 'error');
        } finally {
            this.isSaving = false;
        }
    }

    handleOpenExpense(event) {
        const recordId = event.currentTarget.dataset.id;
        if (!recordId) {
            return;
        }
        this[NavigationMixin.Navigate]({
            type: 'standard__recordPage',
            attributes: {
                recordId,
                objectApiName: 'Expense__c',
                actionName: 'view'
            }
        });
    }

    get newCategoryToggleLabel() {
        return this.showCategoryForm ? '− Close' : '+ New Category';
    }

    get showEmptyCategoryPrompt() {
        return !this.showCategoryForm;
    }

    handleNewCategory() {
        this.showCategoryForm = !this.showCategoryForm;
    }

    handleCancelCategory() {
        this.showCategoryForm = false;
    }

    async handleCategoryCreated(event) {
        this.showCategoryForm = false;
        this.selectedCategoryId = event.detail.id;
        this.showToast('Category Created', 'The new category is selected.', 'success');
        await refreshApex(this.wiredSnapshotResult);
        this.dispatchEvent(new RefreshEvent());
    }

    handleCategoryError(event) {
        this.showToast('Could Not Create Category', event.detail?.detail || event.detail?.message || 'Check the fields and try again.', 'error');
    }

    async handleRefresh() {
        this.isLoading = true;
        try {
            await refreshApex(this.wiredSnapshotResult);
        } finally {
            this.isLoading = false;
        }
    }

    resetFormAfterSave() {
        this.amount = '';
        this.merchant = '';
        this.notes = '';
        this.showNotes = false;
        this.dateMode = 'today';
        this.expenseDate = this.formatDateOffset(0);
    }

    formatDateOffset(daysOffset) {
        const target = new Date();
        target.setDate(target.getDate() + daysOffset);
        const year = target.getFullYear();
        const month = String(target.getMonth() + 1).padStart(2, '0');
        const day = String(target.getDate()).padStart(2, '0');
        return `${year}-${month}-${day}`;
    }

    extractErrorMessage(error) {
        if (error?.body?.message) {
            return error.body.message;
        }
        if (Array.isArray(error?.body) && error.body.length > 0) {
            return error.body[0].message;
        }
        return error?.message || 'An unexpected error occurred.';
    }

    showToast(title, message, variant) {
        this.dispatchEvent(new ShowToastEvent({ title, message, variant }));
    }
}