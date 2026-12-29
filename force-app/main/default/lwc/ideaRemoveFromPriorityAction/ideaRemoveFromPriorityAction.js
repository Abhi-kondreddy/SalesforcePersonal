import { LightningElement, api } from 'lwc';
import { runAction } from 'c/recordActionUtils';

export default class IdeaRemoveFromPriorityAction extends LightningElement {
    @api recordId;

    @api async invoke() {
        await runAction(this, 'idea.unpriority');
    }
}