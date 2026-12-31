import { createElement } from 'lwc';
import TripDashboard from 'c/tripDashboard';
import getHome from '@salesforce/apex/TripPlannerController.getHome';

jest.mock(
    '@salesforce/apex/TripPlannerController.getHome',
    () => {
        const { createApexTestWireAdapter } = require('@salesforce/sfdx-lwc-jest');
        return { default: createApexTestWireAdapter(jest.fn()) };
    },
    { virtual: true }
);
jest.mock(
    '@salesforce/apex/TripPlannerController.getLoggerContext',
    () => {
        const { createApexTestWireAdapter } = require('@salesforce/sfdx-lwc-jest');
        return { default: createApexTestWireAdapter(jest.fn()) };
    },
    { virtual: true }
);
jest.mock('@salesforce/apex/TripPlannerController.logTripExpense', () => ({ default: jest.fn() }), { virtual: true });
jest.mock('@salesforce/apex/TripPlannerController.getSpendTypes', () => ({ default: jest.fn() }), { virtual: true });
jest.mock('@salesforce/apex/TripPlannerController.createSpendType', () => ({ default: jest.fn() }), { virtual: true });
jest.mock('@salesforce/apex/TripPlannerController.updateMediaStatus', () => ({ default: jest.fn() }), { virtual: true });
jest.mock('@salesforce/apex/TripPlannerController.setToDoStatus', () => ({ default: jest.fn() }), { virtual: true });

describe('c-trip-dashboard', () => {
    afterEach(() => {
        while (document.body.firstChild) {
            document.body.removeChild(document.body.firstChild);
        }
    });

    it('renders an upcoming trip and the active day plan', async () => {
        const element = createElement('c-trip-dashboard', { is: TripDashboard });
        document.body.appendChild(element);
        getHome.emit({
            upcomingTrips: [
                {
                    Id: 'a001',
                    Name: 'Kyoto',
                    Destination__c: 'Kyoto',
                    Status__c: 'Planning',
                    Start_Date__c: '2026-06-01',
                    End_Date__c: '2026-06-04',
                    Days_Until_Start__c: 4,
                    Duration_Days__c: 4,
                    Budget_Used_Percent__c: 25,
                    Total_Budget__c: 1000,
                    Total_Spent__c: 250,
                    Places_Visited__c: 1,
                    Places_Count__c: 3,
                    Media_Done__c: 0,
                    Media_Planned__c: 2
                }
            ],
            activeOverview: {
                trip: {
                    Id: 'a001',
                    Name: 'Kyoto',
                    Destination__c: 'Kyoto',
                    Budget_Remaining__c: 750
                },
                today: { Id: 'd1', Name: 'Day 2 - 2026-06-02' },
                todayBookings: [{ Id: 'b1', Name: 'Shinkansen', Booking_Type__c: 'Train' }],
                todayPlaces: [{ Id: 'p1', Name: 'Fushimi Inari', Priority__c: 'Must See', Category__c: 'Sight', Status__c: 'Scheduled' }],
                todayMedia: [
                    {
                        Id: 's1',
                        Name: 'Torii walk',
                        Format__c: 'Short/Reel',
                        Platform__c: 'Instagram',
                        Hook__c: 'First gate',
                        Is_Complete__c: false
                    }
                ],
                packingPacked: 1,
                packingTotal: 4
            }
        });
        await Promise.resolve();
        const text = element.shadowRoot.textContent;
        expect(text).toContain('Kyoto');
        expect(text).toContain('Shinkansen');
        expect(element.shadowRoot.querySelector('c-quick-trip-expense-logger')).not.toBeNull();
        expect(text).toContain("Today's to-do");
        expect(text).toContain('Fushimi Inari');
        expect(text).toContain('Media: videos and photos');
        expect(text).toContain('Torii walk');
        expect(text).toContain('1 / 4 packed');
    });

    it('shows a trip that is still being planned without dates', async () => {
        const element = createElement('c-trip-dashboard', { is: TripDashboard });
        document.body.appendChild(element);
        getHome.emit({
            upcomingTrips: [
                {
                    Id: 'a002',
                    Name: 'Ladakh',
                    Destination__c: 'Leh',
                    Status__c: 'Idea',
                    Planned_Days__c: 6,
                    Duration_Days__c: 6,
                    Trip_Type__c: 'Longer Trip'
                }
            ]
        });
        await Promise.resolve();
        const text = element.shadowRoot.textContent;
        expect(text).toContain('Dates TBD');
        expect(text).toContain('6 days planned');
        const badge = element.shadowRoot.querySelector('lightning-badge');
        expect(badge.label).toBe('Longer Trip');
        expect(element.shadowRoot.querySelector('.today-card')).toBeNull();
    });
});
