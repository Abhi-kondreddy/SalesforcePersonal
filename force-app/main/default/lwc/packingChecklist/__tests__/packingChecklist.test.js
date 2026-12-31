import { createElement } from 'lwc';
import PackingChecklist from 'c/packingChecklist';
import getPackingBoard from '@salesforce/apex/TripPlannerController.getPackingBoard';
import addPackingLists from '@salesforce/apex/TripPlannerController.addPackingLists';

jest.mock(
    '@salesforce/apex/TripPlannerController.getPackingBoard',
    () => {
        const { createApexTestWireAdapter } = require('@salesforce/sfdx-lwc-jest');
        return { default: createApexTestWireAdapter(jest.fn()) };
    },
    { virtual: true }
);
jest.mock('@salesforce/apex/TripPlannerController.addPackingLists', () => ({ default: jest.fn() }), { virtual: true });
jest.mock('@salesforce/apex/TripPlannerController.addPackingItem', () => ({ default: jest.fn() }), { virtual: true });
jest.mock('@salesforce/apex/TripPlannerController.setPacked', () => ({ default: jest.fn() }), { virtual: true });

const flush = async () => {
    for (let i = 0; i < 6; i++) {
        // eslint-disable-next-line no-await-in-loop
        await Promise.resolve();
    }
};

describe('c-packing-checklist', () => {
    afterEach(() => {
        while (document.body.firstChild) {
            document.body.removeChild(document.body.firstChild);
        }
        jest.clearAllMocks();
    });

    function mount() {
        const element = createElement('c-packing-checklist', { is: PackingChecklist });
        element.recordId = 'a001';
        document.body.appendChild(element);
        return element;
    }

    it('groups items and shows how many are packed', async () => {
        const element = mount();
        getPackingBoard.emit({
            items: [
                { Id: 'i1', Name: 'Passport', Category__c: 'Documents', Is_Packed__c: true },
                { Id: 'i2', Name: 'Shirt', Category__c: 'Clothes', Is_Packed__c: false }
            ],
            packingLists: []
        });
        await Promise.resolve();
        const text = element.shadowRoot.textContent;
        expect(text).toContain('Documents');
        expect(text).toContain('Clothes');
        expect(text).toContain('1 / 2 packed');
        expect(text).toContain('Packing Lists tab');
    });

    it('adds the selected packing lists to the trip', async () => {
        addPackingLists.mockResolvedValue(5);
        const element = mount();
        getPackingBoard.emit({
            items: [],
            packingLists: [
                { Id: 'p1', Name: 'Basic Toiletries', Item_Count__c: 6 },
                { Id: 'p2', Name: 'Bike Trip Essentials', Item_Count__c: 1 }
            ]
        });
        await Promise.resolve();

        const group = element.shadowRoot.querySelector('lightning-checkbox-group');
        expect(group.options.map((option) => option.label)).toEqual(['Basic Toiletries (6 items)', 'Bike Trip Essentials (1 item)']);

        group.dispatchEvent(new CustomEvent('change', { detail: { value: ['p1', 'p2'] } }));
        await Promise.resolve();
        const addButton = Array.from(element.shadowRoot.querySelectorAll('lightning-button')).find(
            (button) => button.label === 'Add selected'
        );
        expect(addButton.disabled).toBe(false);
        addButton.click();
        await flush();

        expect(addPackingLists).toHaveBeenCalledWith({ packingListIds: ['p1', 'p2'], tripId: 'a001' });
    });
});
