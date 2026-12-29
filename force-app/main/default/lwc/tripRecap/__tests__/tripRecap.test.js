import { createElement } from 'lwc';
import TripRecap from 'c/tripRecap';
import getRecap from '@salesforce/apex/TripRecapController.getRecap';

jest.mock(
    '@salesforce/apex/TripRecapController.getRecap',
    () => {
        const { createApexTestWireAdapter } = require('@salesforce/sfdx-lwc-jest');
        return { default: createApexTestWireAdapter(jest.fn()) };
    },
    { virtual: true }
);

const RECAP = {
    status: 'Completed',
    isOver: true,
    days: 5,
    totalBudget: 50000,
    totalSpent: 56000,
    variance: -6000,
    budgetUsedPercent: 112,
    spendPerDay: 11200,
    placesVisited: 4,
    placesPlanned: 6,
    shotsDone: 3,
    shotsPlanned: 3,
    todosDone: 2,
    todosTotal: 4,
    bySpendType: [{ label: 'Stay', amount: 30000, share: 54 }],
    topExpenses: [{ Id: 'e1', Merchant__c: 'Hotel', Amount__c: 30000, Expense_Date__c: '2026-12-20', Spend_Type__c: 'Stay' }]
};

describe('c-trip-recap', () => {
    afterEach(() => {
        while (document.body.firstChild) {
            document.body.removeChild(document.body.firstChild);
        }
    });

    it('shows over-budget variance and completion progress', async () => {
        const element = createElement('c-trip-recap', { is: TripRecap });
        element.recordId = 'a001';
        document.body.appendChild(element);
        getRecap.emit(RECAP);
        await Promise.resolve();

        const text = element.shadowRoot.textContent;
        expect(text).toContain('Over budget by');
        expect(text).toContain('4 of 6');
        expect(text).not.toContain('appears once the trip ends');
        const badge = element.shadowRoot.querySelector('lightning-badge');
        expect(badge.label).toBe('112% of budget used');
        expect(element.shadowRoot.querySelector('lightning-datatable').data).toHaveLength(1);
    });

    it('notes when the trip is still under way', async () => {
        const element = createElement('c-trip-recap', { is: TripRecap });
        element.recordId = 'a001';
        document.body.appendChild(element);
        getRecap.emit({ ...RECAP, isOver: false, variance: 1000, bySpendType: [], topExpenses: [] });
        await Promise.resolve();

        const text = element.shadowRoot.textContent;
        expect(text).toContain('appears once the trip ends');
        expect(text).toContain('Under budget by');
        expect(text).toContain('No trip expenses logged.');
    });
});
