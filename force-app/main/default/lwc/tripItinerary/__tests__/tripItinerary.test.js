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
jest.mock('@salesforce/apex/TripPlannerController.setTripDates', () => ({ default: jest.fn() }), { virtual: true });
jest.mock('@salesforce/apex/TripPlannerController.createBooking', () => ({ default: jest.fn() }), { virtual: true });
jest.mock('@salesforce/apex/TripPlannerController.createPlace', () => ({ default: jest.fn() }), { virtual: true });
jest.mock('@salesforce/apex/TripPlannerController.createMedia', () => ({ default: jest.fn() }), { virtual: true });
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
            days: [{ day: { Id: 'd1', Name: 'Day 1 - 2026-06-01', Day_Date__c: '2026-06-01' }, bookings: [], places: [], media: [] }],
            unscheduledBookings: [],
            unscheduledPlaces: [{ Id: 'p1', Name: 'Fushimi', Trip_Day__c: null }],
            unscheduledMedia: []
        });
        await Promise.resolve();
        expect(element.shadowRoot.textContent).toContain('Fushimi');
        expect(element.shadowRoot.textContent).toContain('Day 1 - 2026-06-01');
    });

    it('shows planned days without dates and opens the date form', async () => {
        const element = createElement('c-trip-itinerary', { is: TripItinerary });
        element.recordId = 'a001';
        document.body.appendChild(element);
        getItinerary.emit({
            trip: { Id: 'a001', Name: 'Ladakh', Planned_Days__c: 2, Status__c: 'Idea' },
            days: [
                { day: { Id: 'd1', Name: 'Day 1', Day_Date__c: null }, bookings: [], places: [], media: [] },
                { day: { Id: 'd2', Name: 'Day 2', Day_Date__c: null }, bookings: [], places: [], media: [] }
            ],
            unscheduledBookings: [],
            unscheduledPlaces: [],
            unscheduledMedia: []
        });
        await Promise.resolve();
        expect(element.shadowRoot.textContent).toContain('Dates TBD · 2 days planned');
        expect(element.shadowRoot.querySelectorAll('lightning-badge')).toHaveLength(2);

        const setDates = [...element.shadowRoot.querySelectorAll('lightning-button')].find(
            (button) => button.label === 'Set dates'
        );
        setDates.click();
        await Promise.resolve();
        const dateInputs = [...element.shadowRoot.querySelectorAll('lightning-input')].filter(
            (input) => input.type === 'date'
        );
        expect(dateInputs).toHaveLength(2);
    });
});
