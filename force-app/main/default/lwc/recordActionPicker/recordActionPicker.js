import { api } from 'lwc';
import LightningModal from 'lightning/modal';

export default class RecordActionPicker extends LightningModal {
    @api label = 'Choose';
    @api confirmLabel = 'Save';
    @api options = [];

    selected;

    connectedCallback() {
        if (this.options?.length) {
            this.selected = this.options[0].value;
        }
    }

    get radioOptions() {
        return (this.options || []).map((option) => ({ label: option.label, value: option.value ?? '' }));
    }

    handleChange(event) {
        this.selected = event.detail.value;
    }

    handleCancel() {
        this.close(null);
    }

    handleConfirm() {
        this.close({ value: this.selected });
    }
}