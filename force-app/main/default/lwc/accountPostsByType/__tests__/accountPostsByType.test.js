import { createElement } from 'lwc';
import AccountPostsByType from 'c/accountPostsByType';
import getAccountPosts from '@salesforce/apex/PostedContentController.getAccountPosts';

jest.mock('@salesforce/apex/PostedContentController.getAccountPosts', () => ({ default: jest.fn() }), { virtual: true });

const flush = async () => {
    for (let i = 0; i < 6; i++) {
        // eslint-disable-next-line no-await-in-loop
        await Promise.resolve();
    }
};

function mount(props) {
    const element = createElement('c-account-posts-by-type', { is: AccountPostsByType });
    Object.assign(element, props);
    document.body.appendChild(element);
    return element;
}

describe('c-account-posts-by-type', () => {
    afterEach(() => {
        while (document.body.firstChild) {
            document.body.removeChild(document.body.firstChild);
        }
        jest.clearAllMocks();
    });

    it('loads the configured types and links each row to its record', async () => {
        getAccountPosts.mockResolvedValue([{ recordId: 'a0P1', title: 'Ramappa ride', views: 120 }]);
        const element = mount({ recordId: 'a0T1', title: 'Shorts', contentTypes: 'Short, Reel' });
        await flush();

        expect(getAccountPosts).toHaveBeenCalledWith({ accountId: 'a0T1', contentTypes: ['Short', 'Reel'] });
        expect(element.shadowRoot.querySelector('lightning-card').title).toBe('Shorts (1)');
        const table = element.shadowRoot.querySelector('lightning-datatable');
        expect(table.data[0].recordUrl).toBe('/lightning/r/Posted_Content__c/a0P1/view');
    });

    it('shows an empty message and reloads on refresh', async () => {
        getAccountPosts.mockResolvedValue([]);
        const element = mount({ recordId: 'a0T1', title: 'Live Streams', contentTypes: 'Live' });
        await flush();
        expect(element.shadowRoot.textContent).toContain('No live streams yet.');

        element.shadowRoot.querySelector('lightning-button-icon').click();
        await flush();
        expect(getAccountPosts).toHaveBeenCalledTimes(2);
    });

    it('shows load errors', async () => {
        getAccountPosts.mockRejectedValue({ body: { message: 'No access' } });
        const element = mount({ recordId: 'a0T1' });
        await flush();
        expect(element.shadowRoot.textContent).toContain('No access');
    });
});
