import { LightningElement, wire } from 'lwc';
import { NavigationMixin } from 'lightning/navigation';
import { refreshApex } from '@salesforce/apex';
import { registerRefreshHandler, unregisterRefreshHandler } from 'lightning/refresh';
import CURRENCY from '@salesforce/i18n/currency';
import getExpenseAnalysis from '@salesforce/apex/ExpenseTrackerController.getExpenseAnalysis';

const DEFAULT_ACCENT = '#2E844A';
const HEX_COLOR_PATTERN = /^#[0-9A-Fa-f]{6}$/;
const MONTH_NAMES = ['Jan', 'Feb', 'Mar', 'Apr', 'May', 'Jun', 'Jul', 'Aug', 'Sep', 'Oct', 'Nov', 'Dec'];

export default class ExpenseAnalysis extends NavigationMixin(LightningElement) {
    currencyCode = CURRENCY;
    selectedMonth = this.getCurrentMonthKey();
    analysis;
    errorMessage;
    isLoading = true;
    wiredResult;

    connectedCallback() {
        this.refreshHandlerId = registerRefreshHandler(this, this.reloadFromPage);
    }

    disconnectedCallback() {
        unregisterRefreshHandler(this.refreshHandlerId);
    }

    reloadFromPage() {
        return this.wiredResult ? refreshApex(this.wiredResult) : Promise.resolve();
    }

    @wire(getExpenseAnalysis, { expenseMonth: '$selectedMonth' })
    wiredAnalysis(result) {
        this.wiredResult = result;
        this.isLoading = false;
        if (result.data) {
            this.analysis = result.data;
            this.errorMessage = undefined;
        } else if (result.error) {
            this.analysis = undefined;
            this.errorMessage = this.extractError(result.error);
        }
    }

    get hasAnalysis() {
        return Boolean(this.analysis);
    }

    get isEmptyMonth() {
        return (this.analysis?.expenseCount ?? 0) === 0;
    }

    get selectedMonthLabel() {
        return this.formatMonthLabel(this.selectedMonth);
    }

    get monthOptions() {
        const keys = new Set(this.analysis?.availableMonths || []);
        keys.add(this.selectedMonth);
        keys.add(this.getCurrentMonthKey());
        return Array.from(keys)
            .sort((a, b) => b.localeCompare(a))
            .map((key) => ({
                label: this.formatMonthLabel(key),
                value: key
            }));
    }

    get totalSpent() {
        return this.analysis?.totalSpent ?? 0;
    }

    get expenseCount() {
        return this.analysis?.expenseCount ?? 0;
    }

    get averageExpense() {
        return this.analysis?.averageExpense ?? 0;
    }

    get largestExpenseAmount() {
        return this.analysis?.largestExpenseAmount ?? 0;
    }

    get hasBudget() {
        return (this.analysis?.totalMonthlyBudget ?? 0) > 0;
    }

    get hasIncome() {
        return (this.analysis?.totalIncome ?? 0) > 0;
    }

    get savingsRateFraction() {
        return (this.analysis?.savingsRate ?? 0) / 100;
    }

    get savingsRateBarValue() {
        return Math.min(Math.max(this.analysis?.savingsRate ?? 0, 0), 100);
    }

    get savingsRateChangeLabel() {
        const current = this.analysis?.savingsRate;
        const previous = this.analysis?.previousSavingsRate;
        if (current === null || current === undefined || previous === null || previous === undefined) {
            return 'No income logged last month to compare.';
        }
        const diff = Math.round((current - previous) * 10) / 10;
        const sign = diff > 0 ? '+' : '';
        return `${sign}${diff} points vs ${this.formatMonthShort(this.analysis.previousMonth)}`;
    }

    get budgetUsedLabel() {
        const pct = this.analysis?.budgetUsedPercent ?? 0;
        return `${pct}%`;
    }

    get budgetRemaining() {
        return this.analysis?.budgetRemaining ?? 0;
    }

    get budgetBarStyle() {
        const clamped = Math.min(Math.max(this.analysis?.budgetUsedPercent ?? 0, 0), 100);
        return `width: ${clamped}%;`;
    }

    get budgetBarClass() {
        const pct = this.analysis?.budgetUsedPercent ?? 0;
        if (pct > 100) {
            return 'mini-fill mini-fill_over';
        }
        if (pct >= 80) {
            return 'mini-fill mini-fill_warn';
        }
        return 'mini-fill mini-fill_ok';
    }

    get momSummaryLabel() {
        const prev = this.analysis?.previousMonthSpent ?? 0;
        const pct = this.analysis?.monthOverMonthPercent;
        if (prev <= 0) {
            return 'No spend in prior month';
        }
        const sign = pct > 0 ? '+' : '';
        return `${sign}${pct}% vs ${this.formatMonthShort(this.analysis.previousMonth)}`;
    }

    get momBadgeClass() {
        const delta = this.analysis?.monthOverMonthDelta ?? 0;
        if (delta > 0) {
            return 'kpi-delta kpi-delta_up';
        }
        if (delta < 0) {
            return 'kpi-delta kpi-delta_down';
        }
        return 'kpi-delta';
    }

