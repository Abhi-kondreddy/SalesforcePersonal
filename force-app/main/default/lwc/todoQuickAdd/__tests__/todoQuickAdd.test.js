import { createElement } from 'lwc';
import TodoQuickAdd from 'c/todoQuickAdd';
import createToDo from '@salesforce/apex/ToDoController.createToDo';

jest.mock('@salesforce/apex/ToDoController.createToDo', () => ({ default: jest.fn() }), { virtual: true });
jest.mock('@salesforce/apex/ToDoController.updateToDo', () => ({ default: jest.fn() }), { virtual: true });

describe('c-todo-quick-add', () => {
    afterEach(() => {
        while (document.body.firstChild) {
            document.body.removeChild(document.body.firstChild);
        }
        jest.clearAllMocks();
    });

    it('asks for a title before saving', async () => {
        const element = createElement('c-todo-quick-add', { is: TodoQuickAdd });
        document.body.appendChild(element);
        await Promise.resolve();

        element.shadowRoot.querySelector('.save').click();
        await Promise.resolve();
        expect(element.shadowRoot.textContent).toContain('Add a title and choose a type.');
        expect(createToDo).not.toHaveBeenCalled();
    });

    it('shows the travel priority date after choosing Travel', async () => {
        const element = createElement('c-todo-quick-add', { is: TodoQuickAdd });
        document.body.appendChild(element);
        await Promise.resolve();

        const travel = [...element.shadowRoot.querySelectorAll('button')].find((button) => button.textContent === 'Travel');
        travel.click();
        await Promise.resolve();

        const labels = [...element.shadowRoot.querySelectorAll('lightning-input')].map((input) => input.label);
        expect(labels).toContain('Priority start date');
        expect(element.shadowRoot.textContent).toContain('Booking');

        const title = element.shadowRoot.querySelector('lightning-input');
        title.value = 'Book hotel';
        title.dispatchEvent(new CustomEvent('change'));
        element.shadowRoot.querySelector('.save').click();
        await Promise.resolve();
        expect(element.shadowRoot.textContent).toContain('priority start date');
        expect(createToDo).not.toHaveBeenCalled();
    });
});
