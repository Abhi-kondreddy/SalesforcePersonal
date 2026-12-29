import { createElement } from 'lwc';
import ContentIdeaTasks from 'c/contentIdeaTasks';
import getIdeaDetail from '@salesforce/apex/ContentIdeaController.getIdeaDetail';
import createTask from '@salesforce/apex/ContentIdeaController.createTask';
import moveStage from '@salesforce/apex/ContentIdeaController.moveStage';
import setPriority from '@salesforce/apex/ContentIdeaController.setPriority';

jest.mock('@salesforce/apex/ContentIdeaController.getIdeaDetail', () => ({ default: jest.fn() }), { virtual: true });
jest.mock('@salesforce/apex/ContentIdeaController.createTask', () => ({ default: jest.fn() }), { virtual: true });
jest.mock('@salesforce/apex/ContentIdeaController.moveStage', () => ({ default: jest.fn() }), { virtual: true });
jest.mock('@salesforce/apex/ContentIdeaController.setPriority', () => ({ default: jest.fn() }), { virtual: true });
jest.mock('lightning/uiRecordApi', () => ({ notifyRecordUpdateAvailable: jest.fn(() => Promise.resolve()) }), { virtual: true });

const DETAIL = {
    idea: { recordId: 'a0X1', name: 'Bali vlog', stage: 'Scripting', isPriority: false },
    totalMinutes: 95,
    completedCount: 1,
    totalCount: 2,
    stageOptions: [
        { label: 'Scripting', value: 'Scripting' },
        { label: 'Prioritized', value: 'Prioritized' }
    ],
    tasks: [{ recordId: 'a0T1', name: 'Write script', status: 'Completed' }],
    posts: [{ recordId: 'a0P1', title: 'Bali vlog', views: 500 }]
};

const flush = async () => {
    for (let i = 0; i < 6; i++) {
        // eslint-disable-next-line no-await-in-loop
        await Promise.resolve();
    }
};

const create = async () => {
    const element = createElement('c-content-idea-tasks', { is: ContentIdeaTasks });
    element.recordId = 'a0X1';
    document.body.appendChild(element);
    await flush();
    return element;
};

describe('c-content-idea-tasks', () => {
    afterEach(() => {
        while (document.body.firstChild) {
            document.body.removeChild(document.body.firstChild);
        }
        jest.clearAllMocks();
    });

    it('shows the stage path, progress, tasks, and posts', async () => {
        getIdeaDetail.mockResolvedValue(DETAIL);
        const element = await create();

        expect(element.shadowRoot.querySelector('lightning-progress-indicator').currentStep).toBe('Scripting');
        expect(element.shadowRoot.textContent).toContain('1 of 2 tasks done');
        expect(element.shadowRoot.textContent).toContain('1h 35m logged');
        const tables = element.shadowRoot.querySelectorAll('lightning-datatable');
        expect(tables.length).toBe(2);
        expect(tables[0].data[0].url).toBe('/lightning/r/To_Do__c/a0T1/view');
    });

    it('creates a task from the Create Task form', async () => {
        getIdeaDetail.mockResolvedValue(DETAIL);
        createTask.mockResolvedValue('a0T2');
        const element = await create();

        element.shadowRoot.querySelector('.create-task').click();
        await flush();
        element.shadowRoot.querySelector('.save-task').click();
        await flush();
        expect(createTask).not.toHaveBeenCalled();
        expect(element.shadowRoot.textContent).toContain('Add a task title.');

        const inputs = element.shadowRoot.querySelectorAll('lightning-input');
        const title = [...inputs].find((input) => input.label === 'Task title');
        title.value = 'Scout the beach';
        title.dispatchEvent(new CustomEvent('change'));
        const groups = element.shadowRoot.querySelectorAll('lightning-radio-group');
        groups[0].dispatchEvent(new CustomEvent('change', { detail: { value: 'Shoot' } }));
        groups[1].dispatchEvent(new CustomEvent('change', { detail: { value: 'High' } }));
        const priority = [...inputs].find((input) => input.type === 'checkbox');
        priority.checked = true;
        priority.dispatchEvent(new CustomEvent('change'));
        element.shadowRoot.querySelector('.save-task').click();
        await flush();

        expect(createTask).toHaveBeenCalledWith({
            input: {
                ideaId: 'a0X1',
                name: 'Scout the beach',
                description: '',
                subType: 'Shoot',
                priorityLevel: 'High',
                dueDate: null,
                moveToPriority: true
            }
        });
        expect(getIdeaDetail).toHaveBeenCalledTimes(2);
    });

    it('moves the stage and toggles priority', async () => {
        getIdeaDetail.mockResolvedValue(DETAIL);
        moveStage.mockResolvedValue();
        setPriority.mockResolvedValue();
        const element = await create();

        element.shadowRoot.querySelector('lightning-combobox').dispatchEvent(new CustomEvent('change', { detail: { value: 'Prioritized' } }));
        await flush();
        expect(moveStage).toHaveBeenCalledWith({ ideaId: 'a0X1', stage: 'Prioritized' });

        const toggle = [...element.shadowRoot.querySelectorAll('lightning-input')].find((input) => input.type === 'toggle');
        toggle.checked = true;
        toggle.dispatchEvent(new CustomEvent('change'));
        await flush();
        expect(setPriority).toHaveBeenCalledWith({ ideaId: 'a0X1', isPriority: true });
    });
});
