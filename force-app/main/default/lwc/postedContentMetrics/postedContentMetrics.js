import { LightningElement, api } from 'lwc';
import { registerRefreshHandler, unregisterRefreshHandler } from 'lightning/refresh';
import { notifyRecordUpdateAvailable } from 'lightning/uiRecordApi';
import getMetrics from '@salesforce/apex/PostedContentController.getMetrics';
import getLinkableIdeas from '@salesforce/apex/PostedContentController.getLinkableIdeas';
import linkPost from '@salesforce/apex/PostedContentController.linkPost';

const MAX_BARS = 14;

const CHECKPOINT_COLUMNS = [
    { label: 'Window', fieldName: 'label' },
    { label: 'Views', fieldName: 'value', type: 'number' },
    { label: 'Channel average', fieldName: 'channelAverage', type: 'number' },
    {
        label: 'Difference',
        fieldName: 'deltaFraction',
        type: 'percent',
        cellAttributes: { iconName: { fieldName: 'deltaIcon' }, iconPosition: 'left' }
    }
];

const METRIC_OPTIONS = [
    { label: 'Views', value: 'views' },
    { label: 'Likes', value: 'likes' },
    { label: 'Comments', value: 'comments' }
];

export default class PostedContentMetrics extends LightningElement {
    @api recordId;
    view;
    errorMessage;
    isLoading = true;
    showLink = false;
    ideaOptions = [];
    selectedIdeaId;
    metric = 'views';
    checkpointColumns = CHECKPOINT_COLUMNS;
    metricOptions = METRIC_OPTIONS;

    connectedCallback() {
        this.refreshHandlerId = registerRefreshHandler(this, this.reloadFromPage);
        this.load();
    }

    disconnectedCallback() {
        unregisterRefreshHandler(this.refreshHandlerId);
    }

    reloadFromPage() {
        return this.load();
    }

    async load() {
        this.isLoading = true;
        try {
            this.view = await getMetrics({ postId: this.recordId });
            this.errorMessage = undefined;
        } catch (error) {
            this.errorMessage = message(error, 'Unable to load the metrics.');
        } finally {
            this.isLoading = false;
        }
    }

    get post() {
        return this.view?.post;
    }

    get isAbsent() {
        return this.post?.isAbsent === true;
    }

    get badges() {
        if (!this.view) {
            return [];
        }
        return [
            this.post.contentType,
            `${this.view.daysSincePosted} days live`,
            this.view.trackingStatus ? `Tracking: ${this.view.trackingStatus}` : null,
            this.view.unrepliedComments ? `${this.view.unrepliedComments} waiting for reply` : null
        ].filter(Boolean);
    }

    get tiles() {
        if (!this.view) {
            return [];
        }
        return [
            { key: 'views', label: 'Views', value: this.post.views, formatStyle: 'decimal' },
            { key: 'likes', label: 'Likes', value: this.view.likes, formatStyle: 'decimal' },
            { key: 'comments', label: 'Comments', value: this.view.comments, formatStyle: 'decimal' },
            {
                key: 'engagement',
                label: 'Engagement',
                value: this.view.engagementRate != null ? Number(this.view.engagementRate) / 100 : null,
                formatStyle: 'percent'
            }
        ];
    }

    get snapshots() {
        return this.view?.snapshots || [];
    }

    get hasChart() {
        return this.snapshots.length > 1;
    }

    get chartRows() {
        const recent = this.snapshots.slice(-MAX_BARS);
        const max = Math.max(...recent.map((point) => Number(point[this.metric] || 0)), 1);
        return recent.map((point) => {
            const value = Number(point[this.metric] || 0);
            return { snapshotDate: point.snapshotDate, value, percent: Math.round((value / max) * 100) };
        });
    }

    get checkpoints() {
        return (this.view?.checkpoints || []).map((item) => ({
            ...item,
            deltaFraction: item.deltaPercent != null ? Number(item.deltaPercent) / 100 : null,
            deltaIcon: item.deltaPercent == null ? null : item.isAbove ? 'utility:arrowup' : 'utility:arrowdown'
        }));
    }

    get hasIdea() {
        return Boolean(this.view?.ideaId);
    }

    get ideaUrl() {
        return `/lightning/r/Content_Idea__c/${this.view?.ideaId}/view`;
    }

    handleMetric(event) {
        this.metric = event.detail.value;
    }

    async toggleLink() {
        this.showLink = !this.showLink;
        if (this.showLink && this.ideaOptions.length === 0) {
            try {
                this.ideaOptions = await getLinkableIdeas();
            } catch (error) {
                this.errorMessage = message(error, 'Unable to load ideas.');
            }
        }
    }

    handleIdea(event) {
        this.selectedIdeaId = event.detail.value;
    }

    async handleLink() {
        if (!this.selectedIdeaId) {
            this.errorMessage = 'Choose an idea.';
            return;
        }
        try {
            await linkPost({ postId: this.recordId, ideaId: this.selectedIdeaId });
            this.showLink = false;
            await this.load();
            await notifyRecordUpdateAvailable([{ recordId: this.recordId }]);
        } catch (error) {
            this.errorMessage = message(error, 'Unable to link the post.');
        }
    }
}

function message(error, fallback) {
    return error?.body?.message || error?.message || fallback;
}