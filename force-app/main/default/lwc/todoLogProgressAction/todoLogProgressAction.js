import { LightningElement, api } from 'lwc';
import run from '@salesforce/apex/RecordActionController.run';
import TodoProgressLogger from 'c/todoProgressLogger';
import { messageOf, refresh, toast } from 'c/recordActionUtils';

export default class TodoLogProgressAction extends LightningElement {
    @api recordId;

    @api async invoke() {
        try {
            const info = await run({ recordId: this.recordId, action: 'todo.progressInfo', value: null });
            await TodoProgressLogger.open({
                size: 'full',
                todoId: this.recordId,
                todoName: info.name,
                currentPercent: info.percent
            });
            await refresh(this.recordId, this);
        } catch (error) {
            toast(this, messageOf(error), 'error');
        }
    }
}