import { LightningElement, api } from 'lwc';

export default class PriorityBoard extends LightningElement {
    @api emptyLabel = 'Nothing on the priority list.';
    _items = [];

    @api
    get items() {
        return this._items;
    }

    set items(value) {
        this._items = (value || []).map((item) => {
            const percent = Number(item.progressPercent || 0);
            const logged = item.loggedToday === true;
            let badge = item.status;
            let badgeClass = 'badge';
            if (logged) {
                badge = 'Logged today';
                badgeClass = 'badge badge-good';
            } else if (item.needsUpdate === true) {
                badge = 'Needs update';
                badgeClass = 'badge badge-warn';
            }
            return {
                ...item,
                badge,
                badgeClass,
                meta: [item.type, item.subType, item.priorityLevel, item.contentIdeaName].filter(Boolean).join(' · '),
                barStyle: `width: ${Math.max(0, Math.min(percent, 100))}%`,
                percentLabel: `${Math.round(percent)}%`
            };
        });
    }

    get isEmpty() {
        return this._items.length === 0;
    }

    handleLog(event) {
        const recordId = event.currentTarget.dataset.id;
        const todo = this._items.find((item) => item.recordId === recordId);
        this.dispatchEvent(new CustomEvent('logprogress', { detail: { todo } }));
    }
}