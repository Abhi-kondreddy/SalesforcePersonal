import { LightningElement, api, wire } from 'lwc';
import { refreshApex } from '@salesforce/apex';
import { registerRefreshHandler, unregisterRefreshHandler } from 'lightning/refresh';
import CURRENCY from '@salesforce/i18n/currency';
import LOCALE from '@salesforce/i18n/locale';
import TIME_ZONE from '@salesforce/i18n/timeZone';
import getBookings from '@salesforce/apex/TripPlannerController.getBookings';

export default class TripBookingsList extends LightningElement {
    @api recordId;
    currencyCode = CURRENCY;
    bookings = [];
    errorMessage;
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

    @wire(getBookings, { tripId: '$recordId' })
    wiredBookings(result) {
        this.wiredResult = result;
        const { data, error } = result;
        if (data) {
            this.bookings = data.map((row) => {
                const days = row.Days_To_Cancel__c;
                const settled = row.Payment_Status__c === 'Refunded';
                const started = row.Start_Date_Time__c && new Date(row.Start_Date_Time__c) < new Date();
                const warn = !settled && !started && days !== null && days !== undefined && days <= 7;
                return {
                    ...row,
                    when: this.whenLabel(row),
                    route: [row.From_Location__c, row.To_Location__c].filter(Boolean).join(' → '),
                    warn,
                    warnLabel: days < 0 ? 'Cancellation deadline has passed' : `Cancel within ${days} day${days === 1 ? '' : 's'}`,
                    hasLink: !!row.Booking_Link__c
                };
            });
            this.errorMessage = undefined;
        } else if (error) {
            this.errorMessage = error?.body?.message || 'Unable to load bookings.';
        }
    }

    refresh() {
        return refreshApex(this.wiredResult);
    }

    get hasBookings() {
        return this.bookings.length > 0;
    }

    whenLabel(row) {
        if (!row.Start_Date_Time__c) {
            return 'Time not set';
        }
        const start = this.formatTime(row.Start_Date_Time__c);
        return row.End_Date_Time__c ? `${start} – ${this.formatTime(row.End_Date_Time__c)}` : start;
    }

    formatTime(value) {
        return new Intl.DateTimeFormat(LOCALE, {
            timeZone: TIME_ZONE,
            weekday: 'short',
            day: 'numeric',
            month: 'short',
            hour: 'numeric',
            minute: '2-digit'
        }).format(new Date(value));
    }
}