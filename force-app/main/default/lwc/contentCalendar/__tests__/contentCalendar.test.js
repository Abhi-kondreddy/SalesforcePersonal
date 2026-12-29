import { createElement } from 'lwc';
import ContentCalendar from 'c/contentCalendar';
import getSchedule from '@salesforce/apex/ContentCalendarController.getSchedule';
import saveDates from '@salesforce/apex/ContentCalendarController.saveDates';

jest.mock(
    '@salesforce/apex/ContentCalendarController.getSchedule',
    () => {
        const { createApexTestWireAdapter } = require('@salesforce/sfdx-lwc-jest');
        return { default: createApexTestWireAdapter(jest.fn()) };
    },
    { virtual: true }
);
jest.mock('@salesforce/apex/ContentCalendarController.saveDates', () => ({ default: jest.fn() }), { virtual: true });

const SCHEDULE = {
    overdueCount: 1,
    thisWeekCount: 2,
    unscheduledCount: 3,
    postedLast28Days: 4,
    scheduledNext28Days: 5,
    rows: [
        { id: 'a1', name: 'Late reel', stage: 'Editing', format: 'Short', publishDate: '2026-12-26', daysLeft: -2, whenLabel: '2 days late', openTasks: 1 },
        { id: 'a2', name: 'Kyoto vlog', stage: 'Filming', format: 'Long Video', publishDate: '2026-12-29', daysLeft: 1, whenLabel: 'Tomorrow', openTasks: 0 }
    ]
};

const flush = async () => {
    for (let i = 0; i < 5; i++) {
        // eslint-disable-next-line no-await-in-loop
        await Promise.resolve();
    }
};

describe('c-content-calendar', () => {
    afterEach(() => {
        while (document.body.firstChild) {
            document.body.removeChild(document.body.firstChild);
        }
        jest.clearAllMocks();
    });

    it('shows counts and links each idea', async () => {
        const element = createElement('c-content-calendar', { is: ContentCalendar });
        document.body.appendChild(element);
        getSchedule.emit(SCHEDULE);
        await flush();

        const badges = [...element.shadowRoot.querySelectorAll('lightning-badge')].map((badge) => badge.label);
        expect(badges).toEqual(['1 late', '2 due this week', '3 in progress without a date']);
        const table = element.shadowRoot.querySelector('lightning-datatable');
        expect(table.data[0].url).toBe('/lightning/r/Content_Idea__c/a1/view');
        expect(table.data[0].whenClass).toBe('slds-text-color_error');
        expect(element.shadowRoot.textContent).toContain('4 posted in the last 4 weeks');
    });

    it('saves rescheduled dates from the table', async () => {
        saveDates.mockResolvedValue();
        const element = createElement('c-content-calendar', { is: ContentCalendar });
        document.body.appendChild(element);
        getSchedule.emit(SCHEDULE);
        await flush();

        const table = element.shadowRoot.querySelector('lightning-datatable');
        table.dispatchEvent(new CustomEvent('save', { detail: { draftValues: [{ id: 'a1', publishDate: '2027-01-02' }] } }));
        await flush();

        expect(saveDates).toHaveBeenCalledWith({ changes: [{ Id: 'a1', Target_Publish_Date__c: '2027-01-02' }] });
    });

    it('explains how to schedule when nothing is dated', async () => {
        const element = createElement('c-content-calendar', { is: ContentCalendar });
        document.body.appendChild(element);
        getSchedule.emit({ ...SCHEDULE, rows: [] });
        await flush();

        expect(element.shadowRoot.textContent).toContain('Set a Target Publish Date');
    });
});
