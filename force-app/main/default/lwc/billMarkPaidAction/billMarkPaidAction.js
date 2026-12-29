import { LightningElement, api } from 'lwc';
import { runAction } from 'c/recordActionUtils';

export default class BillMarkPaidAction extends LightningElement {
    @api recordId;

    @api async invoke() {
        await runAction(this, 'bill.paid');
    }
}