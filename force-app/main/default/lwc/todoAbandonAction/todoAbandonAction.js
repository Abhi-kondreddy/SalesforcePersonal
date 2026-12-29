import { LightningElement, api } from 'lwc';
import LightningConfirm from 'lightning/confirm';
import { runAction } from 'c/recordActionUtils';

export default class TodoAbandonAction extends LightningElement {
    @api recordId;

    @api async invoke() {
        const confirmed = await LightningConfirm.open({
            label: 'Abandon this to-do?',
            message: 'It moves to Cancelled and leaves your lists. You can reopen it later by changing the status.',
            theme: 'warning'
        });
        if (confirmed) {
            await runAction(this, 'todo.cancel');
        }
    }
}