import { LightningElement, api } from 'lwc';
import LightningConfirm from 'lightning/confirm';
import getMasterList from '@salesforce/apex/ToDoController.getMasterList';
import graduateToPriority from '@salesforce/apex/ToDoController.graduateToPriority';
import cancelToDo from '@salesforce/apex/ToDoController.cancelToDo';

const TYPE_FILTERS = ['All', 'Fitness', 'Work', 'Travel', 'Personal', 'Content'];
const STATUS_FILTERS = ['All', 'New', 'Planned', 'Prioritized', 'In Progress', 'On Hold', 'Abandoned', 'Missed', 'Completed', 'Cancelled'];
const SEARCH_DELAY_MS = 300;

export default class TodoMasterList extends LightningElement {
    items = [];
    searchText = '';
    typeFilter = 'All';
    statusFilter = 'All';
    errorMessage;
    isLoading = false;

    connectedCallback() {
        this.refresh();
    }

    @api
    async refresh() {
        this.isLoading = true;
        this.errorMessage = undefined;
        try {
            this.items = await getMasterList({
                searchText: this.searchText,
                typeFilter: this.typeFilter === 'All' ? null : this.typeFilter,
                statusFilter: this.statusFilter === 'All' ? null : this.statusFilter
            });
        } catch (error) {
            this.errorMessage = error?.body?.message || error?.message || 'Unable to load to-dos.';
        } finally {
            this.isLoading = false;
        }
    }

    get typeFilters() {
        return TYPE_FILTERS.map((value) => ({
            value,
            className: value === this.typeFilter ? 'chip active' : 'chip'
        }));
    }

    get statusFilters() {
        return STATUS_FILTERS.map((value) => ({
            value,
            className: value === this.statusFilter ? 'chip active' : 'chip'
        }));
    }

    get rows() {
        return (this.items || []).map((item) => ({
            ...item,
            meta: [item.type, item.subType, item.priorityLevel].filter(Boolean).join(' · '),
            canGraduate: item.isPriority !== true && item.status !== 'Completed' && item.status !== 'Cancelled',
            canCancel: item.status !== 'Completed' && item.status !== 'Cancelled'
        }));
    }

    get isEmpty() {
        return !this.isLoading && this.rows.length === 0;
    }

    disconnectedCallback() {
        clearTimeout(this.searchTimer);
    }

    handleSearch(event) {
        this.searchText = event.target.value;
        clearTimeout(this.searchTimer);
        // eslint-disable-next-line @lwc/lwc/no-async-operation
        this.searchTimer = setTimeout(() => this.refresh(), SEARCH_DELAY_MS);
    }

    handleType(event) {
        this.typeFilter = event.currentTarget.dataset.value;
        this.refresh();
    }

    handleStatus(event) {
        this.statusFilter = event.currentTarget.dataset.value;
        this.refresh();
    }

    handleEdit(event) {
        const todo = this.findItem(event.currentTarget.dataset.id);
        this.dispatchEvent(new CustomEvent('edit', { detail: { todo } }));
    }

    async handleGraduate(event) {
        await this.runAction(() => graduateToPriority({ todoId: event.currentTarget.dataset.id }));
    }

    async handleCancel(event) {
        const todoId = event.currentTarget.dataset.id;
        const confirmed = await LightningConfirm.open({
            message: 'Cancel this to-do? It will be marked Cancelled.',
            label: 'Cancel to-do',
            theme: 'warning'
        });
        if (!confirmed) {
            return;
        }
        await this.runAction(() => cancelToDo({ todoId }));
    }

    findItem(recordId) {
        return (this.items || []).find((item) => item.recordId === recordId);
    }

    async runAction(action) {
        this.errorMessage = undefined;
        try {
            await action();
            await this.refresh();
            this.dispatchEvent(new CustomEvent('change'));
        } catch (error) {
            this.errorMessage = error?.body?.message || error?.message || 'Unable to update the to-do.';
        }
    }
}