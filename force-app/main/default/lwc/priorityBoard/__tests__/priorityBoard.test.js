import { createElement } from 'lwc';
import PriorityBoard from 'c/priorityBoard';

describe('c-priority-board', () => {
    afterEach(() => {
        while (document.body.firstChild) {
            document.body.removeChild(document.body.firstChild);
        }
    });

    it('marks an item that still needs a daily update', async () => {
        const element = createElement('c-priority-board', { is: PriorityBoard });
        element.items = [
            {
                recordId: 'a01',
                name: 'Learn Apex',
                type: 'Work',
                subType: 'Learning',
                priorityLevel: 'High',
                loggedToday: false,
                needsUpdate: true,
                progressPercent: 20
            }
        ];
        document.body.appendChild(element);
        await Promise.resolve();

        const text = element.shadowRoot.textContent;
        expect(text).toContain('Learn Apex');
        expect(text).toContain('Needs update');
        expect(text).toContain('20%');
        expect(text).toContain('Log progress');
    });

    it('shows the status for an item that does not need daily updates', async () => {
        const element = createElement('c-priority-board', { is: PriorityBoard });
        element.items = [{ recordId: 'a02', name: 'Paused task', status: 'On Hold', loggedToday: false, needsUpdate: false }];
        document.body.appendChild(element);
        await Promise.resolve();

        const text = element.shadowRoot.textContent;
        expect(text).toContain('On Hold');
        expect(text).not.toContain('Needs update');
    });

    it('shows an empty state', async () => {
        const element = createElement('c-priority-board', { is: PriorityBoard });
        element.items = [];
        document.body.appendChild(element);
        await Promise.resolve();
        expect(element.shadowRoot.textContent).toContain('Nothing on the priority list.');
    });
});
