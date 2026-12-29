import { LightningElement, wire } from 'lwc';
import { CurrentPageReference } from 'lightning/navigation';
import { ShowToastEvent } from 'lightning/platformShowToastEvent';
import getAccounts from '@salesforce/apex/SocialLoggerController.getAccounts';
import getManualPosts from '@salesforce/apex/SocialLoggerController.getManualPosts';
import logAccountSnapshot from '@salesforce/apex/SocialLoggerController.logAccountSnapshot';
import logManualPost from '@salesforce/apex/SocialLoggerController.logManualPost';
import getLinkableIdeas from '@salesforce/apex/PostedContentController.getLinkableIdeas';

const NEW_POST = 'new';
const SNAPSHOT_FIELDS = [
    { key: 'followers', label: 'Followers' },
    { key: 'following', label: 'Following' },
    { key: 'totalPosts', label: 'Posts' },
    { key: 'reach', label: 'Reach' },
    { key: 'impressions', label: 'Impressions' },
    { key: 'profileViews', label: 'Profile views' },
    { key: 'websiteClicks', label: 'Website clicks' },
    { key: 'totalViews', label: 'Total views' }
];
const POST_METRIC_FIELDS = [
    { key: 'views', label: 'Views' },
    { key: 'likes', label: 'Likes' },
    { key: 'comments', label: 'Comments' },
    { key: 'shares', label: 'Shares' },
    { key: 'saves', label: 'Saves' },
    { key: 'reach', label: 'Reach' }
];
const TYPES = ['Reel', 'Post', 'Carousel', 'Story', 'Video', 'Short', 'Live'];

export default class QuickSocialLogger extends LightningElement {
    accounts = [];
    accountId;
    manualPosts = [];
    ideaOptions = [];
    mode = 'followers';
    snapshotDate = todayIso();
    snapshot = {};
    postId = NEW_POST;
    post = { contentType: 'Reel' };
    errorMessage;
    isLoading = true;
    isReady = false;
    isSaving = false;

    @wire(CurrentPageReference)
    pageRef(ref) {
        const requested = ref?.state?.c__accountId;
        if (requested && requested !== this.accountId) {
            this.accountId = requested;
            if (this.isReady) {
                this.loadPosts();
            }
        }
    }

    connectedCallback() {
        this.load();
    }

    async load() {
        this.isLoading = true;
        try {
            const [accounts, ideas] = await Promise.all([getAccounts(), getLinkableIdeas()]);
            this.accounts = accounts;
            this.ideaOptions = [{ label: 'None', value: '' }, ...ideas];
            const firstManual = accounts.find((account) => account.isManual) || accounts[0];
            if (firstManual && !this.accountId) {
                this.accountId = firstManual.recordId;
            }
            if (this.accountId) {
                await this.loadPosts();
            }
            this.isReady = true;
        } catch (error) {
            this.errorMessage = message(error, 'Unable to load accounts.');
        } finally {
            this.isLoading = false;
        }
    }

    async loadPosts() {
        this.manualPosts = this.accountId ? await getManualPosts({ accountId: this.accountId }) : [];
    }

    get hasAccounts() {
        return this.accounts.length > 0;
    }

    get accountOptions() {
        return this.accounts.map((account) => ({ label: `${account.name} (${account.platform || 'Other'})`, value: account.recordId }));
    }

    get selectedAccount() {
        return this.accounts.find((account) => account.recordId === this.accountId);
    }

    get modeOptions() {
        return [
            { label: 'Followers', value: 'followers' },
            { label: 'Post stats', value: 'post' }
        ];
    }

    get isFollowers() {
        return this.mode === 'followers';
    }

    get isPost() {
        return this.mode === 'post';
    }

    get isNewPost() {
        return this.postId === NEW_POST;
    }

    get snapshotFields() {
        return SNAPSHOT_FIELDS.map((field) => ({ ...field, value: this.snapshot[field.key] }));
    }

    get postMetricFields() {
        return POST_METRIC_FIELDS.map((field) => ({ ...field, value: this.post[field.key] }));
    }

    get postOptions() {
        return [{ label: 'New post', value: NEW_POST }, ...this.manualPosts.map((post) => ({ label: post.title, value: post.recordId }))];
    }

    get typeOptions() {
        return TYPES.map((value) => ({ label: value, value }));
    }

    async handleAccount(event) {
        this.accountId = event.detail.value;
        this.postId = NEW_POST;
        await this.loadPosts();
    }

    handleMode(event) {
        this.mode = event.detail.value;
        this.errorMessage = undefined;
    }

    handleSnapshotDate(event) {
        this.snapshotDate = event.target.value;
    }

    handleSnapshotField(event) {
        this.snapshot = { ...this.snapshot, [event.target.dataset.field]: toNumber(event.target.value) };
    }

    handlePost(event) {
        this.postId = event.detail.value;
        const existing = this.manualPosts.find((post) => post.recordId === this.postId);
        this.post = existing ? { title: existing.title, url: existing.url, contentType: existing.contentType } : { contentType: 'Reel' };
    }

    handlePostField(event) {
        const field = event.target.dataset.field;
        const raw = event.target.value;
        const numeric = POST_METRIC_FIELDS.some((item) => item.key === field);
        this.post = { ...this.post, [field]: numeric ? toNumber(raw) : raw };
    }

    handlePostCombo(event) {
        this.post = { ...this.post, [event.target.dataset.field]: event.detail.value };
    }

    async handleSaveSnapshot() {
        this.errorMessage = undefined;
        this.isSaving = true;
        try {
            await logAccountSnapshot({ input: { accountId: this.accountId, snapshotDate: this.snapshotDate || null, ...this.snapshot } });
            this.snapshot = {};
            this.toast('Snapshot saved', 'Follower numbers are updated.');
            await this.load();
        } catch (error) {
            this.errorMessage = message(error, 'Unable to save the snapshot.');
        } finally {
            this.isSaving = false;
        }
    }

    async handleSavePost() {
        this.errorMessage = undefined;
        if (this.isNewPost && !(this.post.title || '').trim()) {
            this.errorMessage = 'Add a title or caption.';
            return;
        }
        this.isSaving = true;
        try {
            await logManualPost({
                input: {
                    ...this.post,
                    ideaId: this.post.ideaId || null,
                    publishedDate: this.post.publishedDate || null,
                    accountId: this.accountId,
                    postId: this.isNewPost ? null : this.postId
                }
            });
            this.post = { contentType: 'Reel' };
            this.postId = NEW_POST;
            this.toast('Post saved', "Today's stats are recorded.");
            await this.loadPosts();
        } catch (error) {
            this.errorMessage = message(error, 'Unable to save the post.');
        } finally {
            this.isSaving = false;
        }
    }

    toast(title, text) {
        this.dispatchEvent(new ShowToastEvent({ title, message: text, variant: 'success' }));
    }
}

function message(error, fallback) {
    return error?.body?.message || error?.message || fallback;
}

function toNumber(value) {
    return value === '' || value == null ? null : Number(value);
}

function todayIso() {
    const now = new Date();
    return `${now.getFullYear()}-${String(now.getMonth() + 1).padStart(2, '0')}-${String(now.getDate()).padStart(2, '0')}`;
}