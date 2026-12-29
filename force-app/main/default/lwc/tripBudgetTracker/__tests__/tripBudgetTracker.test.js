import { createElement } from 'lwc';
import TripBudgetTracker from 'c/tripBudgetTracker';
import getBudgetSummary from '@salesforce/apex/TripPlannerController.getBudgetSummary';

jest.mock(
    '@salesforce/apex/TripPlannerController.getBudgetSummary',
    () => {
        const { createApexTestWireAdapter } = require('@salesforce/sfdx-lwc-jest');
        return { default: createApexTestWireAdapter(jest.fn()) };
    },
    { virtual: true }
);
jest.mock('@salesforce/apex/TripPlannerController.createBudgetItem', () => ({ default: jest.fn() }), { virtual: true });
jest.mock('@salesforce/apex/TripPlannerController.createSpendType', () => ({ default: jest.fn() }), { virtual: true });

describe('c-trip-budget-tracker', () => {
    afterEach(() => {
        while (document.body.firstChild) {
            document.body.removeChild(document.body.firstChild);
        }
    });

    it('shows booked and spent for a spend type', async () => {
        const element = createElement('c-trip-budget-tracker', { is: TripBudgetTracker });
        element.recordId = 'a001';
        document.body.appendChild(element);
        getBudgetSummary.emit({
            totalBudget: 1000,
            totalBooked: 300,
            totalSpent: 50,
            budgetRemaining: 950,
            budgetUsedPercent: 0.8,
            byType: [{ spendType: 'Stay', budget: 400, booked: 300, spent: 0, remaining: 400 }],
            expenses: [{ Id: 'e1', Expense_Date__c: '2026-12-23', Amount__c: 50, Merchant__c: 'Market', Trip_Spend_Type__r: { Name: 'Stay' } }]
        });
        await Promise.resolve();
        expect(element.shadowRoot.textContent).toContain('Stay');
        expect(element.shadowRoot.textContent).toContain('Market');
        expect(element.shadowRoot.textContent).toContain('1% of budget spent');
    });
});
