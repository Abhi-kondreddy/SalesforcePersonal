import { LightningElement, api, wire } from 'lwc';
import { refreshApex } from '@salesforce/apex';
import { RefreshEvent, registerRefreshHandler, unregisterRefreshHandler } from 'lightning/refresh';
import { ShowToastEvent } from 'lightning/platformShowToastEvent';
import CURRENCY from '@salesforce/i18n/currency';
import getLoggerContext from '@salesforce/apex/TripPlannerController.getLoggerContext';
import getSpendTypes from '@salesforce/apex/TripPlannerController.getSpendTypes';
import createSpendType from '@salesforce/apex/TripPlannerController.createSpendType';
import logTripExpense from '@salesforce/apex/TripPlannerController.logTripExpense';

function localTodayIso() {
    const now = new Date();
    return `${now.getFullYear()}-${String(now.getMonth() + 1).padStart(2, '0')}-${String(now.getDate()).padStart(2, '0')}`;
}

export default class QuickTripExpenseLogger extends LightningElement {
    currencyCode = CURRENCY;
    context;
    wiredResult;
    _tripId = '';
    _lockedTripId = '';
    amount = '';
    spendType = 'Food';
    expenseDate = localTodayIso();
    paymentMethod = '';
    paidFromAccountId = '';
    merchant = '';
    notes = '';
    isSaving = false;
    showMore = false;
    tripSpendTypes = [];
    typesLoaded = false;
    newTypeName = '';

    @api
    get recordId() {
        return this._lockedTripId;
    }

    set recordId(value) {
        if (value) {
            this.lockToTrip(value);
        }
    }

    @api
    get tripId() {
        return this._tripId;
    }

    set tripId(value) {
        this.lockToTrip(value);
    }

    lockToTrip(value) {
        this._lockedTripId = value || '';
        if (value) {
            this._tripId = value;
            this.loadSpendTypes();
        }
    }

    connectedCallback() {
        this.refreshHandlerId = registerRefreshHandler(this, this.reloadFromPage);
    }

    disconnectedCallback() {
        unregisterRefreshHandler(this.refreshHandlerId);
    }

    reloadFromPage() {
        return this.wiredResult ? refreshApex(this.wiredResult) : Promise.resolve();
    }

    @wire(getLoggerContext)
    wiredContext(result) {
        this.wiredResult = result;
        const { data, error } = result;
        if (data) {
            this.context = data;
            if (!this._lockedTripId && !this._tripId && data.trips?.length) {
                this._tripId = data.trips[0].Id;
                this.loadSpendTypes();
            }
            if (!this.paymentMethod && data.paymentMethods?.length) {
                this.paymentMethod = data.paymentMethods[0];
            }
        } else if (error) {
            this.toast('Could not load the logger', error?.body?.message || 'Try again.', 'error');
        }
    }

    get tripOptions() {
        return (this.context?.trips || []).map((trip) => ({
            label: trip.Destination__c ? `${trip.Name} · ${trip.Destination__c}` : trip.Name,
            value: trip.Id
        }));
    }

    get spendTypes() {
        return this.tripSpendTypes.map((type) => ({
            label: type,
            value: type,
            className: type === this.spendType ? 'chip selected' : 'chip'
        }));
    }

    get tripLabel() {
        const trip = (this.context?.trips || []).find((row) => row.Id === this._tripId);
        if (!trip) {
            return '';
        }
        return trip.Destination__c ? `${trip.Name} · ${trip.Destination__c}` : trip.Name;
    }

    get spendTypeHint() {
        if (!this._tripId) {
            return 'Choose a trip to see its spend types.';
        }
        if (!this.typesLoaded) {
            return 'Loading spend types for this trip.';
        }
        if (!this.tripSpendTypes.length) {
            return 'This trip has no spend types yet.';
        }
        return this.tripLabel ? `Spend types for ${this.tripLabel}` : 'Spend types for this trip';
    }

    get paymentOptions() {
        return (this.context?.paymentMethods || []).map((method) => ({ label: method, value: method }));
    }

