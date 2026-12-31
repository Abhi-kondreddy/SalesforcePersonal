import { LightningElement, api } from 'lwc';
import { pickAndRun } from 'c/recordActionUtils';

export default class TripCopyPackingListAction extends LightningElement {
    @api recordId;

    @api async invoke() {
        await pickAndRun(this, 'trip.addPackingList', {
            label: 'Add packing list',
            confirmLabel: 'Add',
            emptyMessage: 'Create a packing list with items in the Packing Lists tab first.'
        });
    }
}
