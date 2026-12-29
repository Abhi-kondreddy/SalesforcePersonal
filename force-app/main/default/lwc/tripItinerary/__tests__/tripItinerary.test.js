import { createElement } from 'lwc';
import TripItinerary from 'c/tripItinerary';
import getItinerary from '@salesforce/apex/TripPlannerController.getItinerary';

jest.mock(
    '@salesforce/apex/TripPlannerController.getItinerary',
    () => {
        const { createApexTestWireAdapter } = require('@salesforce/sfdx-lwc-jest');
        return { default: createApexTestWireAdapter(jest.fn()) };
    },
    { virtual: true }
);
jest.mock('@salesforce/apex/TripPlannerController.assignToDay', () => ({ default: jest.fn() }), { virtual: true });
jest.mock('@salesforce/apex/TripPlannerController.createBooking', () => ({ default: jest.fn() }), { virtual: true });
jest.mock('@salesforce/apex/TripPlannerController.createPlace', () => ({ default: jest.fn() }), { virtual: true });
jest.mock('@salesforce/apex/TripPlannerController.createShot', () => ({ default: jest.fn() }), { virtual: true });
jest.mock('@salesforce/apex/TripPlannerController.getSpendTypes', () => ({ default: jest.fn() }), { virtual: true });

describe('c-trip-itinerary', () => {
    afterEach(() => {
        while (document.body.firstChild) {
            document.body.removeChild(document.body.firstChild);
        }
    });

    it('shows unscheduled places and a day', async () => {
        const element = createElement('c-trip-itinerary', { is: TripItinerary });
        element.recordId = 'a001';
        document.body.appendChild(element);
        getItinerary.emit({
            days: [{ day: { Id: 'd1', Name: 'Day 1 - 2026-06-01', Day_Date__c: '2026-06-01' }, bookings: [], places: [], shots: [] }],
            unscheduledBookings: [],
            unscheduledPlaces: [{ Id: 'p1', Name: 'Fushimi', Trip_Day__c: null }],
            unscheduledShots: []
        });
        await Promise.resolve();
        expect(element.shadowRoot.textContent).toContain('Fushimi');
        expect(element.shadowRoot.textContent).toContain('Day 1 - 2026-06-01');
    });
});
