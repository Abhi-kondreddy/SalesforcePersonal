import { LightningElement, api, wire } from 'lwc';
import { getObjectInfo, getPicklistValuesByRecordType } from 'lightning/uiObjectInfoApi';
import TODO_OBJECT from '@salesforce/schema/To_Do__c';
import createToDo from '@salesforce/apex/ToDoController.createToDo';
import updateToDo from '@salesforce/apex/ToDoController.updateToDo';

const FALLBACK_TYPES = [
    { label: 'Fitness', value: 'Fitness' },
    { label: 'Work', value: 'Work' },
    { label: 'Travel', value: 'Travel' },
    { label: 'Personal', value: 'Personal' }
];

const FALLBACK_SUBTYPES = {
    Fitness: ['Calories', 'Protein', 'Cardio', 'Exercise'],
    Work: ['Learning', 'Project'],
    Travel: ['Booking', 'Planning', 'Packing'],
    Personal: ['Errand']
};

const FALLBACK_LEVELS = [
    { label: 'High', value: 'High' },
    { label: 'Medium', value: 'Medium' },
    { label: 'Low', value: 'Low' }
];

const FALLBACK_STATUSES = ['New', 'Planned', 'Prioritized', 'In Progress', 'On Hold', 'Abandoned', 'Missed', 'Completed', 'Cancelled'].map(
    (value) => ({ label: value, value })
);

export default class TodoQuickAdd extends LightningElement {
    @api recordId;
    editingId;
    recordTypeId;
    subtypeField;
    typeOptions = FALLBACK_TYPES;
    levelOptions = FALLBACK_LEVELS;
    statusOptions = FALLBACK_STATUSES;

    name = '';
    description = '';
    type = '';
    subType = '';
    dueDate = '';
    priorityLevel = '';
    priorityStartDate = '';
    tripId = null;
    status = 'New';
    moveToPriority = false;
    errorMessage;
    isSaving = false;

    @api
    get todo() {
        return this._todo;
    }

    set todo(value) {
        this._todo = value;
        if (!value) {
            return;
        }
        this.editingId = value.recordId;
        this.name = value.name || '';
        this.description = value.description || '';
        this.type = value.type || '';
        this.subType = value.subType || '';
        this.dueDate = value.dueDate || '';
        this.priorityLevel = value.priorityLevel || '';
        this.priorityStartDate = value.priorityStartDate || '';
        this.tripId = value.tripId || null;
        this.status = value.status || 'New';
        this.moveToPriority = false;
    }

    @wire(getObjectInfo, { objectApiName: TODO_OBJECT })
    wiredObject({ data }) {
        if (data) {
            this.recordTypeId = data.defaultRecordTypeId;
        }
    }

    @wire(getPicklistValuesByRecordType, { objectApiName: TODO_OBJECT, recordTypeId: '$recordTypeId' })
    wiredPicklists({ data }) {
        if (!data) {
            return;
        }
        const fields = data.picklistFieldValues;
        this.typeOptions = fields.Type__c.values;
        this.levelOptions = fields.Priority_Level__c.values;
        this.statusOptions = fields.Status__c.values;
        this.subtypeField = fields.Sub_Type__c;
    }

    get activeId() {
        return this.editingId || this.recordId;
    }

    get isEdit() {
        return Boolean(this.activeId);
    }

    get isTravel() {
        return this.type === 'Travel';
    }

    get heading() {
        return this.isEdit ? 'Edit to-do' : 'Add a to-do';
    }

    get saveLabel() {
        return this.isEdit ? 'Save' : 'Add to-do';
    }

    get subTypeOptions() {
        if (!this.type) {
            return [];
        }
        if (this.subtypeField) {
            const controllerIndex = this.subtypeField.controllerValues[this.type];
            return this.subtypeField.values.filter((option) => option.validFor.includes(controllerIndex));
        }
        return (FALLBACK_SUBTYPES[this.type] || []).map((value) => ({ label: value, value }));
    }

    handleName(event) {
        this.name = event.target.value;
    }

    handleDescription(event) {
        this.description = event.target.value;
    }

    handleType(event) {
        this.type = event.currentTarget.dataset.value;
        if (!this.subTypeOptions.some((option) => option.value === this.subType)) {
            this.subType = '';
        }
    }

    handleSubType(event) {
        this.subType = event.currentTarget.dataset.value;
    }

    handleDueDate(event) {
        this.dueDate = event.target.value;
    }

    handleLevel(event) {
        this.priorityLevel = event.currentTarget.dataset.value;
    }

    handleStartDate(event) {
        this.priorityStartDate = event.target.value;
    }

    handleTrip(event) {
        this.tripId = event.detail.recordId;
    }

    handleStatus(event) {
        this.status = event.detail.value;
    }

    handlePriorityToggle(event) {
        this.moveToPriority = event.target.checked;
    }

    get typeButtons() {
        return this.typeOptions.map((option) => ({
            ...option,
            className: option.value === this.type ? 'chip active' : 'chip'
        }));
    }

    get subTypeButtons() {
        return this.subTypeOptions.map((option) => ({
            ...option,
            className: option.value === this.subType ? 'chip active' : 'chip'
        }));
    }

    get levelButtons() {
        return this.levelOptions.map((option) => ({
            ...option,
            className: option.value === this.priorityLevel ? 'chip active' : 'chip'
        }));
    }

    async handleSave() {
        this.errorMessage = undefined;
        if (!this.name || !this.name.trim() || !this.type) {
            this.errorMessage = 'Add a title and choose a type.';
            return;
        }
        if (this.isTravel && !this.moveToPriority && !this.priorityStartDate && !this.isEdit) {
            this.errorMessage = 'Travel to-dos need a priority start date, or move the item to Priority now.';
            return;
        }
        this.isSaving = true;
        const input = {
            recordId: this.activeId,
            name: this.name,
            description: this.description,
            type: this.type,
            subType: this.subType,
            status: this.isEdit ? this.status : null,
            priorityLevel: this.priorityLevel,
            dueDate: this.dueDate || null,
            priorityStartDate: this.priorityStartDate || null,
            tripId: this.tripId || null,
            moveToPriority: this.moveToPriority
        };
        try {
            if (this.isEdit) {
                await updateToDo({ input });
            } else {
                await createToDo({ input });
            }
            this.dispatchEvent(new CustomEvent('saved'));
        } catch (error) {
            this.errorMessage = error?.body?.message || error?.message || 'Unable to save the to-do.';
        } finally {
            this.isSaving = false;
        }
    }
}