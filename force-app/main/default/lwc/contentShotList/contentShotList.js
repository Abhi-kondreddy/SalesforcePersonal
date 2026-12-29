import { LightningElement, api, wire } from 'lwc';
import { refreshApex } from '@salesforce/apex';
import { ShowToastEvent } from 'lightning/platformShowToastEvent';
import getShots from '@salesforce/apex/TripPlannerController.getShots';
import updateShotStatus from '@salesforce/apex/TripPlannerController.updateShotStatus';

const STATUS_OPTIONS = [
    { label: 'Idea', value: 'Idea' },
    { label: 'Planned', value: 'Planned' },
    { label: 'Shot', value: 'Shot' },
    { label: 'Edited', value: 'Edited' },
    { label: 'Posted', value: 'Posted' }
];

export default class ContentShotList extends LightningElement {
    @api recordId;
    shots = [];
    errorMessage;
    wiredResult;
    statusOptions = STATUS_OPTIONS;

    @wire(getShots, { tripId: '$recordId' })
    wiredShots(result) {
        this.wiredResult = result;
        const { data, error } = result;
        if (data) {
            this.shots = data;
            this.errorMessage = undefined;
        } else if (error) {
            this.errorMessage = error?.body?.message || 'Unable to load shots.';
        }
    }

    refresh() {
        return refreshApex(this.wiredResult);
    }

    get groups() {
        const buckets = new Map();
        this.shots.forEach((shot) => {
            const label = shot.Trip_Day__r?.Name || shot.Place_To_Visit__r?.Name || 'Unscheduled';
            if (!buckets.has(label)) {
                buckets.set(label, []);
            }
            buckets.get(label).push({
                ...shot,
                meta: [shot.Format__c, shot.Platform__c].filter(Boolean).join(' · '),
                hasPost: !!shot.Posted_Url__c
            });
        });
        return Array.from(buckets, ([label, rows]) => ({ label, rows }));
    }

    get doneLabel() {
        const done = this.shots.filter((shot) => shot.Is_Complete__c).length;
        return `${done} / ${this.shots.length} captured`;
    }

    get hasShots() {
        return this.shots.length > 0;
    }

    async handleStatus(event) {
        try {
            await updateShotStatus({ shotId: event.target.dataset.id, status: event.detail.value });
            await refreshApex(this.wiredResult);
        } catch (error) {
            this.dispatchEvent(
                new ShowToastEvent({
                    title: 'Could not update the shot',
                    message: error?.body?.message || 'Try again.',
                    variant: 'error'
                })
            );
        }
    }
}