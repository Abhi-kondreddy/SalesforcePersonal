import { LightningElement, api, wire } from 'lwc';
import { NavigationMixin } from 'lightning/navigation';
import { ShowToastEvent } from 'lightning/platformShowToastEvent';
import { refreshApex } from '@salesforce/apex';
import { RefreshEvent, registerRefreshHandler, unregisterRefreshHandler } from 'lightning/refresh';
import { notifyRecordUpdateAvailable } from 'lightning/uiRecordApi';
import LightningConfirm from 'lightning/confirm';
import CURRENCY from '@salesforce/i18n/currency';
import getCategoryExpenses from '@salesforce/apex/ExpenseTrackerController.getCategoryExpenses';
import deleteExpense from '@salesforce/apex/ExpenseTrackerController.deleteExpense';

const ALL_MONTHS = 'ALL';
const ALL_PAYMENTS = 'All';
const MONTH_LABELS = [
    'Jan',
    'Feb',
    'Mar',
    'Apr',
    'May',
    'Jun',
    'Jul',
    'Aug',
    'Sep',
    'Oct',
    'Nov',
    'Dec'
];

export default class CategoryExpensesList extends NavigationMixin(LightningElement) {
    @api recordId;

    currencyCode = CURRENCY;
    ledger;
    wiredLedgerResult;
    selectedMonth = this.currentMonthKey();
    selectedPaymentMethod = ALL_PAYMENTS;
    searchTerm = '';
    sortBy = 'newest';
    isLoading = true;
    isDeleting = false;

    connectedCallback() {
        this.refreshHandlerId = registerRefreshHandler(this, this.reloadFromPage);
    }

    disconnectedCallback() {
        unregisterRefreshHandler(this.refreshHandlerId);
    }

    reloadFromPage() {
        return this.wiredLedgerResult ? refreshApex(this.wiredLedgerResult) : Promise.resolve();
    }

    @wire(getCategoryExpenses, { categoryId: '$recordId', expenseMonth: '$selectedMonth' })
    wiredLedger(result) {
        this.wiredLedgerResult = result;
        const { data, error } = result;
        this.isLoading = false;
        if (data) {
            this.ledger = data;
        } else if (error) {
            this.showToast('Error', this.extractErrorMessage(error), 'error');
        }
    }

    get monthOptions() {
        const options = [{ value: ALL_MONTHS, label: 'All Months' }];
        const months = this.ledger?.availableMonths || [];
        const keys = new Set(months);
        if (this.selectedMonth !== ALL_MONTHS) {
            keys.add(this.selectedMonth);
        }
        const ordered = Array.from(keys).sort((left, right) => right.localeCompare(left));
        ordered.forEach((monthKey) => {
            options.push({ value: monthKey, label: this.formatMonthLabel(monthKey) });
        });
        return options;
    }

    get monthPills() {
        return this.monthOptions.map((option) => ({
            ...option,
            chipClass:
                option.value === this.selectedMonth ? 'month-chip month-chip_selected' : 'month-chip'
        }));
    }

    get paymentPills() {
        const methods = [ALL_PAYMENTS, ...(this.ledger?.paymentMethods || [])];
        return methods.map((value) => ({
            value,
            chipClass:
                value === this.selectedPaymentMethod ? 'pill-chip pill-chip_selected' : 'pill-chip'
        }));
    }

    get sortOptions() {
        return [
            { label: 'Newest First', value: 'newest' },
            { label: 'Oldest First', value: 'oldest' },
            { label: 'Highest Amount', value: 'highest' },
            { label: 'Lowest Amount', value: 'lowest' }
        ];
    }

    get filteredExpenses() {
        const source = this.ledger?.expenses || [];
        const query = this.searchTerm.trim().toLowerCase();
        const filtered = source.filter((expense) => {
            const paymentMatches =
                this.selectedPaymentMethod === ALL_PAYMENTS ||
                expense.Payment_Method__c === this.selectedPaymentMethod;
            if (!paymentMatches) {
                return false;
            }
            if (!query) {
                return true;
            }
            const merchant = (expense.Merchant__c || '').toLowerCase();
            const notes = (expense.Notes__c || '').toLowerCase();
            return merchant.includes(query) || notes.includes(query);
        });
        return filtered.sort((left, right) => this.compareExpenses(left, right));
    }

    get expenseRows() {
        return this.filteredExpenses.map((expense) => ({
            id: expense.Id,
            title: expense.Merchant__c || expense.Name,
            dateLabel: expense.Expense_Date__c,
            paymentMethod: expense.Payment_Method__c,
            notes: expense.Notes__c,
            hasNotes: Boolean(expense.Notes__c),
            amount: expense.Amount__c
        }));
    }

