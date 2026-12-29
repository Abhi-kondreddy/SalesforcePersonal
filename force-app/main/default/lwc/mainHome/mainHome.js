import { LightningElement } from 'lwc';
import { RefreshEvent, registerRefreshHandler, unregisterRefreshHandler } from 'lightning/refresh';
import getHomeSnapshot from '@salesforce/apex/ToDoController.getHomeSnapshot';
import MainShortcutModal from 'c/mainShortcutModal';
import TodoProgressLogger from 'c/todoProgressLogger';

const VIEWS = [
    { key: 'today', label: 'Today' },
    { key: 'priority', label: 'Priority' },
    { key: 'todo', label: 'To-Do' },
    { key: 'fitness', label: 'Fitness' },
    { key: 'travel', label: 'Travel' }
];

const SHORTCUTS = [
    { key: 'expense', label: 'Add Expense', icon: 'utility:moneybag' },
    { key: 'food', label: 'Log Food', icon: 'utility:food_and_drink' },
    { key: 'cardio', label: 'Log Cardio', icon: 'utility:activity' },
    { key: 'exercise', label: 'Log Workout', icon: 'utility:favorite' },
    { key: 'weight', label: 'Weigh-in', icon: 'utility:metrics' },
    { key: 'todo', label: 'Add To-Do', icon: 'utility:task' },
    { key: 'idea', label: 'Add Idea', icon: 'utility:video' },
    { key: 'progress', label: 'Log Progress', icon: 'utility:check' }
];

export default class MainHome extends LightningElement {
    view = 'today';
    snapshot;
    errorMessage;
    isLoading = true;
    clientDate = localDateIso();

    connectedCallback() {
        this.refreshHandlerId = registerRefreshHandler(this, this.load);
        this.load();
    }

    disconnectedCallback() {
        unregisterRefreshHandler(this.refreshHandlerId);
    }

    async load() {
        this.clientDate = localDateIso();
        this.isLoading = true;
        this.errorMessage = undefined;
        try {
            this.snapshot = await getHomeSnapshot({ clientDate: this.clientDate });
            const list = this.template.querySelector('c-todo-master-list');
            if (list) {
                list.refresh();
            }
        } catch (error) {
            this.errorMessage = error?.body?.message || error?.message || 'Unable to load home.';
        } finally {
            this.isLoading = false;
        }
    }

    get greeting() {
        const hour = new Date().getHours();
        const hello = hour < 12 ? 'Good morning' : hour < 17 ? 'Good afternoon' : 'Good evening';
        return this.snapshot?.userName ? `${hello}, ${this.snapshot.userName}` : hello;
    }

    get todayLabel() {
        if (!this.snapshot?.snapshotDate) {
            return '';
        }
        const [year, month, day] = this.snapshot.snapshotDate.split('-').map(Number);
        return new Intl.DateTimeFormat(undefined, { weekday: 'long', month: 'long', day: 'numeric' }).format(
            new Date(year, month - 1, day)
        );
    }

    get summary() {
        const priority = this.snapshot?.priorityCount || 0;
        const needs = this.snapshot?.needsUpdateCount || 0;
        const done = this.snapshot?.fitnessCompletedCount || 0;
        const total = this.snapshot?.fitnessTotalCount || 0;
        const unread = this.snapshot?.unreadCommentCount || 0;
        return [
            { key: 'priority', label: 'Priority', value: String(priority) },
            { key: 'needs', label: 'Need update', value: String(needs) },
            { key: 'fitness', label: 'Fitness', value: `${done}/${total}` },
            { key: 'comments', label: 'Unread comments', value: String(unread) },
            { key: 'bills', label: 'Bills due', value: String(this.billItems.length) }
        ];
    }

    get shortcuts() {
        return SHORTCUTS;
    }

    get viewButtons() {
        return VIEWS.map((item) => ({
            ...item,
            className: item.key === this.view ? 'segment active' : 'segment'
        }));
    }

    get isToday() {
        return this.view === 'today';
    }

    get isPriority() {
        return this.view === 'priority';
    }

    get isTodo() {
        return this.view === 'todo';
    }

    get isFitness() {
        return this.view === 'fitness' || this.view === 'today';
    }

    get isTravel() {
        return this.view === 'travel';
    }

    get priorityItems() {
        return this.snapshot?.priorityItems || [];
    }

    get needsUpdateItems() {
        return this.priorityItems.filter((item) => item.needsUpdate);
    }

    get fitnessItems() {
        return this.snapshot?.fitnessItems || [];
    }

    get travelItems() {
        return this.snapshot?.travelItems || [];
    }

    get billItems() {
        return this.snapshot?.billItems || [];
    }

    get hasBills() {
        return this.billItems.length > 0;
    }

    handleView(event) {
        this.view = event.currentTarget.dataset.view;
    }

    async handleShortcut(event) {
        const mode = event.currentTarget.dataset.mode;
        if (mode === 'progress') {
            const pending = this.needsUpdateItems;
            if (pending.length === 1) {
                await this.openProgress(pending[0]);
            } else {
                this.view = 'priority';
            }
            return;
        }
        await MainShortcutModal.open({
            size: 'full',
            mode,
            label: mode
        });
        await this.load();
        this.dispatchEvent(new RefreshEvent());
    }

    async handleEdit(event) {
        await MainShortcutModal.open({
            size: 'full',
            mode: 'todo',
            todo: event.detail.todo
        });
        await this.load();
        this.dispatchEvent(new RefreshEvent());
    }

    async handleLogProgress(event) {
        await this.openProgress(event.detail.todo);
    }

    async openProgress(todo) {
        await TodoProgressLogger.open({
            size: 'full',
            todoId: todo.recordId,
            todoName: todo.name,
            currentPercent: todo.progressPercent
        });
        await this.load();
        this.dispatchEvent(new RefreshEvent());
    }
}

function localDateIso() {
    const now = new Date();
    const month = String(now.getMonth() + 1).padStart(2, '0');
    const day = String(now.getDate()).padStart(2, '0');
    return `${now.getFullYear()}-${month}-${day}`;
}