import { createElement } from 'lwc';
import ContentShotList from 'c/contentShotList';
import getShots from '@salesforce/apex/TripPlannerController.getShots';

jest.mock(
    '@salesforce/apex/TripPlannerController.getShots',
    () => {
        const { createApexTestWireAdapter } = require('@salesforce/sfdx-lwc-jest');
        return { default: createApexTestWireAdapter(jest.fn()) };
    },
    { virtual: true }
);
jest.mock('@salesforce/apex/TripPlannerController.updateShotStatus', () => ({ default: jest.fn() }), { virtual: true });
jest.mock('@salesforce/apex/TripPlannerController.createBooking', () => ({ default: jest.fn() }), { virtual: true });
jest.mock('@salesforce/apex/TripPlannerController.createPlace', () => ({ default: jest.fn() }), { virtual: true });
jest.mock('@salesforce/apex/TripPlannerController.createShot', () => ({ default: jest.fn() }), { virtual: true });
jest.mock('@salesforce/apex/TripPlannerController.getSpendTypes', () => ({ default: jest.fn() }), { virtual: true });

describe('c-content-shot-list', () => {
    afterEach(() => {
        while (document.body.firstChild) {
            document.body.removeChild(document.body.firstChild);
        }
    });

    it('groups a shot under its day and shows progress', async () => {
        const element = createElement('c-content-shot-list', { is: ContentShotList });
        element.recordId = 'a001';
        document.body.appendChild(element);
        getShots.emit([
            {
                Id: 's1',
                Name: 'Torii walk',
                Format__c: 'Short/Reel',
                Platform__c: 'Instagram',
                Status__c: 'Planned',
                Is_Complete__c: false,
                Hook__c: 'Start on the first gate',
                Trip_Day__r: { Name: 'Day 1' },
                Posted_Url__c: null
            }
        ]);
        await Promise.resolve();
        const text = element.shadowRoot.textContent;
        expect(text).toContain('Day 1');
        expect(text).toContain('Torii walk');
        expect(text).toContain('0 / 1 captured');
    });
});
