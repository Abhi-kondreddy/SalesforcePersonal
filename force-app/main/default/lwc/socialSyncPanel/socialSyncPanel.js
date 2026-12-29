import { LightningElement, api } from 'lwc';
import { registerRefreshHandler, unregisterRefreshHandler } from 'lightning/refresh';
import { notifyRecordUpdateAvailable } from 'lightning/uiRecordApi';
import getSyncStatus from '@salesforce/apex/SocialSyncController.getSyncStatus';
import startSync from '@salesforce/apex/SocialSyncController.startSync';

const POLL_MS = 4000;
const STEPS = [
    { value: '1', label: 'Scan channel' },
    { value: '2', label: 'Video stats' },
    { value: '3', label: 'Comments' },
    { value: '4', label: 'Done' }
];

const HISTORY_COLUMNS = [
    { label: 'Started', fieldName: 'startedAt', type: 'date', typeAttributes: { month: 'short', day: 'numeric', hour: 'numeric', minute: '2-digit' } },
    { label: 'Trigger', fieldName: 'triggerName', initialWidth: 90 },
    { label: 'Status', fieldName: 'status', initialWidth: 110, cellAttributes: { iconName: { fieldName: 'statusIcon' } } },
    { label: 'Videos', fieldName: 'videosFound', type: 'number', initialWidth: 80 },
    { label: 'New', fieldName: 'videosCreated', type: 'number', initialWidth: 70 },
    { label: 'Absent', fieldName: 'videosMarkedAbsent', type: 'number', initialWidth: 80 },
    { label: 'Comments', fieldName: 'commentsSynced', type: 'number', initialWidth: 100 },
    { label: 'Took', fieldName: 'durationLabel', initialWidth: 90 }
];

export default class SocialSyncPanel extends LightningElement {
    @api recordId;
    status = {};
    errorMessage;
    isLoading = true;
    isStarting = false;
    pollHandle;
    historyColumns = HISTORY_COLUMNS;
    steps = STEPS;

    connectedCallback() {
        this.refreshHandlerId = registerRefreshHandler(this, this.reloadFromPage);
        this.load();
    }

    reloadFromPage() {
        return this.load();
    }

    disconnectedCallback() {
        unregisterRefreshHandler(this.refreshHandlerId);
        this.stopPolling();
    }

    get showLastError() {
        return Boolean(this.status?.lastSyncError) && !this.status?.isRunning;
    }

    async load() {
        try {
            const wasRunning = this.status?.isRunning === true;
            this.status = await getSyncStatus({ accountId: this.recordId });
            this.errorMessage = undefined;
            if (this.status.isRunning) {
                this.startPolling();
            } else {
                this.stopPolling();
                if (wasRunning) {
                    await notifyRecordUpdateAvailable([{ recordId: this.recordId }]);
                }
            }
        } catch (error) {
            this.errorMessage = message(error, 'Unable to load the sync status.');
            this.stopPolling();
        } finally {
            this.isLoading = false;
        }
    }

    startPolling() {
        if (this.pollHandle) {
            return;
        }
        // eslint-disable-next-line @lwc/lwc/no-async-operation
        this.pollHandle = setInterval(() => this.load(), POLL_MS);
    }

    stopPolling() {
        if (this.pollHandle) {
            clearInterval(this.pollHandle);
            this.pollHandle = undefined;
        }
    }

    async handleSync() {
        this.isStarting = true;
        this.errorMessage = undefined;
        try {
            await startSync({ accountId: this.recordId });
            await this.load();
        } catch (error) {
            this.errorMessage = message(error, 'Unable to start the sync.');
        } finally {
            this.isStarting = false;
        }
    }

    get syncDisabled() {
        return this.isStarting || !this.status?.canSync;
    }

    get syncLabel() {
        if (this.status?.isRunning) {
            return 'Syncing…';
        }
        return this.isStarting ? 'Starting…' : 'Sync now';
    }

    get blockedReason() {
        return this.status?.isRunning ? null : this.status?.blockedReason;
    }

    get run() {
        return this.status?.latestRun;
    }

    get isRunning() {
        return this.status?.isRunning === true;
    }

    get currentStep() {
        return String(Math.max(1, this.run?.stepIndex || 1));
    }

    get counters() {
        const run = this.run;
        if (!run) {
            return [];
        }
        return [
            { key: 'found', label: 'Videos found', value: run.videosFound },
            { key: 'created', label: 'New', value: run.videosCreated },
            { key: 'updated', label: 'Updated', value: run.videosUpdated },
            { key: 'absent', label: 'Marked absent', value: run.videosMarkedAbsent },
            { key: 'restored', label: 'Restored', value: run.videosRestored },
            { key: 'snapshots', label: 'Snapshots', value: run.snapshotsWritten },
            { key: 'comments', label: 'New comments', value: run.commentsSynced },
            { key: 'unread', label: 'Unread', value: run.newUnreadComments }
        ];
    }

    get history() {
        return (this.status?.recentRuns || []).map((run) => ({
            ...run,
            durationLabel: run.durationSeconds != null ? formatDuration(run.durationSeconds) : '',
            statusIcon: run.isFailed ? 'utility:error' : run.isActive ? 'utility:spinner' : run.hasWarnings ? 'utility:warning' : 'utility:success'
        }));
    }

    get hasHistory() {
        return this.history.length > 0;
    }
}

function message(error, fallback) {
    return error?.body?.message || error?.message || fallback;
}

function formatDuration(seconds) {
    if (seconds < 60) {
        return `${seconds}s`;
    }
    return `${Math.floor(seconds / 60)}m ${seconds % 60}s`;
}