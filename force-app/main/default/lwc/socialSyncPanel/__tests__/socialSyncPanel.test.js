import { createElement } from 'lwc';
import SocialSyncPanel from 'c/socialSyncPanel';
import getSyncStatus from '@salesforce/apex/SocialSyncController.getSyncStatus';
import startSync from '@salesforce/apex/SocialSyncController.startSync';

jest.mock('@salesforce/apex/SocialSyncController.getSyncStatus', () => ({ default: jest.fn() }), { virtual: true });
jest.mock('@salesforce/apex/SocialSyncController.startSync', () => ({ default: jest.fn() }), { virtual: true });
jest.mock('lightning/uiRecordApi', () => ({ notifyRecordUpdateAvailable: jest.fn(() => Promise.resolve()) }), { virtual: true });

const run = (overrides) => ({
    recordId: 'a0R1',
    status: 'Completed',
    triggerName: 'Manual',
    stepIndex: 4,
    percent: 100,
    isActive: false,
    isFailed: false,
    hasWarnings: false,
    durationSeconds: 75,
    videosFound: 12,
    ...overrides
});

const IDLE = {
    canSync: true,
    isRunning: false,
    lastSynced: '2026-12-23T10:00:00.000Z',
    lastSyncStatus: 'Success',
    latestRun: run(),
    recentRuns: [run()]
};

const RUNNING = {
    canSync: false,
    isRunning: true,
    latestRun: run({ status: 'Metrics', stepIndex: 2, percent: 40, isActive: true, currentStep: 'Updating video stats' }),
    recentRuns: [run({ status: 'Metrics', isActive: true })]
};

const flush = async () => {
    for (let i = 0; i < 6; i++) {
        // eslint-disable-next-line no-await-in-loop
        await Promise.resolve();
    }
};

describe('c-social-sync-panel', () => {
    afterEach(() => {
        while (document.body.firstChild) {
            document.body.removeChild(document.body.firstChild);
        }
        jest.clearAllMocks();
    });

    it('shows the last sync and history', async () => {
        getSyncStatus.mockResolvedValue(IDLE);
        const element = createElement('c-social-sync-panel', { is: SocialSyncPanel });
        element.recordId = 'a0S1';
        document.body.appendChild(element);
        await flush();

        const button = element.shadowRoot.querySelector('.sync-button');
        expect(button.label).toBe('Sync now');
        expect(button.disabled).toBe(false);
        expect(element.shadowRoot.querySelector('lightning-badge').label).toBe('Success');
        expect(element.shadowRoot.querySelector('lightning-progress-indicator').currentStep).toBe('4');
        const history = element.shadowRoot.querySelector('lightning-datatable');
        expect(history.data[0].durationLabel).toBe('1m 15s');
        expect(history.data[0].statusIcon).toBe('utility:success');
    });

    it('starts a sync and shows progress while it runs', async () => {
        getSyncStatus.mockResolvedValueOnce(IDLE).mockResolvedValue(RUNNING);
        startSync.mockResolvedValue('a0R2');
        const element = createElement('c-social-sync-panel', { is: SocialSyncPanel });
        element.recordId = 'a0S1';
        document.body.appendChild(element);
        await flush();

        element.shadowRoot.querySelector('.sync-button').click();
        await flush();

        expect(startSync).toHaveBeenCalledWith({ accountId: 'a0S1' });
        const button = element.shadowRoot.querySelector('.sync-button');
        expect(button.label).toBe('Syncing…');
        expect(button.disabled).toBe(true);
        expect(element.shadowRoot.querySelector('lightning-progress-bar').value).toBe(40);
        expect(element.shadowRoot.querySelector('.current-step').textContent).toBe('Updating video stats');
    });

    it('explains why sync is blocked and shows errors', async () => {
        getSyncStatus.mockResolvedValue({ canSync: false, isRunning: false, blockedReason: 'This account is logged by hand.', recentRuns: [] });
        startSync.mockRejectedValue({ body: { message: 'Not allowed' } });
        const element = createElement('c-social-sync-panel', { is: SocialSyncPanel });
        element.recordId = 'a0S1';
        document.body.appendChild(element);
        await flush();

        expect(element.shadowRoot.textContent).toContain('This account is logged by hand.');
        expect(element.shadowRoot.textContent).toContain('Never synced');
        expect(element.shadowRoot.querySelector('.sync-button').disabled).toBe(true);
    });
});
