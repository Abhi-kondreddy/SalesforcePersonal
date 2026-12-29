import { LightningElement } from 'lwc';
import getUnlinkedPosts from '@salesforce/apex/PostedContentController.getUnlinkedPosts';
import getLinkableIdeas from '@salesforce/apex/PostedContentController.getLinkableIdeas';
import linkPost from '@salesforce/apex/PostedContentController.linkPost';

const COLUMNS = [
    { label: 'Post', fieldName: 'url', type: 'url', typeAttributes: { label: { fieldName: 'title' }, target: '_self' } },
    { label: 'Type', fieldName: 'contentType', initialWidth: 90 },
    { label: 'Published', fieldName: 'publishedAt', type: 'date', initialWidth: 130 },
    { label: 'Views', fieldName: 'views', type: 'number', initialWidth: 100 }
];

export default class UnlinkedPosts extends LightningElement {
    posts = [];
    ideaOptions = [];
    selectedRows = [];
    selectedIdeaId;
    errorMessage;
    isLoading = true;
    isReady = false;
    columns = COLUMNS;

    connectedCallback() {
        this.load();
    }

    async load() {
        this.isLoading = true;
        this.errorMessage = undefined;
        try {
            const [posts, ideas] = await Promise.all([getUnlinkedPosts(), getLinkableIdeas()]);
            this.posts = posts.map((post) => ({ ...post, url: `/lightning/r/Posted_Content__c/${post.recordId}/view` }));
            this.ideaOptions = ideas;
            this.selectedRows = [];
            this.isReady = true;
        } catch (error) {
            this.errorMessage = message(error, 'Unable to load posts.');
        } finally {
            this.isLoading = false;
        }
    }

    get hasPosts() {
        return this.posts.length > 0;
    }

    get cardTitle() {
        return `Posts without an idea (${this.posts.length})`;
    }

    get linkDisabled() {
        return this.selectedRows.length === 0 || !this.selectedIdeaId;
    }

    handleRowSelection(event) {
        this.selectedRows = event.detail.selectedRows.map((row) => row.recordId);
    }

    handleIdea(event) {
        this.selectedIdeaId = event.detail.value;
    }

    async handleLink() {
        try {
            await linkPost({ postId: this.selectedRows[0], ideaId: this.selectedIdeaId });
            this.selectedIdeaId = undefined;
            await this.load();
        } catch (error) {
            this.errorMessage = message(error, 'Unable to link the post.');
        }
    }
}

function message(error, fallback) {
    return error?.body?.message || error?.message || fallback;
}