import { LightningElement, api } from 'lwc';
import { runAction } from 'c/recordActionUtils';

export default class GoalMakeActiveAction extends LightningElement {
    @api recordId;

    @api async invoke() {
        await runAction(this, 'goal.activate');
    }
}