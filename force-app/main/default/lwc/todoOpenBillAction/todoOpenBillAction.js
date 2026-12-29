import { LightningElement, api } from 'lwc';
import { NavigationMixin } from 'lightning/navigation';
import { runAction } from 'c/recordActionUtils';

export default class TodoOpenBillAction extends NavigationMixin(LightningElement) {
    @api recordId;

    @api async invoke() {
        await runAction(this, 'todo.openBill');
    }
}