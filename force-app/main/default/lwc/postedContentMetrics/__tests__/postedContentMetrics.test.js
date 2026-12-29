import { createElement } from 'lwc';
import PostedContentMetrics from 'c/postedContentMetrics';
import getMetrics from '@salesforce/apex/PostedContentController.getMetrics';
import getLinkableIdeas from '@salesforce/apex/PostedContentController.getLinkableIdeas';
import linkPost from '@salesforce/apex/PostedContentController.linkPost';

jest.mock('@salesforce/apex/PostedContentController.getMetrics', () => ({ default: jest.fn() }), { virtual: true });
jest.mock('@salesforce/apex/PostedContentController.getLinkableIdeas', () => ({ default: jest.fn() }), { virtual: true });
jest.mock('@salesforce/apex/PostedContentController.linkPost', () => ({ default: jest.fn() }), { virtual: true });
jest.mock('lightning/uiRecordApi', () => ({ notifyRecordUpdateAvailable: jest.fn(() => Promise.resolve()) }), { virtual: true });

const VIEW = {
    post: { recordId: 'a0P1', title: 'Bali vlog', contentType: 'Short', views: 1000, isAbsent: false },
    likes: 80,
    comments: 12,
    engagementRate: 9.2,
    trackingStatus: 'Daily',
    daysSincePosted: 3,
    unrepliedComments: 2,
    snapshots: [
        { snapshotDate: '2026-12-21', views: 400, likes: 30 },
        { snapshotDate: '2026-12-22', views: 800, likes: 60 }
    ],
    checkpoints: [{ label: 'First 24 hours', value: 300, channelAverage: 100, deltaPercent: 200, isAbove: true }]
};

const flush = async () => {
    for (let i = 0; i < 6; i++) {
        // eslint-disable-next-line no-await-in-loop
        await Promise.resolve();
    }
};

const create = async () => {
    const element = createElement('c-posted-content-metrics', { is: PostedContentMetrics });
    element.recordId = 'a0P1';
    document.body.appendChild(element);
    await flush();
    return element;
};

describe('c-posted-content-metrics', () => {
    afterEach(() => {
        while (document.body.firstChild) {
            document.body.removeChild(document.body.firstChild);
        }
        jest.clearAllMocks();
    });

    it('shows totals, badges, growth bars, and checkpoints', async () => {
        getMetrics.mockResolvedValue(VIEW);
        const element = await create();

        const badges = [...element.shadowRoot.querySelectorAll('lightning-badge')].map((badge) => badge.label);
        expect(badges).toEqual(expect.arrayContaining(['Short', '3 days live', 'Tracking: Daily', '2 waiting for reply']));
        const numbers = [...element.shadowRoot.querySelectorAll('lightning-formatted-number')].map((item) => item.value);
        expect(numbers).toEqual(expect.arrayContaining([1000, 80, 12, 0.092]));
        const bars = [...element.shadowRoot.querySelectorAll('lightning-progress-bar')].map((bar) => bar.value);
        expect(bars).toEqual([50, 100]);
        const checkpoint = element.shadowRoot.querySelector('lightning-datatable').data[0];
        expect(checkpoint.deltaFraction).toBe(2);
        expect(checkpoint.deltaIcon).toBe('utility:arrowup');
    });

    it('switches the growth metric', async () => {
        getMetrics.mockResolvedValue(VIEW);
        const element = await create();

        element.shadowRoot.querySelector('lightning-radio-group').dispatchEvent(new CustomEvent('change', { detail: { value: 'likes' } }));
        await flush();
        const bars = [...element.shadowRoot.querySelectorAll('lightning-progress-bar')].map((bar) => bar.value);
        expect(bars).toEqual([50, 100]);
    });

    it('links the post to an idea', async () => {
        getMetrics.mockResolvedValue(VIEW);
        getLinkableIdeas.mockResolvedValue([{ label: 'Bali vlog (Posted)', value: 'a0X1' }]);
        linkPost.mockResolvedValue();
        const element = await create();

        [...element.shadowRoot.querySelectorAll('lightning-button')].find((button) => button.label === 'Link to an idea').click();
        await flush();
        const combobox = element.shadowRoot.querySelector('lightning-combobox');
        expect(combobox.options.length).toBe(1);
        combobox.dispatchEvent(new CustomEvent('change', { detail: { value: 'a0X1' } }));
        [...element.shadowRoot.querySelectorAll('lightning-button')].find((button) => button.label === 'Link').click();
        await flush();

        expect(linkPost).toHaveBeenCalledWith({ postId: 'a0P1', ideaId: 'a0X1' });
        expect(getMetrics).toHaveBeenCalledTimes(2);
    });

    it('warns when the video is absent', async () => {
        getMetrics.mockResolvedValue({ ...VIEW, post: { ...VIEW.post, isAbsent: true } });
        const element = await create();
        expect(element.shadowRoot.textContent).toContain('This video was not found on the last scan.');
    });
});
