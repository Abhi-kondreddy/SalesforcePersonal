import { LightningElement, api } from 'lwc';
import MainShortcutModal from 'c/mainShortcutModal';
import { refresh } from 'c/recordActionUtils';

export default class GoalLogWeightAction extends LightningElement {
    @api recordId;

    @api async invoke() {
        await MainShortcutModal.open({ size: 'full', mode: 'weight' });
        await refresh(this.recordId, this);
    }
}