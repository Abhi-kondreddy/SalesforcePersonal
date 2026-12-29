import { LightningElement, api } from 'lwc';
import { pickAndRun } from 'c/recordActionUtils';

export default class BookingMarkPaidAction extends LightningElement {
    @api recordId;

    @api async invoke() {
        await pickAndRun(this, 'booking.paid', {
            label: 'Paid from which account?',
            confirmLabel: 'Mark paid'
        });
    }
}