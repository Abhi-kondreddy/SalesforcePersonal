import { LightningElement, api } from 'lwc';
import { pickAndRun } from 'c/recordActionUtils';

export default class IdeaLinkPostedVideoAction extends LightningElement {
    @api recordId;

    @api async invoke() {
        await pickAndRun(this, 'idea.linkPost', {
            label: 'Link a posted video',
            confirmLabel: 'Link',
            emptyMessage: 'Every live post is already linked to an idea.'
        });
    }
}