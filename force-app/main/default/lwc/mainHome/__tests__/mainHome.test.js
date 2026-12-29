import { createElement } from 'lwc';
import MainHome from 'c/mainHome';
import getHomeSnapshot from '@salesforce/apex/ToDoController.getHomeSnapshot';

jest.mock('@salesforce/apex/ToDoController.getHomeSnapshot', () => ({ default: jest.fn() }), { virtual: true });
jest.mock('@salesforce/apex/ToDoController.getMasterList', () => ({ default: jest.fn() }), { virtual: true });
jest.mock('@salesforce/apex/ToDoController.graduateToPriority', () => ({ default: jest.fn() }), { virtual: true });
jest.mock('@salesforce/apex/ToDoController.cancelToDo', () => ({ default: jest.fn() }), { virtual: true });
jest.mock('@salesforce/apex/ToDoController.updateToDo', () => ({ default: jest.fn() }), { virtual: true });
jest.mock('@salesforce/apex/ToDoController.createToDo', () => ({ default: jest.fn() }), { virtual: true });
jest.mock('@salesforce/apex/ToDoController.logProgress', () => ({ default: jest.fn() }), { virtual: true });
jest.mock('@salesforce/apex/ExpenseTrackerController.getTrackerSnapshot', () => ({ default: jest.fn() }), { virtual: true });
jest.mock('@salesforce/apex/ExpenseTrackerController.logExpense', () => ({ default: jest.fn() }), { virtual: true });
jest.mock('@salesforce/apex/ExpenseTrackerController.deleteExpense', () => ({ default: jest.fn() }), { virtual: true });
jest.mock('@salesforce/apex/FitnessTrackerController.getTrackerSnapshot', () => ({ default: jest.fn() }), { virtual: true });
jest.mock('@salesforce/apex/FitnessTrackerController.createFoodCategory', () => ({ default: jest.fn() }), { virtual: true });
jest.mock('@salesforce/apex/FitnessTrackerController.createFoodItem', () => ({ default: jest.fn() }), { virtual: true });
jest.mock('@salesforce/apex/FitnessTrackerController.logFood', () => ({ default: jest.fn() }), { virtual: true });
jest.mock('@salesforce/apex/FitnessTrackerController.logAdhocFood', () => ({ default: jest.fn() }), { virtual: true });
jest.mock('@salesforce/apex/FitnessTrackerController.logCardio', () => ({ default: jest.fn() }), { virtual: true });
jest.mock('@salesforce/apex/FitnessTrackerController.logExercise', () => ({ default: jest.fn() }), { virtual: true });
jest.mock('@salesforce/apex/FitnessTrackerController.logWeight', () => ({ default: jest.fn() }), { virtual: true });
jest.mock(
    'lightning/modal',
    () => {
        const { LightningElement } = require('lwc');
        class LightningModal extends LightningElement {
            static open() {
                return Promise.resolve();
            }
            close() {}
        }
        return { __esModule: true, default: LightningModal };
    },
    { virtual: true }
);

const SNAPSHOT = {
    snapshotDate: '2026-12-23',
    userName: 'Abhi',
    priorityCount: 2,
    needsUpdateCount: 1,
    fitnessCompletedCount: 1,
    fitnessTotalCount: 4,
    priorityItems: [
        {
            recordId: 'a01',
            name: 'Learn Apex',
            type: 'Work',
            subType: 'Learning',
            priorityLevel: 'High',
            needsUpdate: true,
            loggedToday: false,
            progressPercent: 20
        }
    ],
    fitnessItems: [
        {
            recordId: 'a02',
            subType: 'Cardio',
            status: 'In Progress',
            actualValue: 10,
            targetValue: 30,
            unit: 'min'
        }
    ],
    travelItems: []
};

async function flush() {
    await Promise.resolve();
    await Promise.resolve();
    await Promise.resolve();
}

describe('c-main-home', () => {
    afterEach(() => {
        while (document.body.firstChild) {
            document.body.removeChild(document.body.firstChild);
        }
        jest.clearAllMocks();
    });

    it('shows shortcuts and today fitness and priority', async () => {
        getHomeSnapshot.mockResolvedValue(SNAPSHOT);
        const element = createElement('c-main-home', { is: MainHome });
        document.body.appendChild(element);
        await flush();

        const text = element.shadowRoot.textContent;
        expect(text).toContain('Abhi');
        expect(text).toContain('Add Expense');
        expect(text).toContain('Log Food');
        expect(text).toContain('Log Workout');
        expect(text).toContain('1/4');
        expect(text).toContain('Needs an update');
        const fitness = element.shadowRoot.querySelector('c-fitness-daily-todos');
        const board = element.shadowRoot.querySelector('c-priority-board');
        expect(fitness.items[0].subType).toBe('Cardio');
        expect(board.items[0].name).toBe('Learn Apex');
        expect(board.shadowRoot.textContent).toContain('Needs update');
    });

    it('opens the priority list from the segment', async () => {
        getHomeSnapshot.mockResolvedValue(SNAPSHOT);
        const element = createElement('c-main-home', { is: MainHome });
        document.body.appendChild(element);
        await flush();

        const priority = [...element.shadowRoot.querySelectorAll('button')].find((button) => button.textContent === 'Priority');
        priority.click();
        await flush();
        const board = element.shadowRoot.querySelector('c-priority-board');
        expect(board.shadowRoot.textContent).toContain('Log progress');
        expect(board.shadowRoot.textContent).toContain('Learn Apex');
    });
});
