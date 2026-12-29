import { LightningElement, api, wire } from 'lwc';
import { refreshApex } from '@salesforce/apex';
import { RefreshEvent, registerRefreshHandler, unregisterRefreshHandler } from 'lightning/refresh';
import { ShowToastEvent } from 'lightning/platformShowToastEvent';
import getToDos from '@salesforce/apex/TripPlannerController.getToDos';
import addToDo from '@salesforce/apex/TripPlannerController.addToDo';
import setToDoStatus from '@salesforce/apex/TripPlannerController.setToDoStatus';

export default class TripToDoList extends LightningElement {
    @api recordId;
    items = [];
    errorMessage;
    wiredResult;
    toDoName = '';
    dueDate = '';
    saving = false;

    connectedCallback() {
        this.refreshHandlerId = registerRefreshHandler(this, this.reloadFromPage);
    }

    disconnectedCallback() {
        unregisterRefreshHandler(this.refreshHandlerId);
    }

    reloadFromPage() {
        return this.wiredResult ? refreshApex(this.wiredResult) : Promise.resolve();
    }

    @wire(getToDos, { tripId: '$recordId' })
    wiredToDos(result) {
        this.wiredResult = result;
        const { data, error } = result;
        if (data) {
            this.items = data.map((row) => ({
                ...row,
                done: row.Status__c === 'Completed',
                meta: [row.Due_Date__c, row.Description__c].filter(Boolean).join(' · ')
            }));
            this.errorMessage = undefined;
        } else if (error) {
            this.errorMessage = error?.body?.message || 'Unable to load to-dos.';
        }
    }

    get hasItems() {
        return this.items.length > 0;
    }

    handleName(event) {
        this.toDoName = event.detail.value;
    }

    handleDate(event) {
        this.dueDate = event.detail.value;
    }

    async addItem() {
        this.saving = true;
        try {
            await addToDo({
                tripId: this.recordId,
                toDoName: this.toDoName,
                dueDate: this.dueDate || null
            });
            this.toDoName = '';
            this.dueDate = '';
            await refreshApex(this.wiredResult);
            this.dispatchEvent(new RefreshEvent());
        } catch (error) {
            this.toast(error?.body?.message || 'Enter a name.');
        } finally {
            this.saving = false;
        }
    }

    async toggle(event) {
        const toDoId = event.target.dataset.id;
        const done = event.target.checked;
        try {
            await setToDoStatus({ toDoId, status: done ? 'Done' : 'Open' });
            await refreshApex(this.wiredResult);
            this.dispatchEvent(new RefreshEvent());
        } catch (error) {
            event.target.checked = !done;
            this.toast(error?.body?.message || 'Try again.');
        }
    }

    toast(message) {
        this.dispatchEvent(new ShowToastEvent({ title: 'Could not save the to-do', message, variant: 'error' }));
    }
}