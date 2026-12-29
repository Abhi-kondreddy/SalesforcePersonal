import { LightningElement, api } from 'lwc';

export default class FitnessDailyTodos extends LightningElement {
    @api items = [];

    get rows() {
        return (this.items || []).map((item) => {
            const target = Number(item.targetValue || 0);
            const actual = Number(item.actualValue || 0);
            const ratio = target > 0 ? Math.min(100, Math.round((actual / target) * 100)) : 0;
            return {
                ...item,
                valueLabel: `${formatNumber(actual)} / ${formatNumber(target)} ${item.unit || ''}`.trim(),
                barStyle: `width: ${ratio}%`,
                statusClass: `badge ${statusTone(item.status)}`
            };
        });
    }

    get isEmpty() {
        return this.rows.length === 0;
    }
}

function formatNumber(value) {
    if (!Number.isFinite(value)) {
        return '0';
    }
    return Number.isInteger(value) ? String(value) : String(Math.round(value * 10) / 10);
}

function statusTone(status) {
    if (status === 'Completed') {
        return 'badge-good';
    }
    if (status === 'Missed' || status === 'Abandoned') {
        return 'badge-bad';
    }
    if (status === 'In Progress') {
        return 'badge-info';
    }
    return 'badge-neutral';
}