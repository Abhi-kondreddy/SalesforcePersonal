import { createElement } from 'lwc';
import TripSpendTypeList from 'c/tripSpendTypeList';
import getSpendTypes from '@salesforce/apex/TripPlannerController.getSpendTypes';

jest.mock('@salesforce/apex/TripPlannerController.getSpendTypes', () => ({ default: jest.fn() }), { virtual: true });
jest.mock('@salesforce/apex/TripPlannerController.createSpendType', () => ({ default: jest.fn() }), { virtual: true });

describe('c-trip-spend-type-list', () => {
    afterEach(() => {
        while (document.body.firstChild) {
            document.body.removeChild(document.body.firstChild);
        }
    });

    it('lists spend types for the trip', async () => {
        getSpendTypes.mockResolvedValue([
            { Id: 'a1', Name: 'Transport' },
            { Id: 'a2', Name: 'Visas' }
        ]);
        const element = createElement('c-trip-spend-type-list', { is: TripSpendTypeList });
        element.recordId = 'a001';
        document.body.appendChild(element);
        await Promise.resolve();
        await Promise.resolve();
        const text = element.shadowRoot.textContent;
        expect(text).toContain('Transport');
        expect(text).toContain('Visas');
    });
});
