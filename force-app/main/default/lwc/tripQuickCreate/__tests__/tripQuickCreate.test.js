import { createElement } from 'lwc';
import TripQuickCreate from 'c/tripQuickCreate';

jest.mock('@salesforce/apex/TripPlannerController.createBooking', () => ({ default: jest.fn() }), { virtual: true });
jest.mock('@salesforce/apex/TripPlannerController.createPlace', () => ({ default: jest.fn() }), { virtual: true });
jest.mock('@salesforce/apex/TripPlannerController.createMedia', () => ({ default: jest.fn() }), { virtual: true });
jest.mock('@salesforce/apex/TripPlannerController.getSpendTypes', () => ({ default: jest.fn() }), { virtual: true });

describe('c-trip-quick-create', () => {
    afterEach(() => {
        while (document.body.firstChild) {
            document.body.removeChild(document.body.firstChild);
        }
    });

    it('shows a new booking button', () => {
        const element = createElement('c-trip-quick-create', { is: TripQuickCreate });
        element.mode = 'booking';
        document.body.appendChild(element);
        const labels = [...element.shadowRoot.querySelectorAll('lightning-button')].map((button) => button.label);
        expect(labels).toContain('New booking');
        expect(labels).not.toContain('New');
    });
});
