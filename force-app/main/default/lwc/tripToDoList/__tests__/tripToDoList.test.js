import { createElement } from 'lwc';
import TripToDoList from 'c/tripToDoList';
import getToDos from '@salesforce/apex/TripPlannerController.getToDos';

jest.mock(
    '@salesforce/apex/TripPlannerController.getToDos',
    () => {
        const { createApexTestWireAdapter } = require('@salesforce/sfdx-lwc-jest');
        return { default: createApexTestWireAdapter(jest.fn()) };
    },
    { virtual: true }
);
jest.mock('@salesforce/apex/TripPlannerController.addToDo', () => ({ default: jest.fn() }), { virtual: true });
jest.mock('@salesforce/apex/TripPlannerController.setToDoStatus', () => ({ default: jest.fn() }), { virtual: true });

describe('c-trip-to-do-list', () => {
    afterEach(() => {
        while (document.body.firstChild) {
            document.body.removeChild(document.body.firstChild);
        }
    });

    it('lists to-dos for the trip', async () => {
        const element = createElement('c-trip-to-do-list', { is: TripToDoList });
        element.recordId = 'a001';
        document.body.appendChild(element);
        getToDos.emit([{ Id: 't1', Name: 'Buy SIM', Status__c: 'New', Due_Date__c: '2026-12-23', Description__c: null }]);
        await Promise.resolve();
        const labels = [...element.shadowRoot.querySelectorAll('lightning-input')].map((input) => input.label);
        expect(labels).toContain('Buy SIM');
    });
});
