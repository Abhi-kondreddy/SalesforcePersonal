import { LightningElement, api } from 'lwc';
import getAccountPosts from '@salesforce/apex/PostedContentController.getAccountPosts';

const COLUMNS = [
    { label: 'Title', fieldName: 'recordUrl', type: 'url', typeAttributes: { label: { fieldName: 'title' }, target: '_self' } },
    { label: 'Published', fieldName: 'publishedAt', type: 'date', initialWidth: 120 },
    { label: 'Views', fieldName: 'views', type: 'number', initialWidth: 90 },
    { label: 'Likes', fieldName: 'likes', type: 'number', initialWidth: 80 },
    { label: 'Comments', fieldName: 'comments', type: 'number', initialWidth: 100 },
    { label: 'Status', fieldName: 'availability', initialWidth: 90 },
    { label: 'Watch', fieldName: 'url', type: 'url', initialWidth: 80, typeAttributes: { label: 'Open', target: '_blank' } }
];

export default class AccountPostsByType extends LightningElement {
    @api recordId;
    @api title = 'Videos';
    @api contentTypes = 'Video';
    @api iconName = 'utility:video';

    posts = [];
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
            const rows = await getAccountPosts({ accountId: this.recordId, contentTypes: this.typeList });
            this.posts = rows.map((row) => ({ ...row, recordUrl: `/lightning/r/Posted_Content__c/${row.recordId}/view` }));
            this.isReady = true;
        } catch (error) {
            this.errorMessage = error?.body?.message || error?.message || 'Unable to load posts.';
        } finally {
            this.isLoading = false;
        }
    }

    get typeList() {
        return (this.contentTypes || '')
            .split(',')
            .map((value) => value.trim())
            .filter((value) => value);
    }

    get hasPosts() {
        return this.posts.length > 0;
    }

    get cardTitle() {
        return `${this.title} (${this.posts.length})`;
    }

    get emptyMessage() {
        return `No ${this.title.toLowerCase()} yet.`;
    }
}