import { createElement } from 'lwc';
import TripBookingsList from 'c/tripBookingsList';
import getBookings from '@salesforce/apex/TripPlannerController.getBookings';

jest.mock('@salesforce/apex/TripPlannerController.createBooking', () => ({ default: jest.fn() }), { virtual: true });
jest.mock('@salesforce/apex/TripPlannerController.createPlace', () => ({ default: jest.fn() }), { virtual: true });
jest.mock('@salesforce/apex/TripPlannerController.createMedia', () => ({ default: jest.fn() }), { virtual: true });
jest.mock('@salesforce/apex/TripPlannerController.getSpendTypes', () => ({ default: jest.fn() }), { virtual: true });
jest.mock(
    '@salesforce/apex/TripPlannerController.getBookings',
    () => {
        const { createApexTestWireAdapter } = require('@salesforce/sfdx-lwc-jest');
        return { default: createApexTestWireAdapter(jest.fn()) };
    },
    { virtual: true }
);

describe('c-trip-bookings-list', () => {
    afterEach(() => {
        while (document.body.firstChild) {
            document.body.removeChild(document.body.firstChild);
        }
    });

    it('warns when a cancellation deadline is close', async () => {
        const element = createElement('c-trip-bookings-list', { is: TripBookingsList });
        element.recordId = 'a001';
        document.body.appendChild(element);
        getBookings.emit([
            {
                Id: 'b1',
                Name: 'Hotel Gion',
                Booking_Type__c: 'Hotel',
                Cost__c: 200,
                Confirmation_Number__c: 'H123',
                Start_Date_Time__c: '2099-06-01T15:00:00.000Z',
                Days_To_Cancel__c: 2,
                From_Location__c: null,
                To_Location__c: 'Gion'
            }
        ]);
        await Promise.resolve();
        expect(element.shadowRoot.textContent).toContain('Hotel Gion');
        expect(element.shadowRoot.textContent).toContain('Cancel within 2 days');
        expect(element.shadowRoot.textContent).toContain('H123');
    });
});
