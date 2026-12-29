import { createElement } from 'lwc';
import ContentCommentsInbox from 'c/contentCommentsInbox';
import getInbox from '@salesforce/apex/ContentCommentController.getInbox';
import markReviewed from '@salesforce/apex/ContentCommentController.markReviewed';
import ignore from '@salesforce/apex/ContentCommentController.ignore';
import convertCommentToIdea from '@salesforce/apex/ContentIdeaController.convertCommentToIdea';

jest.mock('@salesforce/apex/ContentCommentController.getInbox', () => ({ default: jest.fn() }), { virtual: true });
jest.mock('@salesforce/apex/ContentCommentController.markReviewed', () => ({ default: jest.fn() }), { virtual: true });
jest.mock('@salesforce/apex/ContentCommentController.ignore', () => ({ default: jest.fn() }), { virtual: true });
jest.mock('@salesforce/apex/ContentIdeaController.convertCommentToIdea', () => ({ default: jest.fn() }), { virtual: true });

const INBOX = {
    filter: 'needsReply',
    needsReplyCount: 2,
    unreadCount: 1,
    ideaCount: 1,
    comments: [
        {
            recordId: 'a0C1',
            author: 'Fan',
            text: 'Can you make a video on Bali?',
            category: 'Idea',
            status: 'New',
            isUnread: true,
            isConverted: false,
            publishedAt: '2026-12-22T10:00:00.000Z',
            replyUrl: 'https://www.youtube.com/watch?v=VID1&lc=C1'
        }
    ]
};

const flush = async () => {
    for (let i = 0; i < 6; i++) {
        // eslint-disable-next-line no-await-in-loop
        await Promise.resolve();
    }
};

const create = async () => {
    const element = createElement('c-content-comments-inbox', { is: ContentCommentsInbox });
    document.body.appendChild(element);
    await flush();
    return element;
};

describe('c-content-comments-inbox', () => {
    afterEach(() => {
        while (document.body.firstChild) {
            document.body.removeChild(document.body.firstChild);
        }
        jest.clearAllMocks();
    });

    it('shows counts on the filters and actions on each comment', async () => {
        getInbox.mockResolvedValue(INBOX);
        const element = await create();

        expect(getInbox).toHaveBeenCalledWith({ filter: 'needsReply', category: null, postId: null });
        const filter = element.shadowRoot.querySelector('lightning-radio-group');
        expect(filter.options.map((option) => option.label)).toEqual(['Needs reply (2)', 'Unread (1)', 'Ideas (1)', 'All']);
        const tile = element.shadowRoot.querySelector('lightning-tile');
        expect(tile.label).toBe('Fan');
        expect(tile.actions.map((action) => action.value)).toEqual(['open', 'read', 'ignore', 'idea']);
        expect(element.shadowRoot.querySelector('.mark-all').disabled).toBe(false);
    });

    it('reloads when the filter or category changes', async () => {
        getInbox.mockResolvedValue(INBOX);
        const element = await create();

        element.shadowRoot.querySelector('lightning-radio-group').dispatchEvent(new CustomEvent('change', { detail: { value: 'ideas' } }));
        await flush();
        element.shadowRoot.querySelector('lightning-combobox').dispatchEvent(new CustomEvent('change', { detail: { value: 'Question' } }));
        await flush();

        expect(getInbox).toHaveBeenLastCalledWith({ filter: 'ideas', category: 'Question', postId: null });
    });

    it('marks read, ignores, and converts comments', async () => {
        getInbox.mockResolvedValue(INBOX);
        markReviewed.mockResolvedValue();
        ignore.mockResolvedValue();
        convertCommentToIdea.mockResolvedValue('a0X9');
        const element = await create();
        const toast = jest.fn();
        element.addEventListener('lightning__showtoast', toast);

        const tile = element.shadowRoot.querySelector('lightning-tile');
        tile.dispatchEvent(new CustomEvent('tileaction', { detail: { action: { value: 'read' } } }));
        await flush();
        expect(markReviewed).toHaveBeenCalledWith({ commentIds: ['a0C1'] });

        tile.dispatchEvent(new CustomEvent('tileaction', { detail: { action: { value: 'ignore' } } }));
        await flush();
        expect(ignore).toHaveBeenCalledWith({ commentIds: ['a0C1'] });

        tile.dispatchEvent(new CustomEvent('tileaction', { detail: { action: { value: 'idea' } } }));
        await flush();
        expect(convertCommentToIdea).toHaveBeenCalledWith({ commentId: 'a0C1' });
        expect(toast).toHaveBeenCalled();

        element.shadowRoot.querySelector('.mark-all').click();
        await flush();
        expect(markReviewed).toHaveBeenCalledTimes(2);
    });

    it('flags the owner comment as yours and hides triage actions on it', async () => {
        getInbox.mockResolvedValue({
            ...INBOX,
            filter: 'all',
            comments: [{ ...INBOX.comments[0], recordId: 'a0C2', author: '@me', isOwnerReply: true, isUnread: false, status: 'Reviewed', category: 'Other' }]
        });
        const element = await create();

        const badges = [...element.shadowRoot.querySelectorAll('lightning-badge')].map((badge) => badge.label);
        expect(badges).toContain('Yours');
        const tile = element.shadowRoot.querySelector('lightning-tile');
        expect(tile.actions.map((action) => action.value)).toEqual(['open']);
    });

    it('shows an empty message for the filter', async () => {
        getInbox.mockResolvedValue({ ...INBOX, needsReplyCount: 0, comments: [] });
        const element = await create();
        expect(element.shadowRoot.textContent).toContain('Nothing is waiting for a reply.');
    });
});
