import { createElement } from 'lwc';
import PlacesBoard from 'c/placesBoard';
import getPlaces from '@salesforce/apex/TripPlannerController.getPlaces';

jest.mock(
    '@salesforce/apex/TripPlannerController.getPlaces',
    () => {
        const { createApexTestWireAdapter } = require('@salesforce/sfdx-lwc-jest');
        return { default: createApexTestWireAdapter(jest.fn()) };
    },
    { virtual: true }
);
jest.mock('@salesforce/apex/TripPlannerController.updatePlaceStatus', () => ({ default: jest.fn() }), { virtual: true });
jest.mock('@salesforce/apex/TripPlannerController.createBooking', () => ({ default: jest.fn() }), { virtual: true });
jest.mock('@salesforce/apex/TripPlannerController.createPlace', () => ({ default: jest.fn() }), { virtual: true });
jest.mock('@salesforce/apex/TripPlannerController.createMedia', () => ({ default: jest.fn() }), { virtual: true });
jest.mock('@salesforce/apex/TripPlannerController.getSpendTypes', () => ({ default: jest.fn() }), { virtual: true });

describe('c-places-board', () => {
    afterEach(() => {
        while (document.body.firstChild) {
            document.body.removeChild(document.body.firstChild);
        }
    });

    it('groups a wishlist place and offers mark visited', async () => {
        const element = createElement('c-places-board', { is: PlacesBoard });
        element.recordId = 'a001';
        document.body.appendChild(element);
        getPlaces.emit([
            {
                Id: 'p1',
                Name: 'Fushimi Inari',
                Priority__c: 'Must See',
                Category__c: 'Sight',
                Status__c: 'Wishlist',
                Rating__c: null,
                Map_Link__c: 'https://maps.example/fushimi'
            }
        ]);
        await Promise.resolve();
        const text = element.shadowRoot.textContent;
        expect(text).toContain('Wishlist');
        expect(text).toContain('Fushimi Inari');
        expect(element.shadowRoot.querySelector('lightning-button').label).toBe('Mark visited');
    });
});
