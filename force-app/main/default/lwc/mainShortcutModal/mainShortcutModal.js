import { api } from 'lwc';
import LightningModal from 'lightning/modal';

const HEADERS = {
    expense: 'Add expense',
    food: 'Log food',
    cardio: 'Log cardio',
    exercise: 'Log workout',
    weight: 'Weigh-in',
    todo: 'To-do',
    idea: 'New video idea'
};

export default class MainShortcutModal extends LightningModal {
    @api mode = 'expense';
    @api todo;
    @api categoryId;

    get header() {
        return HEADERS[this.mode] || 'Shortcut';
    }

    get isExpense() {
        return this.mode === 'expense';
    }

    get isTodo() {
        return this.mode === 'todo';
    }

    get isIdea() {
        return this.mode === 'idea';
    }

    get isFitness() {
        return ['food', 'cardio', 'exercise', 'weight'].includes(this.mode);
    }

    get fitnessMode() {
        return this.isFitness ? this.mode : 'food';
    }

    handleSaved() {
        this.close('saved');
    }
}