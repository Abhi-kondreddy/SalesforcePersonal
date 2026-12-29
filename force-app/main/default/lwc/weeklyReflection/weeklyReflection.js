import { LightningElement, api } from 'lwc';
import { ShowToastEvent } from 'lightning/platformShowToastEvent';

export default class WeeklyReflection extends LightningElement {
    @api recordId;

    handleSuccess() {
        this.dispatchEvent(
            new ShowToastEvent({
                title: 'Reflection saved',
                message: 'Your focus shows on Main Home all next week.',
                variant: 'success'
            })
        );
    }
}