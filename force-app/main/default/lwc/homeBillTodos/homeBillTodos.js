import { LightningElement, api } from 'lwc';
import { NavigationMixin } from 'lightning/navigation';
import { RefreshEvent } from 'lightning/refresh';
import CURRENCY from '@salesforce/i18n/currency';
import run from '@salesforce/apex/RecordActionController.run';
import { messageOf, toast } from 'c/recordActionUtils';

export default class HomeBillTodos extends NavigationMixin(LightningElement) {
    @api items = [];
    @api today;
    currencyCode = CURRENCY;
    busy = false;

    get rows() {
        return (this.items || []).map((item) => {
            const days = daysBetween(this.today, item.dueDate);
            return {
                ...item,
                timing: timingLabel(days),
                timingClass: days < 0 ? 'slds-text-body_small slds-text-color_error' : 'slds-text-body_small'
            };
        });
    }

    async handlePaid(event) {
        const recordId = event.currentTarget.dataset.id;
        this.busy = true;
        try {
            const result = await run({ recordId, action: 'todo.complete' });
            toast(this, result?.message || 'Paid and logged in Money.');
            this.dispatchEvent(new CustomEvent('change'));
            this.dispatchEvent(new RefreshEvent());
        } catch (error) {
            toast(this, messageOf(error), 'error');
        } finally {
            this.busy = false;
        }
    }

    handleOpenBill(event) {
        this[NavigationMixin.Navigate]({
            type: 'standard__recordPage',
            attributes: { recordId: event.currentTarget.dataset.id, objectApiName: 'Recurring_Bill__c', actionName: 'view' }
        });
    }
}

function daysBetween(fromIso, toIso) {
    if (!fromIso || !toIso) {
        return 0;
    }
    return Math.round((Date.parse(toIso) - Date.parse(fromIso)) / 86400000);
}

function timingLabel(days) {
    if (days === 0) {
        return 'Due today';
    }
    if (days > 0) {
        return days === 1 ? 'Due tomorrow' : `Due in ${days} days`;
    }
    const late = -days;
    return late === 1 ? 'Overdue by 1 day' : `Overdue by ${late} days`;
}