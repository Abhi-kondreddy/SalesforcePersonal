import { LightningElement, api, wire } from 'lwc';
import { refreshApex } from '@salesforce/apex';
import { RefreshEvent, registerRefreshHandler, unregisterRefreshHandler } from 'lightning/refresh';
import { ShowToastEvent } from 'lightning/platformShowToastEvent';
import getItinerary from '@salesforce/apex/TripPlannerController.getItinerary';
import assignToDay from '@salesforce/apex/TripPlannerController.assignToDay';

export default class TripItinerary extends LightningElement {
    @api recordId;
    itinerary;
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

    @wire(getItinerary, { tripId: '$recordId' })
    wiredItinerary(result) {
        this.wiredResult = result;
        const { data, error } = result;
        if (data) {
            this.itinerary = data;
            this.errorMessage = undefined;
        } else if (error) {
            this.errorMessage = error?.body?.message || 'Unable to load the itinerary.';
        }
    }

    refresh() {
        return refreshApex(this.wiredResult);
    }

    get dayOptions() {
        const options = [{ label: 'Unscheduled', value: '' }];
        (this.itinerary?.days || []).forEach((plan) => {
            options.push({ label: plan.day.Name, value: plan.day.Id });
        });
        return options;
    }

    get unscheduled() {
        return this.decorate(this.itinerary?.unscheduledBookings, 'Booking__c', 'Booking')
            .concat(this.decorate(this.itinerary?.unscheduledPlaces, 'Place_To_Visit__c', 'Place'))
            .concat(this.decorate(this.itinerary?.unscheduledShots, 'Content_Shot__c', 'Shot'));
    }

    get hasUnscheduled() {
        return this.unscheduled.length > 0;
    }

    get days() {
        return (this.itinerary?.days || []).map((plan) => ({
            id: plan.day.Id,
            name: plan.day.Name,
            date: plan.day.Day_Date__c,
            items: this.decorate(plan.bookings, 'Booking__c', 'Booking')
                .concat(this.decorate(plan.places, 'Place_To_Visit__c', 'Place'))
                .concat(this.decorate(plan.shots, 'Content_Shot__c', 'Shot'))
        }));
    }

    decorate(rows, objectApiName, kind) {
        return (rows || []).map((row) => ({
            id: row.Id,
            name: row.Name,
            kind,
            objectApiName,
            dayId: row.Trip_Day__c || ''
        }));
    }

    async handleAssign(event) {
        try {
            await assignToDay({
                recordId: event.target.dataset.id,
                objectApiName: event.target.dataset.object,
                tripDayId: event.detail.value || null
            });
            await refreshApex(this.wiredResult);
            this.dispatchEvent(new RefreshEvent());
        } catch (error) {
            this.dispatchEvent(
                new ShowToastEvent({
                    title: 'Could not update the day',
                    message: error?.body?.message || 'Try again.',
                    variant: 'error'
                })
            );
        }
    }
}