import { createElement } from 'lwc';
import TodoMasterList from 'c/todoMasterList';
import LightningConfirm from 'lightning/confirm';
import getMasterList from '@salesforce/apex/ToDoController.getMasterList';
import cancelToDo from '@salesforce/apex/ToDoController.cancelToDo';

jest.mock('@salesforce/apex/ToDoController.getMasterList', () => ({ default: jest.fn() }), { virtual: true });
jest.mock('@salesforce/apex/ToDoController.graduateToPriority', () => ({ default: jest.fn() }), { virtual: true });
jest.mock('@salesforce/apex/ToDoController.cancelToDo', () => ({ default: jest.fn() }), { virtual: true });
jest.mock('lightning/confirm', () => ({ __esModule: true, default: { open: jest.fn() } }));

const ITEMS = [{ recordId: 'a01', name: 'Renew passport', status: 'New', type: 'Personal', isPriority: false }];

const flush = async () => {
    await Promise.resolve();
    await Promise.resolve();
};

function mount() {
    const element = createElement('c-todo-master-list', { is: TodoMasterList });
    document.body.appendChild(element);
    return element;
}

function cancelButton(element) {
    return Array.from(element.shadowRoot.querySelectorAll('button')).find((button) => button.textContent === 'Cancel');
}

describe('c-todo-master-list', () => {
    beforeEach(() => {
        getMasterList.mockResolvedValue(ITEMS);
        cancelToDo.mockResolvedValue(null);
    });

    afterEach(() => {
        while (document.body.firstChild) {
            document.body.removeChild(document.body.firstChild);
        }
        jest.clearAllMocks();
        jest.useRealTimers();
    });

    it('does not cancel when the user dismisses the confirmation', async () => {
        LightningConfirm.open.mockResolvedValue(false);
        const element = mount();
        await flush();

        cancelButton(element).click();
        await flush();

        expect(LightningConfirm.open).toHaveBeenCalledTimes(1);
        expect(cancelToDo).not.toHaveBeenCalled();
    });

    it('cancels after the user confirms', async () => {
        LightningConfirm.open.mockResolvedValue(true);
        const element = mount();
        await flush();

        cancelButton(element).click();
        await flush();

        expect(cancelToDo).toHaveBeenCalledWith({ todoId: 'a01' });
    });

    it('waits for typing to pause before searching', async () => {
        jest.useFakeTimers();
        const element = mount();
        await flush();
        getMasterList.mockClear();

        const search = element.shadowRoot.querySelector('lightning-input');
        ['p', 'pa', 'pas'].forEach((value) => {
            search.value = value;
            search.dispatchEvent(new CustomEvent('change'));
        });
        expect(getMasterList).not.toHaveBeenCalled();

        jest.advanceTimersByTime(300);
        expect(getMasterList).toHaveBeenCalledTimes(1);
        expect(getMasterList).toHaveBeenCalledWith({ searchText: 'pas', typeFilter: null, statusFilter: null });
    });
});
