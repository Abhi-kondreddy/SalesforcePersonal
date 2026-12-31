import { LightningElement, wire } from 'lwc';
import { NavigationMixin } from 'lightning/navigation';
import { refreshApex } from '@salesforce/apex';
import { registerRefreshHandler, unregisterRefreshHandler } from 'lightning/refresh';
import { ShowToastEvent } from 'lightning/platformShowToastEvent';
import CURRENCY from '@salesforce/i18n/currency';
import getHome from '@salesforce/apex/TripPlannerController.getHome';
import updateMediaStatus from '@salesforce/apex/TripPlannerController.updateMediaStatus';
import setToDoStatus from '@salesforce/apex/TripPlannerController.setToDoStatus';

export default class TripDashboard extends NavigationMixin(LightningElement) {
    currencyCode = CURRENCY;
    home;
    errorMessage;
    isLoading = true;
    wiredHomeResult;
    selectedTripId;

    connectedCallback() {
        this.refreshHandlerId = registerRefreshHandler(this, this.reloadFromPage);
    }

    disconnectedCallback() {
        unregisterRefreshHandler(this.refreshHandlerId);
    }

    reloadFromPage() {
        return this.wiredHomeResult ? refreshApex(this.wiredHomeResult) : Promise.resolve();
    }

    @wire(getHome)
    wiredHome(result) {
        this.wiredHomeResult = result;
        this.isLoading = false;
        const { data, error } = result;
        if (data) {
            this.home = data;
            this.errorMessage = undefined;
            this.keepSelectedTrip();
        } else if (error) {
            this.errorMessage = this.errorText(error);
        }
    }

    get hasTrips() {
        return this.trips.length > 0;
    }

    get trips() {
        return (this.home?.upcomingTrips || []).map((trip) => {
            const used = this.percentPoints(trip.Budget_Used_Percent__c);
            return {
                id: trip.Id,
                name: trip.Name,
                destination: trip.Destination__c,
                status: trip.Status__c,
                tripType: trip.Trip_Type__c,
                statusClass: `status-pill status-${(trip.Status__c || 'idea').toLowerCase().replace(/\s+/g, '-')}`,
                dates: this.dateRange(trip.Start_Date__c, trip.End_Date__c),
                countdown: this.countdown(trip),
                budgetLabel: `${used}% of budget`,
                budgetStyle: `width: ${Math.min(used, 100)}%;`,
                budgetClass: used >= 100 ? 'bar-fill over' : 'bar-fill',
                places: `${trip.Places_Visited__c || 0} / ${trip.Places_Count__c || 0} places`,
                media: `${trip.Media_Done__c || 0} / ${trip.Media_Planned__c || 0} media`,
                spent: trip.Total_Spent__c || 0,
                budget: trip.Total_Budget__c || 0
            };
        });
    }

    get active() {
        const overview = this.home?.activeOverview;
        if (!overview?.trip) {
            return undefined;
        }
        const trip = overview.trip;
        return {
            destination: trip.Destination__c || trip.Name,
            dayName: overview.today?.Name || 'Today',
            bookings: (overview.todayBookings || []).map((row) => this.line(row.Id, row.Name, row.Booking_Type__c)),
            todos: (overview.todayTodos || []).map((row) => ({
                id: row.Id,
                title: row.Name,
                meta: [row.Due_Date__c, row.Description__c].filter(Boolean).join(' · '),
                done: row.Status__c === 'Completed'
            })),
            places: (overview.todayPlaces || []).map((row) => ({
                id: row.Id,
                title: row.Name,
                meta: [row.Priority__c, row.Category__c].filter(Boolean).join(' · '),
                done: row.Status__c === 'Visited' || row.Status__c === 'Skipped'
            })),
            media: (overview.todayMedia || []).map((row) => ({
                id: row.Id,
                title: row.Name,
                meta: [row.Format__c, row.Platform__c].filter(Boolean).join(' · '),
                hook: row.Hook__c,
                done: row.Is_Complete__c === true,
                actionLabel: row.Is_Complete__c ? 'Captured' : 'Mark captured'
            })),
            hasBookings: (overview.todayBookings || []).length > 0,
            hasTodos: (overview.todayTodos || []).length > 0,
            hasPlaces: (overview.todayPlaces || []).length > 0,
            hasMedia: (overview.todayMedia || []).length > 0,
            packing: `${overview.packingPacked || 0} / ${overview.packingTotal || 0} packed`,
            remaining: trip.Budget_Remaining__c || 0,
            tripId: trip.Id
        };
    }

    get hasActive() {
        return !!this.active;
    }

    get tripOptions() {
        return this.trips.map((trip) => ({
            label: trip.destination ? `${trip.name} · ${trip.destination}` : trip.name,
            value: trip.id
        }));
    }

    get hasManyTrips() {
        return this.tripOptions.length > 1;
    }

    get resolvedTripId() {
        return this.selectedTripId || this.active?.tripId || this.trips[0]?.id;
    }

    keepSelectedTrip() {
        const ids = this.trips.map((trip) => trip.id);
        if (this.selectedTripId && ids.includes(this.selectedTripId)) {
            return;
        }
        this.selectedTripId = this.active?.tripId || ids[0];
    }

    handleTripChange(event) {
        this.selectedTripId = event.detail.value;
    }

    line(id, title, meta) {
        return { id, title, meta };
    }

    countdown(trip) {
        if (!trip.Start_Date__c) {
            const planned = trip.Planned_Days__c || trip.Duration_Days__c || 0;
            return `${planned} ${planned === 1 ? 'day' : 'days'} planned`;
        }
        const days = trip.Days_Until_Start__c;
        if (days === 0 || (days < 0 && trip.End_Date__c >= this.todayIso())) {
            return 'Happening now';
        }
        if (days === 1) {
            return 'Starts tomorrow';
        }
        if (days > 1) {
            return `Starts in ${days} days`;
        }
        return `${trip.Duration_Days__c || 1} days`;
    }

    dateRange(start, end) {
        if (!start) {
            return 'Dates TBD';
        }
        return start === end ? start : `${start} to ${end}`;
    }

    todayIso() {
        const now = new Date();
        return `${now.getFullYear()}-${String(now.getMonth() + 1).padStart(2, '0')}-${String(now.getDate()).padStart(2, '0')}`;
    }

    percentPoints(value) {
        return Math.round(Number(value) || 0);
    }

    openTrip(event) {
        this[NavigationMixin.Navigate]({
            type: 'standard__recordPage',
            attributes: {
                recordId: event.currentTarget.dataset.id,
                objectApiName: 'Trip__c',
                actionName: 'view'
            }
        });
    }

    async refreshHome() {
        if (this.wiredHomeResult) {
            await refreshApex(this.wiredHomeResult);
        }
    }

    async toggleTodo(event) {
        const toDoId = event.target.dataset.id;
        const done = event.target.checked;
        try {
            await setToDoStatus({ toDoId, status: done ? 'Done' : 'Open' });
            await this.refreshHome();
        } catch (error) {
            event.target.checked = !done;
            this.toast('Could not update the to-do', error?.body?.message || 'Try again.');
        }
    }

    async markCaptured(event) {
        try {
            await updateMediaStatus({ mediaId: event.currentTarget.dataset.id, status: 'Captured' });
            await this.refreshHome();
        } catch (error) {
            this.toast('Could not update the media', error?.body?.message || 'Try again.');
        }
    }

    toast(title, message) {
        this.dispatchEvent(new ShowToastEvent({ title, message, variant: 'error' }));
    }

    errorText(error) {
        return error?.body?.message || 'Unable to load trips.';
    }
}