import { LightningElement, api, wire } from 'lwc';
import { refreshApex } from '@salesforce/apex';
import { ShowToastEvent } from 'lightning/platformShowToastEvent';
import getPlaces from '@salesforce/apex/TripPlannerController.getPlaces';
import updatePlaceStatus from '@salesforce/apex/TripPlannerController.updatePlaceStatus';

const STATUSES = ['Wishlist', 'Scheduled', 'Visited', 'Skipped'];

export default class PlacesBoard extends LightningElement {
    @api recordId;
    places = [];
    priority = 'All';
    errorMessage;
    wiredResult;

    priorityOptions = [
        { label: 'All priorities', value: 'All' },
        { label: 'Must See', value: 'Must See' },
        { label: 'Nice to Have', value: 'Nice to Have' },
        { label: 'If Time', value: 'If Time' }
    ];

    @wire(getPlaces, { tripId: '$recordId' })
    wiredPlaces(result) {
        this.wiredResult = result;
        const { data, error } = result;
        if (data) {
            this.places = data;
            this.errorMessage = undefined;
        } else if (error) {
            this.errorMessage = error?.body?.message || 'Unable to load places.';
        }
    }

    get groups() {
        const filtered =
            this.priority === 'All' ? this.places : this.places.filter((place) => place.Priority__c === this.priority);
        return STATUSES.map((status) => ({
            status,
            places: filtered
                .filter((place) => place.Status__c === status)
                .map((place) => ({
                    ...place,
                    showVisited: place.Status__c !== 'Visited',
                    hasMap: !!place.Map_Link__c,
                    ratingLabel: place.Rating__c ? `${place.Rating__c} / 5` : ''
                }))
        })).filter((group) => group.places.length > 0);
    }

    get hasGroups() {
        return this.groups.length > 0;
    }

    refresh() {
        return refreshApex(this.wiredResult);
    }

    handlePriority(event) {
        this.priority = event.detail.value;
    }

    async markVisited(event) {
        const card = event.currentTarget.closest('article');
        const ratingField = card.querySelector('lightning-input');
        const rating = ratingField && ratingField.value !== '' ? Number(ratingField.value) : null;
        try {
            await updatePlaceStatus({
                placeId: event.currentTarget.dataset.id,
                status: 'Visited',
                rating
            });
            await refreshApex(this.wiredResult);
        } catch (error) {
            this.dispatchEvent(
                new ShowToastEvent({
                    title: 'Could not update the place',
                    message: error?.body?.message || 'Try again.',
                    variant: 'error'
                })
            );
        }
    }
}