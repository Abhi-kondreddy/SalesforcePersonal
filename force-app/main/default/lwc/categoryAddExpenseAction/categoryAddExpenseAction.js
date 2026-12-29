import { LightningElement, api } from 'lwc';
import MainShortcutModal from 'c/mainShortcutModal';
import { refresh } from 'c/recordActionUtils';

export default class CategoryAddExpenseAction extends LightningElement {
    @api recordId;

    @api async invoke() {
        await MainShortcutModal.open({ size: 'full', mode: 'expense', categoryId: this.recordId });
        await refresh(this.recordId, this);
    }
}