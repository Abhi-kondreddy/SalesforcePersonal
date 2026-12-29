import { LightningElement, api } from 'lwc';
import { runAction } from 'c/recordActionUtils';

export default class RecurringGenerateNextNowAction extends LightningElement {
    @api recordId;

    @api async invoke() {
        await runAction(this, 'recurring.generate');
    }
}