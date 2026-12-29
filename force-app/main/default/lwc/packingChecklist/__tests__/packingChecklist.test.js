import { createElement } from 'lwc';
import PackingChecklist from 'c/packingChecklist';
import getPackingBoard from '@salesforce/apex/TripPlannerController.getPackingBoard';

jest.mock(
    '@salesforce/apex/TripPlannerController.getPackingBoard',
    () => {
        const { createApexTestWireAdapter } = require('@salesforce/sfdx-lwc-jest');
        return { default: createApexTestWireAdapter(jest.fn()) };
    },
    { virtual: true }
);
jest.mock('@salesforce/apex/TripPlannerController.copyPackingList', () => ({ default: jest.fn() }), { virtual: true });
jest.mock('@salesforce/apex/TripPlannerController.addPackingItem', () => ({ default: jest.fn() }), { virtual: true });
jest.mock('@salesforce/apex/TripPlannerController.setPacked', () => ({ default: jest.fn() }), { virtual: true });

describe('c-packing-checklist', () => {
    afterEach(() => {
        while (document.body.firstChild) {
            document.body.removeChild(document.body.firstChild);
        }
    });

    it('groups items and shows how many are packed', async () => {
        const element = createElement('c-packing-checklist', { is: PackingChecklist });
        element.recordId = 'a001';
        document.body.appendChild(element);
        getPackingBoard.emit({
            items: [
                { Id: 'i1', Name: 'Passport', Category__c: 'Documents', Is_Packed__c: true },
                { Id: 'i2', Name: 'Shirt', Category__c: 'Clothes', Is_Packed__c: false }
            ],
            copySources: [{ Id: 'a000', Name: 'Goa' }]
        });
        await Promise.resolve();
        const text = element.shadowRoot.textContent;
        expect(text).toContain('Documents');
        expect(text).toContain('Clothes');
        expect(text).toContain('1 / 2 packed');
    });
});
