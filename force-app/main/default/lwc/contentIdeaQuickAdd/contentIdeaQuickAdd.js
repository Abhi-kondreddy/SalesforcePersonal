import { LightningElement } from 'lwc';
import quickAddIdea from '@salesforce/apex/ContentIdeaController.quickAddIdea';

const FORMATS = ['Long Video', 'Short', 'Reel', 'Carousel', 'Story', 'Photo', 'Live'];

export default class ContentIdeaQuickAdd extends LightningElement {
    name = '';
    hook = '';
    format = 'Long Video';
    errorMessage;
    isSaving = false;

    get formatOptions() {
        return FORMATS.map((value) => ({ label: value, value }));
    }

    handleName(event) {
        this.name = event.target.value;
    }

    handleHook(event) {
        this.hook = event.target.value;
    }

    handleFormat(event) {
        this.format = event.detail.value;
    }

    async handleSave() {
        this.errorMessage = undefined;
        if (!this.name || !this.name.trim()) {
            this.errorMessage = 'Add a working title.';
            return;
        }
        this.isSaving = true;
        try {
            const recordId = await quickAddIdea({ name: this.name.trim(), format: this.format, hook: this.hook });
            this.name = '';
            this.hook = '';
            this.dispatchEvent(new CustomEvent('saved', { detail: { recordId } }));
        } catch (error) {
            this.errorMessage = error?.body?.message || error?.message || 'Unable to save the idea.';
        } finally {
            this.isSaving = false;
        }
    }
}