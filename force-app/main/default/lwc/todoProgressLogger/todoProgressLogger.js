import { api } from 'lwc';
import LightningModal from 'lightning/modal';
import logProgress from '@salesforce/apex/ToDoController.logProgress';

const STATUS_OPTIONS = [
    { label: 'In Progress', value: 'In Progress' },
    { label: 'Completed', value: 'Completed' },
    { label: 'Missed', value: 'Missed' },
    { label: 'On Hold', value: 'On Hold' }
];

function localTodayIso() {
    const now = new Date();
    const pad = (value) => String(value).padStart(2, '0');
    return `${now.getFullYear()}-${pad(now.getMonth() + 1)}-${pad(now.getDate())}`;
}

export default class TodoProgressLogger extends LightningModal {
    @api todoId;
    @api todoName;
    @api currentPercent;
    statusOptions = STATUS_OPTIONS;
    status = 'In Progress';
    reason = '';
    percent = 0;
    details = '';
    minutes;
    markComplete = false;
    errorMessage;
    isSaving = false;
    todayIso = localTodayIso();
    progressDate = this.todayIso;

    connectedCallback() {
        const starting = Number(this.currentPercent);
        this.percent = Number.isFinite(starting) ? starting : 0;
    }

    get header() {
        return this.todoName ? `Progress · ${this.todoName}` : 'Log progress';
    }

    get percentLabel() {
        return `${Math.round(Number(this.percent) || 0)}% complete`;
    }

    handleDate(event) {
        this.progressDate = event.detail.value;
    }

    handleStatus(event) {
        this.status = event.detail.value;
        this.markComplete = this.status === 'Completed';
    }

    handleReason(event) {
        this.reason = event.target.value;
    }

    handlePercent(event) {
        this.percent = Number(event.detail.value);
        if (this.percent >= 100) {
            this.status = 'Completed';
            this.markComplete = true;
        }
    }

    handleDetails(event) {
        this.details = event.target.value;
    }

    handleMinutes(event) {
        this.minutes = event.target.value === '' ? null : Number(event.target.value);
    }

    handleComplete(event) {
        this.markComplete = event.target.checked;
        if (this.markComplete) {
            this.status = 'Completed';
        } else if (this.status === 'Completed') {
            this.status = 'In Progress';
        }
    }

    handleCancel() {
        this.close();
    }

    async handleSave() {
        this.isSaving = true;
        this.errorMessage = undefined;
        try {
            await logProgress({
                todoId: this.todoId,
                progressPercent: Number(this.percent),
                details: this.details,
                timeSpentMinutes: this.minutes,
                markComplete: this.markComplete,
                progressDate: this.progressDate || null,
                status: this.status,
                reason: this.reason
            });
            this.close('saved');
        } catch (error) {
            this.errorMessage = error?.body?.message || error?.message || 'Unable to log progress.';
            this.isSaving = false;
        }
    }
}