    get categoryRows() {
        const rows = this.analysis?.byCategory || [];
        const maxVal = rows.reduce((max, r) => Math.max(max, r.totalAmount || 0, r.budgetAmount || 0), 0) || 1;
        return rows.map((row, idx) => {
            const color = HEX_COLOR_PATTERN.test(row.colorHex || '') ? row.colorHex : DEFAULT_ACCENT;
            const barWidth = Math.max(2, Math.round(((row.totalAmount || 0) / maxVal) * 100));
            const hasBudget = (row.budgetAmount || 0) > 0;
            const markerPos = hasBudget ? Math.min(98, Math.round((row.budgetAmount / maxVal) * 100)) : 0;
            const overBudget = hasBudget && row.totalAmount > row.budgetAmount;
            return {
                key: row.secondaryId || `${row.label}-${idx}`,
                label: row.label,
                totalAmount: row.totalAmount,
                shareLabel: `${row.sharePercent ?? 0}%`,
                dotStyle: `background-color: ${color};`,
                barStyle: `width: ${barWidth}%; background-color: ${overBudget ? '#BA0517' : color};`,
                hasBudget,
                hasBudgetMarker: hasBudget,
                budgetMarkerStyle: `left: ${markerPos}%;`,
                budgetTooltip: `Monthly budget: ${row.budgetAmount}`,
                budgetCaption: overBudget
                    ? `Over budget (${row.budgetAmount} limit)`
                    : `Budget: ${row.budgetAmount}`
            };
        });
    }

    get dailyBars() {
        const rows = this.analysis?.byDay || [];
        const maxVal = rows.reduce((max, r) => Math.max(max, r.totalAmount || 0), 0) || 1;
        return rows.map((row) => {
            const heightPct = Math.max(6, Math.round(((row.totalAmount || 0) / maxVal) * 100));
            return {
                key: row.expenseDate,
                dayOfMonth: row.dayOfMonth,
                barStyle: `height: ${heightPct}%;`,
                tooltip: `${row.expenseDate}: ${row.totalAmount} (${row.expenseCount})`
            };
        });
    }

    get paymentMethodRows() {
        return this.buildSimpleBarRows(this.analysis?.byPaymentMethod || []);
    }

    get categoryTypeRows() {
        return this.buildSimpleBarRows(this.analysis?.byCategoryType || []);
    }

    get hasMerchants() {
        return (this.analysis?.topMerchants?.length ?? 0) > 0;
    }

    get merchantRows() {
        return (this.analysis?.topMerchants || []).map((row, index) => ({
            key: `${row.label}-${index}`,
            rank: index + 1,
            label: row.label,
            totalAmount: row.totalAmount,
            countLabel: row.expenseCount === 1 ? '1 expense' : `${row.expenseCount} expenses`
        }));
    }

    get largestExpenseRows() {
        return (this.analysis?.largestExpenses || []).map((exp) => ({
            ...exp,
            displayTitle: exp.Merchant__c || exp.Name,
            categoryName: exp.Expense_Category__r?.Name || 'Uncategorized'
        }));
    }

    get trendBars() {
        const rows = this.analysis?.monthlyTrend || [];
        const maxVal = rows.reduce((max, r) => Math.max(max, r.totalAmount || 0), 0) || 1;
        return rows.map((row) => {
            const isSelected = row.monthKey === this.selectedMonth;
            const heightPct = row.totalAmount > 0 ? Math.max(6, Math.round((row.totalAmount / maxVal) * 100)) : 2;
            return {
                monthKey: row.monthKey,
                shortLabel: this.formatMonthShort(row.monthKey),
                barClass: isSelected ? 'trend-bar trend-bar_active' : 'trend-bar',
                barStyle: `height: ${heightPct}%;`,
                tooltip: `${this.formatMonthLabel(row.monthKey)}: ${row.totalAmount}`
            };
        });
    }

    buildSimpleBarRows(rows) {
        const maxVal = rows.reduce((max, r) => Math.max(max, r.totalAmount || 0), 0) || 1;
        return rows.map((row, idx) => ({
            key: `${row.label}-${idx}`,
            label: row.label,
            totalAmount: row.totalAmount,
            shareLabel: `${row.sharePercent ?? 0}%`,
            barStyle: `width: ${Math.max(2, Math.round(((row.totalAmount || 0) / maxVal) * 100))}%;`
        }));
    }

    handleMonthChange(event) {
        this.selectedMonth = event.detail.value;
        this.isLoading = true;
    }

    handlePrevMonth() {
        this.selectedMonth = this.shiftMonth(this.selectedMonth, -1);
        this.isLoading = true;
    }

    handleNextMonth() {
        this.selectedMonth = this.shiftMonth(this.selectedMonth, 1);
        this.isLoading = true;
    }

    async handleRefresh() {
        if (!this.wiredResult) {
            return;
        }
        this.isLoading = true;
        try {
            await refreshApex(this.wiredResult);
        } finally {
            this.isLoading = false;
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

    getCurrentMonthKey() {
        const now = new Date();
        const year = now.getFullYear();
        const month = String(now.getMonth() + 1).padStart(2, '0');
        return `${year}-${month}`;
    }

    shiftMonth(monthKey, delta) {
        const [yStr, mStr] = (monthKey || this.getCurrentMonthKey()).split('-');
        const date = new Date(Number(yStr), Number(mStr) - 1 + delta, 1);
        const year = date.getFullYear();
        const month = String(date.getMonth() + 1).padStart(2, '0');
        return `${year}-${month}`;
    }

    formatMonthLabel(monthKey) {
        if (!monthKey || !monthKey.includes('-')) {
            return monthKey || '';
        }
        const [year, month] = monthKey.split('-');
        const idx = Number(month) - 1;
        return `${MONTH_NAMES[idx] || month} ${year}`;
    }

    formatMonthShort(monthKey) {
        if (!monthKey || !monthKey.includes('-')) {
            return '';
        }
        const [, month] = monthKey.split('-');
        return MONTH_NAMES[Number(month) - 1] || month;
    }

    extractError(error) {
        if (error?.body?.message) {
            return error.body.message;
        }
        if (Array.isArray(error?.body) && error.body.length > 0) {
            return error.body[0].message;
        }
        return 'Unable to load expense analytics.';
    }
}