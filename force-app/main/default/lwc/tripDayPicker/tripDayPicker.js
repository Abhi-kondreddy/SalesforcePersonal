import { LightningElement, api, wire } from 'lwc';
import { getRecord, updateRecord } from 'lightning/uiRecordApi';
import { ShowToastEvent } from 'lightning/platformShowToastEvent';
import getTripDays from '@salesforce/apex/TripPlannerController.getTripDays';

export default class TripDayPicker extends LightningElement {
    @api recordId;
    @api objectApiName;

    tripId;
    dayId = '';
    options = [];
    errorMessage;

    get fields() {
        if (!this.objectApiName) {
            return undefined;
        }
        return [`${this.objectApiName}.Trip__c`, `${this.objectApiName}.Trip_Day__c`];
    }

    @wire(getRecord, { recordId: '$recordId', fields: '$fields' })
    wiredRecord({ data, error }) {
        if (data) {
            const trip = data.fields.Trip__c?.value;
            const day = data.fields.Trip_Day__c?.value || '';
            this.dayId = day;
            if (trip && trip !== this.tripId) {
                this.tripId = trip;
                this.loadDays();
            }
            this.errorMessage = undefined;
        } else if (error) {
            this.errorMessage = error?.body?.message || 'Unable to load this record.';
        }
    }

    async loadDays() {
        try {
            const days = await getTripDays({ tripId: this.tripId });
            this.options = [{ label: 'Unscheduled', value: '' }].concat(
                (days || []).map((day) => ({ label: day.Name, value: day.Id }))
            );
        } catch (error) {
            this.errorMessage = error?.body?.message || 'Unable to load this trip’s days.';
        }
    }

    async handleChange(event) {
        const nextDay = event.detail.value;
        const fields = { Id: this.recordId, Trip_Day__c: nextDay || null };
        try {
            await updateRecord({ fields });
            this.dayId = nextDay;
        } catch (error) {
            this.errorMessage = error?.body?.message || 'Unable to save the day.';
            this.dispatchEvent(
                new ShowToastEvent({ title: 'Could not save the day', message: this.errorMessage, variant: 'error' })
            );
        }
    }
}