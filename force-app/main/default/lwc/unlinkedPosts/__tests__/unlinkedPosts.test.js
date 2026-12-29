import { createElement } from 'lwc';
import UnlinkedPosts from 'c/unlinkedPosts';
import getUnlinkedPosts from '@salesforce/apex/PostedContentController.getUnlinkedPosts';
import getLinkableIdeas from '@salesforce/apex/PostedContentController.getLinkableIdeas';
import linkPost from '@salesforce/apex/PostedContentController.linkPost';

jest.mock('@salesforce/apex/PostedContentController.getUnlinkedPosts', () => ({ default: jest.fn() }), { virtual: true });
jest.mock('@salesforce/apex/PostedContentController.getLinkableIdeas', () => ({ default: jest.fn() }), { virtual: true });
jest.mock('@salesforce/apex/PostedContentController.linkPost', () => ({ default: jest.fn() }), { virtual: true });

const flush = async () => {
    for (let i = 0; i < 6; i++) {
        // eslint-disable-next-line no-await-in-loop
        await Promise.resolve();
    }
};

describe('c-unlinked-posts', () => {
    afterEach(() => {
        while (document.body.firstChild) {
            document.body.removeChild(document.body.firstChild);
        }
        jest.clearAllMocks();
    });

    it('links the selected post to the chosen idea', async () => {
        getUnlinkedPosts.mockResolvedValueOnce([{ recordId: 'a0P1', title: 'Bali vlog', views: 500 }]).mockResolvedValue([]);
        getLinkableIdeas.mockResolvedValue([{ label: 'Bali vlog (Editing)', value: 'a0X1' }]);
        linkPost.mockResolvedValue();
        const element = createElement('c-unlinked-posts', { is: UnlinkedPosts });
        document.body.appendChild(element);
        await flush();

        const table = element.shadowRoot.querySelector('lightning-datatable');
        expect(table.data[0].url).toBe('/lightning/r/Posted_Content__c/a0P1/view');
        expect(element.shadowRoot.querySelector('.link-button').disabled).toBe(true);

        table.dispatchEvent(new CustomEvent('rowselection', { detail: { selectedRows: [{ recordId: 'a0P1' }] } }));
        element.shadowRoot.querySelector('lightning-combobox').dispatchEvent(new CustomEvent('change', { detail: { value: 'a0X1' } }));
        await flush();
        const button = element.shadowRoot.querySelector('.link-button');
        expect(button.disabled).toBe(false);
        button.click();
        await flush();

        expect(linkPost).toHaveBeenCalledWith({ postId: 'a0P1', ideaId: 'a0X1' });
        expect(element.shadowRoot.textContent).toContain('Every posted video is linked to an idea.');
    });

    it('shows load errors', async () => {
        getUnlinkedPosts.mockRejectedValue({ body: { message: 'No access' } });
        getLinkableIdeas.mockResolvedValue([]);
        const element = createElement('c-unlinked-posts', { is: UnlinkedPosts });
        document.body.appendChild(element);
        await flush();
        expect(element.shadowRoot.textContent).toContain('No access');
    });
});
