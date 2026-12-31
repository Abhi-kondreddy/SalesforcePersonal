import { LightningElement, api, wire } from 'lwc';
import { refreshApex } from '@salesforce/apex';
import { ShowToastEvent } from 'lightning/platformShowToastEvent';
import getMedia from '@salesforce/apex/TripPlannerController.getMedia';
import updateMediaStatus from '@salesforce/apex/TripPlannerController.updateMediaStatus';

const STATUS_OPTIONS = [
    { label: 'Idea', value: 'Idea' },
    { label: 'Planned', value: 'Planned' },
    { label: 'Captured', value: 'Captured' },
    { label: 'Edited', value: 'Edited' },
    { label: 'Posted', value: 'Posted' }
];

export default class MediaList extends LightningElement {
    @api recordId;
    media = [];
    errorMessage;
    wiredResult;
    statusOptions = STATUS_OPTIONS;

    @wire(getMedia, { tripId: '$recordId' })
    wiredMedia(result) {
        this.wiredResult = result;
        const { data, error } = result;
        if (data) {
            this.media = data;
            this.errorMessage = undefined;
        } else if (error) {
            this.errorMessage = error?.body?.message || 'Unable to load media.';
        }
    }

    refresh() {
        return refreshApex(this.wiredResult);
    }

    get groups() {
        const buckets = new Map();
        this.media.forEach((row) => {
            const label = row.Trip_Day__r?.Name || row.Place_To_Visit__r?.Name || 'Unscheduled';
            if (!buckets.has(label)) {
                buckets.set(label, []);
            }
            buckets.get(label).push({
                ...row,
                meta: [row.Format__c, row.Platform__c].filter(Boolean).join(' · '),
                hasPost: !!row.Posted_Url__c
            });
        });
        return Array.from(buckets, ([label, rows]) => ({ label, rows }));
    }

    get doneLabel() {
        const done = this.media.filter((row) => row.Is_Complete__c).length;
        return `${done} / ${this.media.length} captured`;
    }

    get hasMedia() {
        return this.media.length > 0;
    }

    async handleStatus(event) {
        try {
            await updateMediaStatus({ mediaId: event.target.dataset.id, status: event.detail.value });
            await refreshApex(this.wiredResult);
        } catch (error) {
            this.dispatchEvent(
                new ShowToastEvent({
                    title: 'Could not update the media',
                    message: error?.body?.message || 'Try again.',
                    variant: 'error'
                })
            );
        }
    }
}