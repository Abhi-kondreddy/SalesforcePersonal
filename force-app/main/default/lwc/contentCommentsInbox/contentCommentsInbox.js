import { LightningElement, api } from 'lwc';
import { NavigationMixin } from 'lightning/navigation';
import { ShowToastEvent } from 'lightning/platformShowToastEvent';
import getInbox from '@salesforce/apex/ContentCommentController.getInbox';
import markReviewed from '@salesforce/apex/ContentCommentController.markReviewed';
import ignore from '@salesforce/apex/ContentCommentController.ignore';
import convertCommentToIdea from '@salesforce/apex/ContentIdeaController.convertCommentToIdea';

const CATEGORIES = ['Question', 'Idea', 'Praise', 'Criticism', 'Spam', 'Other'];

const EMPTY_LABELS = {
    needsReply: 'Nothing is waiting for a reply.',
    unread: 'No unread comments.',
    ideas: 'No suggested ideas right now.',
    all: 'No comments synced yet.'
};

export default class ContentCommentsInbox extends NavigationMixin(LightningElement) {
    @api recordId;
    inbox;
    filter = 'needsReply';
    category = '';
    errorMessage;
    isLoading = true;
    isReady = false;

    connectedCallback() {
        this.load();
    }

    async load() {
        this.isLoading = true;
        this.errorMessage = undefined;
        try {
            this.inbox = await getInbox({ filter: this.filter, category: this.category || null, postId: this.recordId || null });
            this.isReady = true;
        } catch (error) {
            this.errorMessage = message(error, 'Unable to load comments.');
        } finally {
            this.isLoading = false;
        }
    }

    get filterOptions() {
        const inbox = this.inbox || {};
        return [
            { label: `Needs reply (${inbox.needsReplyCount || 0})`, value: 'needsReply' },
            { label: `Unread (${inbox.unreadCount || 0})`, value: 'unread' },
            { label: `Ideas (${inbox.ideaCount || 0})`, value: 'ideas' },
            { label: 'All', value: 'all' }
        ];
    }

    get categoryOptions() {
        return [{ label: 'Any category', value: '' }, ...CATEGORIES.map((value) => ({ label: value, value }))];
    }

    get comments() {
        return (this.inbox?.comments || []).map((comment) => {
            const actions = [];
            if (comment.replyUrl) {
                actions.push({ label: 'Reply on platform', value: 'open', iconName: 'utility:reply' });
            }
            if (comment.isUnread) {
                actions.push({ label: 'Mark as read', value: 'read', iconName: 'utility:preview' });
            }
            if (!comment.isOwnerReply && comment.status !== 'Ignored') {
                actions.push({ label: 'No reply needed', value: 'ignore', iconName: 'utility:close' });
            }
            if (!comment.isOwnerReply && !comment.isConverted) {
                actions.push({ label: 'Make it an idea', value: 'idea', iconName: 'utility:light_bulb' });
            }
            return {
                ...comment,
                actions,
                publishedTime: comment.publishedAt ? new Date(comment.publishedAt).getTime() : null
            };
        });
    }

    get hasComments() {
        return this.comments.length > 0;
    }

    get emptyLabel() {
        return EMPTY_LABELS[this.filter] || EMPTY_LABELS.all;
    }

    get markAllDisabled() {
        return !this.comments.some((comment) => comment.isUnread);
    }

    async handleFilter(event) {
        this.filter = event.detail.value;
        await this.load();
    }

    async handleCategory(event) {
        this.category = event.detail.value;
        await this.load();
    }

    async handleTileAction(event) {
        const commentId = event.currentTarget.dataset.id;
        const action = event.detail.action.value;
        const comment = this.comments.find((row) => row.recordId === commentId);
        if (action === 'open') {
            this[NavigationMixin.Navigate]({ type: 'standard__webPage', attributes: { url: comment.replyUrl } });
            return;
        }
        if (action === 'read') {
            await this.run(() => markReviewed({ commentIds: [commentId] }), 'Unable to mark the comment as read.');
        } else if (action === 'ignore') {
            await this.run(() => ignore({ commentIds: [commentId] }), 'Unable to update the comment.');
        } else if (action === 'idea') {
            await this.run(async () => {
                const ideaId = await convertCommentToIdea({ commentId });
                this.dispatchEvent(new ShowToastEvent({ title: 'Idea created', message: 'Find it in the Idea column of the pipeline.', variant: 'success' }));
                return ideaId;
            }, 'Unable to create the idea.');
        }
    }

    async handleMarkAllRead() {
        const ids = this.comments.filter((comment) => comment.isUnread).map((comment) => comment.recordId);
        await this.run(() => markReviewed({ commentIds: ids }), 'Unable to mark comments as read.');
    }

    async run(action, fallback) {
        this.errorMessage = undefined;
        try {
            await action();
            await this.load();
        } catch (error) {
            this.errorMessage = message(error, fallback);
        }
    }
}

function message(error, fallback) {
    return error?.body?.message || error?.message || fallback;
}