    get filteredTotal() {
        return this.filteredExpenses.reduce((sum, expense) => sum + (expense.Amount__c || 0), 0);
    }

    get expenseCount() {
        return this.filteredExpenses.length;
    }

    get averageAmount() {
        if (this.expenseCount === 0) {
            return 0;
        }
        return this.filteredTotal / this.expenseCount;
    }

    get hasExpenses() {
        return this.expenseCount > 0;
    }

    get hasActiveFilters() {
        return (
            this.selectedPaymentMethod !== ALL_PAYMENTS ||
            this.searchTerm.trim().length > 0 ||
            this.sortBy !== 'newest' ||
            this.selectedMonth !== this.currentMonthKey()
        );
    }

    get isPreviousDisabled() {
        const values = this.monthOptions.map((option) => option.value);
        return values.indexOf(this.selectedMonth) >= values.length - 1;
    }

    get isNextDisabled() {
        const values = this.monthOptions.map((option) => option.value);
        return values.indexOf(this.selectedMonth) <= 0;
    }

    get emptyMessage() {
        if ((this.ledger?.expenses || []).length === 0) {
            return 'No expenses for this month yet.';
        }
        return 'No expenses match the current filters.';
    }

    handleMonthSelect(event) {
        this.selectedMonth = event.currentTarget.dataset.value;
    }

    handlePreviousMonth() {
        this.shiftMonth(1);
    }

    handleNextMonth() {
        this.shiftMonth(-1);
    }

    handlePaymentSelect(event) {
        this.selectedPaymentMethod = event.currentTarget.dataset.value;
    }

    handleSearchChange(event) {
        this.searchTerm = event.target.value;
    }

    handleSortChange(event) {
        this.sortBy = event.detail.value;
    }

    handleClearFilters() {
        this.selectedMonth = this.currentMonthKey();
        this.selectedPaymentMethod = ALL_PAYMENTS;
        this.searchTerm = '';
        this.sortBy = 'newest';
    }

    handleOpenExpense(event) {
        const expenseId = event.currentTarget.dataset.id;
        if (!expenseId) {
            return;
        }
        this[NavigationMixin.Navigate]({
            type: 'standard__recordPage',
            attributes: {
                recordId: expenseId,
                objectApiName: 'Expense__c',
                actionName: 'view'
            }
        });
    }

    async handleDeleteExpense(event) {
        event.stopPropagation();
        const expenseId = event.currentTarget.dataset.id;
        if (!expenseId) {
            return;
        }
        const confirmed = await LightningConfirm.open({
            message: 'Delete this expense? Category totals will be updated.',
            label: 'Delete expense',
            theme: 'warning'
        });
        if (!confirmed) {
            return;
        }
        this.isDeleting = true;
        try {
            await deleteExpense({ expenseId });
            this.showToast('Deleted', 'Expense removed and totals updated.', 'success');
            await refreshApex(this.wiredLedgerResult);
            this.dispatchEvent(new RefreshEvent());
            await notifyRecordUpdateAvailable([{ recordId: this.recordId }]);
        } catch (error) {
            this.showToast('Delete Failed', this.extractErrorMessage(error), 'error');
        } finally {
            this.isDeleting = false;
        }
    }

    async handleRefresh() {
        this.isLoading = true;
        try {
            await refreshApex(this.wiredLedgerResult);
        } finally {
            this.isLoading = false;
        }
    }

    shiftMonth(offset) {
        const values = this.monthOptions.map((option) => option.value);
        const currentIndex = values.indexOf(this.selectedMonth);
        const nextIndex = currentIndex + offset;
        if (nextIndex < 0 || nextIndex >= values.length) {
            return;
        }
        this.selectedMonth = values[nextIndex];
    }

    compareExpenses(left, right) {
        if (this.sortBy === 'highest') {
            return (right.Amount__c || 0) - (left.Amount__c || 0);
        }
        if (this.sortBy === 'lowest') {
            return (left.Amount__c || 0) - (right.Amount__c || 0);
        }
        const leftDate = left.Expense_Date__c || '';
        const rightDate = right.Expense_Date__c || '';
        if (this.sortBy === 'oldest') {
            return leftDate.localeCompare(rightDate);
        }
        return rightDate.localeCompare(leftDate);
    }

    currentMonthKey() {
        const now = new Date();
        return `${now.getFullYear()}-${String(now.getMonth() + 1).padStart(2, '0')}`;
    }

    formatMonthLabel(monthKey) {
        const [year, month] = monthKey.split('-');
        const monthIndex = Number(month) - 1;
        if (monthIndex < 0 || monthIndex > 11) {
            return monthKey;
        }
        return `${MONTH_LABELS[monthIndex]} ${year}`;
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