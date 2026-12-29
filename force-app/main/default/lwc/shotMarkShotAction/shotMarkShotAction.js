import { LightningElement, api } from 'lwc';
import { runAction } from 'c/recordActionUtils';

export default class ShotMarkShotAction extends LightningElement {
    @api recordId;

    @api async invoke() {
        await runAction(this, 'shot.shot');
    }
}