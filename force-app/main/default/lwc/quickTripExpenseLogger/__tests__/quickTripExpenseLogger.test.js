import { createElement } from 'lwc';
import QuickTripExpenseLogger from 'c/quickTripExpenseLogger';
import getLoggerContext from '@salesforce/apex/TripPlannerController.getLoggerContext';
import getSpendTypes from '@salesforce/apex/TripPlannerController.getSpendTypes';

jest.mock(
    '@salesforce/apex/TripPlannerController.getLoggerContext',
    () => {
        const { createApexTestWireAdapter } = require('@salesforce/sfdx-lwc-jest');
        return { default: createApexTestWireAdapter(jest.fn()) };
    },
    { virtual: true }
);
jest.mock('@salesforce/apex/TripPlannerController.logTripExpense', () => ({ default: jest.fn() }), { virtual: true });
jest.mock('@salesforce/apex/TripPlannerController.getSpendTypes', () => ({ default: jest.fn() }), { virtual: true });
jest.mock('@salesforce/apex/TripPlannerController.createSpendType', () => ({ default: jest.fn() }), { virtual: true });

describe('c-quick-trip-expense-logger', () => {
    afterEach(() => {
        while (document.body.firstChild) {
            document.body.removeChild(document.body.firstChild);
        }
    });

    it('shows spend types for the selected trip', async () => {
        getSpendTypes.mockResolvedValue([{ Name: 'Visas' }, { Name: 'SIM card' }]);
        const element = createElement('c-quick-trip-expense-logger', { is: QuickTripExpenseLogger });
        document.body.appendChild(element);
        getLoggerContext.emit({
            trips: [{ Id: 'a001', Name: 'Kyoto', Destination__c: 'Kyoto' }],
            categories: [],
            paymentMethods: ['UPI'],
            spendTypes: ['Food', 'Stay']
        });
        await Promise.resolve();
        await Promise.resolve();
        expect(element.shadowRoot.textContent).toContain('Spend types for Kyoto · Kyoto');
        expect(element.shadowRoot.textContent).toContain('Visas');
        expect(element.shadowRoot.textContent).toContain('SIM card');
        expect(element.shadowRoot.textContent).not.toContain('Food');
    });

    it('locks to the record page trip and defaults the date to the local day', async () => {
        jest.useFakeTimers({ now: new Date(2026, 11, 24, 1, 30) });
        getSpendTypes.mockResolvedValue([{ Name: 'Food' }]);
        const element = createElement('c-quick-trip-expense-logger', { is: QuickTripExpenseLogger });
        element.recordId = 'a0J000000000001';
        document.body.appendChild(element);
        jest.useRealTimers();
        await Promise.resolve();

        expect(element.recordId).toBe('a0J000000000001');
        expect(element.tripId).toBe('a0J000000000001');
        expect(getSpendTypes).toHaveBeenCalledWith({ tripId: 'a0J000000000001' });
        Array.from(element.shadowRoot.querySelectorAll('lightning-button'))
            .find((button) => button.label === 'Add a note')
            .click();
        await Promise.resolve();
        const dateInput = Array.from(element.shadowRoot.querySelectorAll('lightning-input')).find((input) => input.type === 'date');
        expect(dateInput.value).toBe('2026-12-24');
    });
});
