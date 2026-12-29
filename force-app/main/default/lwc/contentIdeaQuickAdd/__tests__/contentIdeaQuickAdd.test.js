import { createElement } from 'lwc';
import ContentIdeaQuickAdd from 'c/contentIdeaQuickAdd';
import quickAddIdea from '@salesforce/apex/ContentIdeaController.quickAddIdea';

jest.mock('@salesforce/apex/ContentIdeaController.quickAddIdea', () => ({ default: jest.fn() }), { virtual: true });

const flush = async () => {
    for (let i = 0; i < 5; i++) {
        // eslint-disable-next-line no-await-in-loop
        await Promise.resolve();
    }
};

describe('c-content-idea-quick-add', () => {
    afterEach(() => {
        while (document.body.firstChild) {
            document.body.removeChild(document.body.firstChild);
        }
        jest.clearAllMocks();
    });

    it('asks for a title before saving', async () => {
        const element = createElement('c-content-idea-quick-add', { is: ContentIdeaQuickAdd });
        document.body.appendChild(element);

        element.shadowRoot.querySelector('lightning-button').click();
        await flush();

        expect(quickAddIdea).not.toHaveBeenCalled();
        expect(element.shadowRoot.textContent).toContain('Add a working title.');
    });

    it('saves the idea with the chosen format and fires saved', async () => {
        quickAddIdea.mockResolvedValue('a0X000000000001');
        const element = createElement('c-content-idea-quick-add', { is: ContentIdeaQuickAdd });
        const saved = jest.fn();
        element.addEventListener('saved', saved);
        document.body.appendChild(element);

        const title = element.shadowRoot.querySelector('lightning-input');
        title.value = '  Bali vlog  ';
        title.dispatchEvent(new CustomEvent('change'));
        element.shadowRoot.querySelector('lightning-radio-group').dispatchEvent(new CustomEvent('change', { detail: { value: 'Short' } }));
        const hook = element.shadowRoot.querySelector('lightning-textarea');
        hook.value = 'Wait for the sunset';
        hook.dispatchEvent(new CustomEvent('change'));
        element.shadowRoot.querySelector('lightning-button').click();
        await flush();

        expect(quickAddIdea).toHaveBeenCalledWith({ name: 'Bali vlog', format: 'Short', hook: 'Wait for the sunset' });
        expect(saved).toHaveBeenCalledTimes(1);
        expect(saved.mock.calls[0][0].detail.recordId).toBe('a0X000000000001');
    });

    it('shows the server error', async () => {
        quickAddIdea.mockRejectedValue({ body: { message: 'Name too long' } });
        const element = createElement('c-content-idea-quick-add', { is: ContentIdeaQuickAdd });
        document.body.appendChild(element);

        const title = element.shadowRoot.querySelector('lightning-input');
        title.value = 'Idea';
        title.dispatchEvent(new CustomEvent('change'));
        element.shadowRoot.querySelector('lightning-button').click();
        await flush();

        expect(element.shadowRoot.textContent).toContain('Name too long');
    });
});
