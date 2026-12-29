import { LightningElement, api } from 'lwc';
import LightningConfirm from 'lightning/confirm';
import { runAction } from 'c/recordActionUtils';

export default class IdeaDropIdeaAction extends LightningElement {
    @api recordId;

    @api async invoke() {
        const confirmed = await LightningConfirm.open({
            label: 'Drop this idea?',
            message: 'It moves to Dropped and leaves the pipeline board.',
            theme: 'warning'
        });
        if (confirmed) {
            await runAction(this, 'idea.drop');
        }
    }
}