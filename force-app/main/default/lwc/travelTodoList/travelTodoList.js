import { LightningElement, api } from 'lwc';
import { NavigationMixin } from 'lightning/navigation';

export default class TravelTodoList extends NavigationMixin(LightningElement) {
    @api items = [];

    get rows() {
        return (this.items || []).map((item) => ({
            ...item,
            timing: timingLabel(item),
            meta: [item.subType, item.status].filter(Boolean).join(' · '),
            hasTrip: Boolean(item.tripId)
        }));
    }

    get isEmpty() {
        return this.rows.length === 0;
    }

    handleOpenTrip(event) {
        this[NavigationMixin.Navigate]({
            type: 'standard__recordPage',
            attributes: {
                recordId: event.currentTarget.dataset.id,
                objectApiName: 'Trip__c',
                actionName: 'view'
            }
        });
    }
}

function timingLabel(item) {
    if (item.isPriority) {
        return 'On the priority list';
    }
    if (item.daysUntilPriority === null || item.daysUntilPriority === undefined) {
        return 'Add a priority start date';
    }
    if (item.daysUntilPriority === 0) {
        return 'Moves to priority today';
    }
    if (item.daysUntilPriority === 1) {
        return 'Moves to priority tomorrow';
    }
    if (item.daysUntilPriority > 1) {
        return `Moves to priority in ${item.daysUntilPriority} days`;
    }
    const overdue = Math.abs(item.daysUntilPriority);
    return overdue === 1 ? '1 day past the priority date' : `${overdue} days past the priority date`;
}