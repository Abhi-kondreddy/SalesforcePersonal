import { LightningElement, api } from 'lwc';
import { ShowToastEvent } from 'lightning/platformShowToastEvent';
import getSpendTypes from '@salesforce/apex/TripPlannerController.getSpendTypes';
import createSpendType from '@salesforce/apex/TripPlannerController.createSpendType';

export default class TripSpendTypeList extends LightningElement {
    @api recordId;
    types = [];
    typeName = '';
    open = false;
    saving = false;
    errorMessage;

    connectedCallback() {
        this.load();
    }

    get hasTypes() {
        return this.types.length > 0;
    }

    async load() {
        if (!this.recordId) {
            return;
        }
        try {
            this.types = await getSpendTypes({ tripId: this.recordId });
            this.errorMessage = undefined;
        } catch (error) {
            this.errorMessage = error?.body?.message || 'Unable to load spend types.';
        }
    }

    toggle() {
        this.open = !this.open;
    }

    handleName(event) {
        this.typeName = event.detail.value;
    }

    async save() {
        this.saving = true;
        try {
            await createSpendType({ tripId: this.recordId, typeName: this.typeName, budgetAmount: null });
            this.typeName = '';
            this.open = false;
            await this.load();
            this.dispatchEvent(
                new ShowToastEvent({ title: 'Spend type added', message: 'It is available on this trip only.', variant: 'success' })
            );
        } catch (error) {
            this.dispatchEvent(
                new ShowToastEvent({
                    title: 'Could not add the spend type',
                    message: error?.body?.message || 'Enter a name.',
                    variant: 'error'
                })
            );
        } finally {
            this.saving = false;
        }
    }
}