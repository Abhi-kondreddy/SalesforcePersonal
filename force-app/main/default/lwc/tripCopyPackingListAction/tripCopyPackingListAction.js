import { LightningElement, api } from 'lwc';
import { pickAndRun } from 'c/recordActionUtils';

export default class TripCopyPackingListAction extends LightningElement {
    @api recordId;

    @api async invoke() {
        await pickAndRun(this, 'trip.copyPacking', {
            label: 'Copy packing list from',
            confirmLabel: 'Copy',
            emptyMessage: 'No other trip has a packing list yet.'
        });
    }
}