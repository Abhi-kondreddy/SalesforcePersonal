import { LightningElement, wire } from 'lwc';
import { registerRefreshHandler, unregisterRefreshHandler } from 'lightning/refresh';
import { refreshApex } from '@salesforce/apex';
import { ShowToastEvent } from 'lightning/platformShowToastEvent';
import getSchedule from '@salesforce/apex/ContentCalendarController.getSchedule';
import saveDates from '@salesforce/apex/ContentCalendarController.saveDates';

const COLUMNS = [
    { label: 'Publish date', fieldName: 'publishDate', type: 'date-local', editable: true, initialWidth: 140 },
    { label: 'When', fieldName: 'whenLabel', cellAttributes: { class: { fieldName: 'whenClass' } }, initialWidth: 120 },
    {
        label: 'Idea',
        fieldName: 'url',
        type: 'url',
        typeAttributes: { label: { fieldName: 'name' }, target: '_self' }
    },
    { label: 'Stage', fieldName: 'stage', initialWidth: 120 },
    { label: 'Format', fieldName: 'format', initialWidth: 120 },
    { label: 'Open tasks', fieldName: 'openTasks', type: 'number', initialWidth: 110, cellAttributes: { alignment: 'left' } }
];

function localIsoDate(date) {
    const pad = (value) => String(value).padStart(2, '0');
    return `${date.getFullYear()}-${pad(date.getMonth() + 1)}-${pad(date.getDate())}`;
}

export default class ContentCalendar extends LightningElement {
    columns = COLUMNS;
    clientDate = localIsoDate(new Date());
    schedule;
    draftValues = [];
    errorMessage;
    saving = false;
    wiredSchedule;

    connectedCallback() {
        this.refreshHandlerId = registerRefreshHandler(this, this.reloadFromPage);
    }

    disconnectedCallback() {
        unregisterRefreshHandler(this.refreshHandlerId);
    }

    reloadFromPage() {
        return this.wiredSchedule ? refreshApex(this.wiredSchedule) : Promise.resolve();
    }

    @wire(getSchedule, { clientDate: '$clientDate' })
    handleSchedule(result) {
        this.wiredSchedule = result;
        if (result.data) {
            this.schedule = result.data;
            this.errorMessage = undefined;
        } else if (result.error) {
            this.schedule = undefined;
            this.errorMessage = result.error?.body?.message || 'Unable to load the publishing calendar.';
        }
    }

    get rows() {
        return (this.schedule?.rows || []).map((row) => ({
            ...row,
            url: `/lightning/r/Content_Idea__c/${row.id}/view`,
            whenClass: row.daysLeft < 0 ? 'slds-text-color_error' : row.daysLeft <= 1 ? 'slds-text-color_success' : ''
        }));
    }

    get hasRows() {
        return this.rows.length > 0;
    }

    get overdueLabel() {
        return `${this.schedule.overdueCount} late`;
    }

    get overdueClass() {
        return this.schedule.overdueCount > 0 ? 'slds-theme_error' : '';
    }

    get thisWeekLabel() {
        return `${this.schedule.thisWeekCount} due this week`;
    }

    get unscheduledLabel() {
        return `${this.schedule.unscheduledCount} in progress without a date`;
    }

    get cadenceLabel() {
        return `${this.schedule.postedLast28Days} posted in the last 4 weeks · ${this.schedule.scheduledNext28Days} scheduled for the next 4`;
    }

    async handleSave(event) {
        const changes = event.detail.draftValues.map((draft) => ({
            Id: draft.id,
            Target_Publish_Date__c: draft.publishDate || null
        }));
        this.saving = true;
        try {
            await saveDates({ changes });
            this.draftValues = [];
            this.dispatchEvent(new ShowToastEvent({ title: 'Publish dates updated', variant: 'success' }));
            await refreshApex(this.wiredSchedule);
        } catch (error) {
            this.dispatchEvent(
                new ShowToastEvent({ title: 'Could not save', message: error?.body?.message || 'Try again.', variant: 'error' })
            );
        } finally {
            this.saving = false;
        }
    }

    handleRefresh() {
        refreshApex(this.wiredSchedule);
    }
}