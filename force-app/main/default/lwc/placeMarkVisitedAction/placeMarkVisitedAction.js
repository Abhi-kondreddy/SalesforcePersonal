import { LightningElement, api } from 'lwc';
import { pickAndRun } from 'c/recordActionUtils';

export default class PlaceMarkVisitedAction extends LightningElement {
    @api recordId;

    @api async invoke() {
        await pickAndRun(this, 'place.visited', {
            label: 'How was it?',
            confirmLabel: 'Mark visited',
            options: [
                { label: 'No rating', value: '' },
                { label: '5 - Loved it', value: '5' },
                { label: '4 - Great', value: '4' },
                { label: '3 - Good', value: '3' },
                { label: '2 - Meh', value: '2' },
                { label: '1 - Skip next time', value: '1' }
            ]
        });
    }
}