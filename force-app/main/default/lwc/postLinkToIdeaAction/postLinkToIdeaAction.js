import { LightningElement, api } from 'lwc';
import { pickAndRun } from 'c/recordActionUtils';

export default class PostLinkToIdeaAction extends LightningElement {
    @api recordId;

    @api async invoke() {
        await pickAndRun(this, 'post.linkIdea', {
            label: 'Link to an idea',
            confirmLabel: 'Link',
            emptyMessage: 'There are no open ideas to link.'
        });
    }
}