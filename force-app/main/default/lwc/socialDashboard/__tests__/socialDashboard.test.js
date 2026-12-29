import { createElement } from 'lwc';
import SocialDashboard from 'c/socialDashboard';
import getDashboard from '@salesforce/apex/SocialDashboardController.getDashboard';

jest.mock('@salesforce/apex/SocialDashboardController.getDashboard', () => ({ default: jest.fn() }), { virtual: true });

const YOUTUBE = {
    recordId: 'a0A1',
    name: 'My Channel',
    platform: 'YouTube',
    handle: 'mychannel',
    isManual: false,
    lastSyncStatus: 'Success',
    followers: 500,
    totalViews: 20000,
    followersDelta7: 20,
    followersDelta30: 80,
    viewsDelta7: 900,
    viewsDelta30: 3000,
    historyStart: '2026-09-01',
    historyDays: 118,
    trend: [
        { snapshotDate: '2026-12-26', followers: 480, totalViews: 19500, viewsDelta: 200 },
        { snapshotDate: '2026-12-27', followers: 490, totalViews: 19800, viewsDelta: 300 },
        { snapshotDate: '2026-12-28', followers: 500, totalViews: 20000, viewsDelta: 200 }
    ],
    livePosts: 12,
    absentPosts: 0,
    postsThisWeek: 1,
    postsLast30: 4,
    daysSinceLastPost: 3,
    avgDaysBetweenPosts: 7.5,
    likes: 400,
    comments: 60,
    engagementRate: 2.3,
    metrics: [
        { key: 'avgViews', label: 'Views per video', value: 1667, format: 'number' },
        { key: 'avgLength', label: 'Average video length', value: 467, format: 'seconds' }
    ],
    checkpoints: [{ label: 'First 7 days', avgViews: 800, posts: 5 }],
    byType: [{ label: 'Video', posts: 12, avgViews: 1667, engagementRate: 2.3 }],
    recentPosts: [{ recordId: 'a0P1', title: 'Bali vlog', contentType: 'Video', publishedAt: '2026-12-25T10:00:00Z', views: 900, likes: 40, comments: 5, engagementRate: 5, viewsPerDay: 300 }],
    bestPost: { recordId: 'a0P1', title: 'Bali vlog', contentType: 'Video', views: 900, engagementRate: 5 },
    followersGoal: 1000,
    goalPercent: 50,
    postingGoal: 2,
    waitingComments: 3,
    unreadComments: 1,
    nextMilestone: { name: '1K subscribers', metric: 'Followers', target: 1000, current: 500, percent: 50 }
};

const DASHBOARD = {
    followers: 700,
    totalViews: 25000,
    livePosts: 15,
    postsLast30: 5,
    engagementRate: 2.1,
    waitingComments: 3,
    unreadComments: 1,
    channels: [YOUTUBE, { ...YOUTUBE, recordId: 'a0A2', name: 'Insta', platform: 'Instagram', metrics: [{ key: 'saves', label: 'Saves', value: 40, format: 'number' }], historyDays: 4, historyStart: '2026-12-24' }]
};

const flush = async () => {
    for (let i = 0; i < 6; i++) {
        // eslint-disable-next-line no-await-in-loop
        await Promise.resolve();
    }
};

const render = async (data) => {
    getDashboard.mockResolvedValue(data);
    const element = createElement('c-social-dashboard', { is: SocialDashboard });
    document.body.appendChild(element);
    await flush();
    return element;
};

describe('c-social-dashboard', () => {
    afterEach(() => {
        while (document.body.firstChild) {
            document.body.removeChild(document.body.firstChild);
        }
        jest.clearAllMocks();
    });

    it('shows totals and the first channel with platform metrics, posts, and goals', async () => {
        const element = await render(DASHBOARD);
        const text = element.shadowRoot.textContent;

        expect(text).toContain('All channels');
        expect(text).toContain('Subscribers');
        expect(text).toContain('+20 in 7 days · +80 in 30 days');
        expect(text).toContain('YouTube metrics');
        expect(text).toContain('Views per video');
        expect(text).toContain('7m 47s');
        expect(text).toContain('First 7 days');
        expect(text).toContain('Bali vlog');
        expect(text).toContain('Posts this week');
        expect(text).toContain('Next milestone: 1K subscribers');
        expect(text).not.toContain('Pipeline');
        expect(element.shadowRoot.querySelector('polyline')).not.toBeNull();
    });

    it('switches channels and labels short history honestly', async () => {
        const element = await render(DASHBOARD);
        const chips = element.shadowRoot.querySelectorAll('.chip');
        expect(chips).toHaveLength(2);

        chips[1].click();
        await flush();
        const text = element.shadowRoot.textContent;
        expect(text).toContain('Instagram metrics');
        expect(text).toContain('Saves');
        expect(text).toMatch(/\+20 since Dec 24/);
    });

    it('links to the inbox and manual log only', async () => {
        const element = await render({ ...DASHBOARD, channels: [YOUTUBE] });
        expect(element.shadowRoot.querySelectorAll('.chip')).toHaveLength(0);
        const pages = [...element.shadowRoot.querySelectorAll('lightning-button')].map((button) => button.dataset.page);
        expect(pages).toEqual(['Comments_Inbox', 'Quick_Social_Log', 'Comments_Inbox']);
    });

    it('shows an empty state without channels', async () => {
        const element = await render({ ...DASHBOARD, channels: [] });
        expect(element.shadowRoot.textContent).toContain('No active channels');
    });

    it('shows load errors', async () => {
        getDashboard.mockRejectedValue({ body: { message: 'No access' } });
        const element = createElement('c-social-dashboard', { is: SocialDashboard });
        document.body.appendChild(element);
        await flush();
        expect(element.shadowRoot.textContent).toContain('No access');
    });
});
