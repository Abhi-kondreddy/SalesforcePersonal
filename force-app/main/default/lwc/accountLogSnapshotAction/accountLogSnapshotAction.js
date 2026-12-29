import { LightningElement, api } from 'lwc';
import { NavigationMixin } from 'lightning/navigation';

export default class AccountLogSnapshotAction extends NavigationMixin(LightningElement) {
    @api recordId;

    @api async invoke() {
        this[NavigationMixin.Navigate]({
            type: 'standard__navItemPage',
            attributes: { apiName: 'Quick_Social_Log' },
            state: { c__accountId: this.recordId }
        });
    }
}