    get hasAccounts() {
        return (this.context?.accounts || []).length > 0;
    }

    get accountOptions() {
        return [
            { label: 'Not set', value: '' },
            ...(this.context?.accounts || []).map((account) => ({
                label: account.Account_Type__c ? `${account.Name} (${account.Account_Type__c})` : account.Name,
                value: account.Id
            }))
        ];
    }

    get hasTrips() {
        return !!this._lockedTripId || this.tripOptions.length > 0;
    }

    get isLockedToTrip() {
        return !!this._lockedTripId;
    }

    get heading() {
        return this.isLockedToTrip ? "Log today's expense" : 'Log a trip expense';
    }

    get shellClass() {
        return this.isLockedToTrip ? 'shell embedded' : 'shell';
    }

    get showDetails() {
        return !this.isLockedToTrip || this.showMore;
    }

    get moreLabel() {
        return this.showMore ? 'Hide notes' : 'Add a note';
    }

    handleTrip(event) {
        this._tripId = event.detail.value;
        this.loadSpendTypes();
    }

    handleNewType(event) {
        this.newTypeName = event.detail.value;
    }

    async loadSpendTypes() {
        if (!this._tripId) {
            this.tripSpendTypes = [];
            this.typesLoaded = false;
            return;
        }
        const requestedTripId = this._tripId;
        this.typesLoaded = false;
        try {
            const rows = await getSpendTypes({ tripId: requestedTripId });
            if (requestedTripId !== this._tripId) {
                return;
            }
            this.tripSpendTypes = (rows || []).map((row) => row.Name);
            if (this.tripSpendTypes.length && !this.tripSpendTypes.includes(this.spendType)) {
                this.spendType = this.tripSpendTypes[0];
            }
        } catch (error) {
            if (requestedTripId === this._tripId) {
                this.tripSpendTypes = [];
                this.toast('Could not load spend types', error?.body?.message || 'Try again.', 'error');
            }
        } finally {
            if (requestedTripId === this._tripId) {
                this.typesLoaded = true;
            }
        }
    }

    async addType() {
        try {
            await createSpendType({ tripId: this._tripId, typeName: this.newTypeName, budgetAmount: null });
            this.newTypeName = '';
            await this.loadSpendTypes();
            this.toast('Spend type added', 'It is available on this trip only.', 'success');
        } catch (error) {
            this.toast('Could not add the spend type', error?.body?.message || 'Enter a name.', 'error');
        }
    }

    toggleMore() {
        this.showMore = !this.showMore;
    }
    handleAmount(event) {
        this.amount = event.detail.value;
    }
    handleDate(event) {
        this.expenseDate = event.detail.value;
    }
    handlePayment(event) {
        this.paymentMethod = event.detail.value;
    }
    handleAccount(event) {
        this.paidFromAccountId = event.detail.value;
    }
    handleMerchant(event) {
        this.merchant = event.detail.value;
    }
    handleNotes(event) {
        this.notes = event.detail.value;
    }
    selectType(event) {
        this.spendType = event.currentTarget.dataset.type;
    }

    async save() {
        this.isSaving = true;
        try {
            await logTripExpense({
                tripId: this.tripId,
                amount: Number(this.amount),
                expenseDate: this.expenseDate,
                spendType: this.spendType,
                merchant: this.merchant,
                paymentMethod: this.paymentMethod,
                notes: this.notes,
                categoryId: null,
                bookingId: null,
                paidFromAccountId: this.paidFromAccountId || null
            });
            this.amount = '';
            this.merchant = '';
            this.notes = '';
            this.toast('Expense logged', 'It was added to this trip and to this month.', 'success');
            this.dispatchEvent(new CustomEvent('expenselogged'));
            await refreshApex(this.wiredResult);
            this.dispatchEvent(new RefreshEvent());
        } catch (error) {
            this.toast('Could not log the expense', error?.body?.message || 'Check the amount and trip.', 'error');
        } finally {
            this.isSaving = false;
        }
    }

    toast(title, message, variant) {
        this.dispatchEvent(new ShowToastEvent({ title, message, variant }));
    }
}