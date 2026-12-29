import { createElement } from 'lwc';
import ContentPipelineBoard from 'c/contentPipelineBoard';
import getPipeline from '@salesforce/apex/ContentIdeaController.getPipeline';
import moveStage from '@salesforce/apex/ContentIdeaController.moveStage';
import setPriority from '@salesforce/apex/ContentIdeaController.setPriority';

jest.mock('@salesforce/apex/ContentIdeaController.getPipeline', () => ({ default: jest.fn() }), { virtual: true });
jest.mock('@salesforce/apex/ContentIdeaController.moveStage', () => ({ default: jest.fn() }), { virtual: true });
jest.mock('@salesforce/apex/ContentIdeaController.setPriority', () => ({ default: jest.fn() }), { virtual: true });
jest.mock('@salesforce/apex/ContentIdeaController.quickAddIdea', () => ({ default: jest.fn() }), { virtual: true });

const idea = (overrides) => ({
    recordId: 'a0X1',
    name: 'Bali vlog',
    format: 'Short',
    isPriority: false,
    isTerminal: false,
    daysInStage: 2,
    openTasks: 1,
    completedTasks: 1,
    ...overrides
});

const PIPELINE = {
    columns: [
        { value: 'Idea', label: 'Idea', count: 0, ideas: [] },
        { value: 'Scripting', label: 'Scripting', count: 1, ideas: [idea()] },
        { value: 'Prioritized', label: 'Prioritized', count: 0, ideas: [] }
    ]
};

const flush = async () => {
    for (let i = 0; i < 6; i++) {
        // eslint-disable-next-line no-await-in-loop
        await Promise.resolve();
    }
};

describe('c-content-pipeline-board', () => {
    afterEach(() => {
        while (document.body.firstChild) {
            document.body.removeChild(document.body.firstChild);
        }
        jest.clearAllMocks();
    });

    it('shows a tab per stage and opens the first stage with ideas', async () => {
        getPipeline.mockResolvedValue(PIPELINE);
        const element = createElement('c-content-pipeline-board', { is: ContentPipelineBoard });
        document.body.appendChild(element);
        await flush();

        const tabs = element.shadowRoot.querySelectorAll('lightning-tab');
        expect(tabs.length).toBe(3);
        expect(tabs[1].label).toBe('Scripting (1)');
        expect(element.shadowRoot.querySelector('lightning-tabset').activeTabValue).toBe('Scripting');

        const tile = element.shadowRoot.querySelector('lightning-tile');
        expect(tile.label).toBe('Bali vlog');
        expect(tile.href).toBe('/lightning/r/Content_Idea__c/a0X1/view');
        expect(tile.actions.map((action) => action.value)).toEqual(['priority', 'stage:Prioritized']);
        expect(element.shadowRoot.querySelector('lightning-progress-bar').value).toBe(50);
    });

    it('runs tile actions and reloads', async () => {
        getPipeline.mockResolvedValue(PIPELINE);
        setPriority.mockResolvedValue();
        moveStage.mockResolvedValue();
        const element = createElement('c-content-pipeline-board', { is: ContentPipelineBoard });
        document.body.appendChild(element);
        await flush();

        const tile = element.shadowRoot.querySelector('lightning-tile');
        tile.dispatchEvent(new CustomEvent('tileaction', { detail: { action: { value: 'priority' } } }));
        await flush();
        expect(setPriority).toHaveBeenCalledWith({ ideaId: 'a0X1', isPriority: true });

        tile.dispatchEvent(new CustomEvent('tileaction', { detail: { action: { value: 'stage:Prioritized' } } }));
        await flush();
        expect(moveStage).toHaveBeenCalledWith({ ideaId: 'a0X1', stage: 'Prioritized' });
        expect(getPipeline).toHaveBeenCalledTimes(3);
    });

    it('toggles archived ideas and the quick add form', async () => {
        getPipeline.mockResolvedValue(PIPELINE);
        const element = createElement('c-content-pipeline-board', { is: ContentPipelineBoard });
        document.body.appendChild(element);
        await flush();

        const buttons = element.shadowRoot.querySelectorAll('lightning-button');
        buttons[0].click();
        await flush();
        expect(getPipeline).toHaveBeenLastCalledWith({ includeClosed: true });

        element.shadowRoot.querySelector('.new-idea').click();
        await flush();
        expect(element.shadowRoot.querySelector('c-content-idea-quick-add')).not.toBeNull();
    });

    it('shows an error when the pipeline cannot load', async () => {
        getPipeline.mockRejectedValue({ body: { message: 'No access' } });
        const element = createElement('c-content-pipeline-board', { is: ContentPipelineBoard });
        document.body.appendChild(element);
        await flush();
        expect(element.shadowRoot.textContent).toContain('No access');
    });
});
