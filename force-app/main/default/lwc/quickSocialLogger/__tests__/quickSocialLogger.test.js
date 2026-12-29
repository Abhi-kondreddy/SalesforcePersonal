import { createElement } from 'lwc';
import QuickSocialLogger from 'c/quickSocialLogger';
import getAccounts from '@salesforce/apex/SocialLoggerController.getAccounts';
import getManualPosts from '@salesforce/apex/SocialLoggerController.getManualPosts';
import logAccountSnapshot from '@salesforce/apex/SocialLoggerController.logAccountSnapshot';
import logManualPost from '@salesforce/apex/SocialLoggerController.logManualPost';
import getLinkableIdeas from '@salesforce/apex/PostedContentController.getLinkableIdeas';

jest.mock('@salesforce/apex/SocialLoggerController.getAccounts', () => ({ default: jest.fn() }), { virtual: true });
jest.mock('@salesforce/apex/SocialLoggerController.getManualPosts', () => ({ default: jest.fn() }), { virtual: true });
jest.mock('@salesforce/apex/SocialLoggerController.logAccountSnapshot', () => ({ default: jest.fn() }), { virtual: true });
jest.mock('@salesforce/apex/SocialLoggerController.logManualPost', () => ({ default: jest.fn() }), { virtual: true });
jest.mock('@salesforce/apex/PostedContentController.getLinkableIdeas', () => ({ default: jest.fn() }), { virtual: true });

const ACCOUNTS = [
    { recordId: 'a0A1', name: 'My Channel', platform: 'YouTube', isManual: false },
    { recordId: 'a0A2', name: 'My Insta', platform: 'Instagram', isManual: true }
];

const flush = async () => {
    for (let i = 0; i < 8; i++) {
        // eslint-disable-next-line no-await-in-loop
        await Promise.resolve();
    }
};

const create = async () => {
    const element = createElement('c-quick-social-logger', { is: QuickSocialLogger });
    document.body.appendChild(element);
    await flush();
    return element;
};

const change = (input, value) => {
    input.value = value;
    input.dispatchEvent(new CustomEvent('change'));
};

describe('c-quick-social-logger', () => {
    beforeEach(() => {
        getAccounts.mockResolvedValue(ACCOUNTS);
        getLinkableIdeas.mockResolvedValue([{ label: 'Sunset reel (Posted)', value: 'a0X1' }]);
        getManualPosts.mockResolvedValue([{ recordId: 'a0P1', title: 'Old reel', contentType: 'Reel' }]);
    });

    afterEach(() => {
        while (document.body.firstChild) {
            document.body.removeChild(document.body.firstChild);
        }
        jest.clearAllMocks();
    });

    it('picks the manual account and saves a follower snapshot', async () => {
        logAccountSnapshot.mockResolvedValue('a0S1');
        const element = await create();
        const toast = jest.fn();
        element.addEventListener('lightning__showtoast', toast);

        expect(element.shadowRoot.querySelector('lightning-combobox').value).toBe('a0A2');
        expect(getManualPosts).toHaveBeenCalledWith({ accountId: 'a0A2' });

        change(element.shadowRoot.querySelector('lightning-input[data-field="followers"]'), '850');
        change(element.shadowRoot.querySelector('lightning-input[data-field="reach"]'), '');
        element.shadowRoot.querySelector('.save-snapshot').click();
        await flush();

        const input = logAccountSnapshot.mock.calls[0][0].input;
        expect(input.accountId).toBe('a0A2');
        expect(input.followers).toBe(850);
        expect(input.reach).toBeNull();
        expect(toast).toHaveBeenCalled();
    });

    it('requires a title for a new post, then saves it with metrics and an idea', async () => {
        logManualPost.mockResolvedValue('a0P2');
        const element = await create();

        element.shadowRoot.querySelector('lightning-radio-group').dispatchEvent(new CustomEvent('change', { detail: { value: 'post' } }));
        await flush();
        element.shadowRoot.querySelector('.save-post').click();
        await flush();
        expect(logManualPost).not.toHaveBeenCalled();
        expect(element.shadowRoot.textContent).toContain('Add a title or caption.');

        change(element.shadowRoot.querySelector('lightning-input[data-field="title"]'), 'Sunset reel');
        change(element.shadowRoot.querySelector('lightning-input[data-field="views"]'), '2000');
        element.shadowRoot
            .querySelector('lightning-combobox[data-field="ideaId"]')
            .dispatchEvent(new CustomEvent('change', { detail: { value: 'a0X1' } }));
        element.shadowRoot.querySelector('.save-post').click();
        await flush();

        const input = logManualPost.mock.calls[0][0].input;
        expect(input.title).toBe('Sunset reel');
        expect(input.views).toBe(2000);
        expect(input.ideaId).toBe('a0X1');
        expect(input.contentType).toBe('Reel');
        expect(input.postId).toBeNull();
    });

    it('updates an existing manual post', async () => {
        logManualPost.mockResolvedValue('a0P1');
        const element = await create();

        element.shadowRoot.querySelector('lightning-radio-group').dispatchEvent(new CustomEvent('change', { detail: { value: 'post' } }));
        await flush();
        const postPicker = [...element.shadowRoot.querySelectorAll('lightning-combobox')].find((box) =>
            (box.options || []).some((option) => option.value === 'new')
        );
        postPicker.dispatchEvent(new CustomEvent('change', { detail: { value: 'a0P1' } }));
        await flush();
        element.shadowRoot.querySelector('.save-post').click();
        await flush();

        const input = logManualPost.mock.calls[0][0].input;
        expect(input.postId).toBe('a0P1');
        expect(input.title).toBe('Old reel');
    });

    it('shows save errors', async () => {
        logAccountSnapshot.mockRejectedValue({ body: { message: 'Enter at least followers' } });
        const element = await create();
        element.shadowRoot.querySelector('.save-snapshot').click();
        await flush();
        expect(element.shadowRoot.textContent).toContain('Enter at least followers');
    });
});
