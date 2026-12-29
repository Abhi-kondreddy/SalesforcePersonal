import { LightningElement, api } from 'lwc';
import { ShowToastEvent } from 'lightning/platformShowToastEvent';
import { notifyRecordUpdateAvailable } from 'lightning/uiRecordApi';
import CURRENCY from '@salesforce/i18n/currency';
import getSnapshotView from '@salesforce/apex/WeeklySnapshotController.getSnapshotView';
import recalculate from '@salesforce/apex/WeeklySnapshotController.recalculate';

const RING_RADIUS = 34;
const RING_CIRCUMFERENCE = 2 * Math.PI * RING_RADIUS;
const LINE_WIDTH = 300;
const LINE_HEIGHT = 110;
const LINE_PAD = 12;
const PALETTE = ['#0b5cab', '#2e844a', '#dd7a01', '#8e44ad', '#c23934', '#06a59a', '#5867e8', '#b85d0d'];
const COLORS = {
    spend: '#2e844a',
    calories: '#dd7a01',
    protein: '#8e44ad',
    cardio: '#0b5cab',
    workout: '#06a59a',
    completed: '#2e844a',
    abandoned: '#c23934'
};

export default class WeeklySnapshotCharts extends LightningElement {
    @api recordId;

    view;
    chart = {};
    errorMessage;
    isLoading = true;
    isRecalculating = false;

    connectedCallback() {
        this.load();
    }

    async load() {
        this.isLoading = true;
        this.errorMessage = undefined;
        try {
            this.view = await getSnapshotView({ recordId: this.recordId });
            this.chart = parseChart(this.view?.chartData);
        } catch (error) {
            this.errorMessage = errorText(error, 'Unable to load the weekly snapshot.');
        } finally {
            this.isLoading = false;
        }
    }

    async handleRecalculate() {
        this.isRecalculating = true;
        try {
            await recalculate({ recordId: this.recordId });
            await this.load();
            await notifyRecordUpdateAvailable([{ recordId: this.recordId }]);
            this.toast('Week recalculated', 'The snapshot now reflects your latest data.', 'success');
        } catch (error) {
            this.toast('Could not recalculate', errorText(error, 'Try again in a moment.'), 'error');
        } finally {
            this.isRecalculating = false;
        }
    }

    get current() {
        return this.view?.current || {};
    }

    get previous() {
        return this.view?.previous;
    }

    get hasView() {
        return !!this.view?.current;
    }

    get days() {
        const keys = this.chart.days || [];
        return keys.map((iso) => {
            const date = parseIso(iso);
            return {
                iso,
                short: new Intl.DateTimeFormat(undefined, { weekday: 'narrow' }).format(date),
                long: new Intl.DateTimeFormat(undefined, { weekday: 'short', month: 'short', day: 'numeric' }).format(date)
            };
        });
    }

    get rangeLabel() {
        const start = this.current.Week_Start__c;
        const end = this.current.Week_End__c;
        if (!start || !end) {
            return '';
        }
        const fmt = new Intl.DateTimeFormat(undefined, { month: 'short', day: 'numeric' });
        return `${fmt.format(parseIso(start))} – ${fmt.format(parseIso(end))}, ${parseIso(end).getFullYear()}`;
    }

    get lastCalculatedLabel() {
        const value = this.current.Last_Calculated__c;
        if (!value) {
            return '';
        }
        return new Intl.DateTimeFormat(undefined, { dateStyle: 'medium', timeStyle: 'short' }).format(new Date(value));
    }

    get rings() {
        const c = this.current;
        return [
            ring('overall', 'Overall', c.Overall_Score__c, true),
            ring('expense', 'Money', c.Expense_Score__c),
            ring('fitness', 'Fitness', c.Fitness_Score__c),
            ring('content', 'Content', c.Content_Score__c),
            ring('todo', 'To-Dos', c.ToDo_Score__c)
        ];
    }

    get kpis() {
        const c = this.current;
        const p = this.previous || {};
        const hasPrev = !!this.previous;
        const activeMinutes = num(c.Cardio_Minutes__c) + num(c.Workout_Minutes__c);
        const prevActive = num(p.Cardio_Minutes__c) + num(p.Workout_Minutes__c);
        return [
            kpi('spend', 'Spent', money(c.Total_Spent__c), c.Total_Spent__c, p.Total_Spent__c, hasPrev, false),
            kpi('calories', 'Avg calories', whole(c.Avg_Calories__c), c.Avg_Calories__c, p.Avg_Calories__c, hasPrev, null),
            kpi('active', 'Active minutes', whole(activeMinutes), activeMinutes, prevActive, hasPrev, true),
            kpi('posted', 'Videos posted', whole(c.Videos_Posted__c), c.Videos_Posted__c, p.Videos_Posted__c, hasPrev, true),
            kpi('todos', 'To-dos done', whole(c.ToDos_Completed__c), c.ToDos_Completed__c, p.ToDos_Completed__c, hasPrev, true)
        ];
    }

    // Expenses

    get expenses() {
        return this.chart.expenses || {};
    }

    get hasExpenses() {
        return num(this.current.Total_Spent__c) > 0;
    }

    get spendChart() {
        return columnChart(this.expenses.daily, this.days, {
            color: COLORS.spend,
            target: this.expenses.dailyBudget,
            format: money
        });
    }

    get budgetCaption() {
        const c = this.current;
        if (!num(c.Weekly_Budget__c)) {
            return 'No category budgets set';
        }
        return `${pctText(c.Budget_Used_Percent__c)} of ${money(c.Weekly_Budget__c)} weekly budget`;
    }

    get spendFacts() {
        const c = this.current;
        return [
            { key: 'count', label: 'Expenses', value: whole(c.Expense_Count__c) },
            { key: 'largest', label: 'Largest', value: money(c.Largest_Expense__c) },
            { key: 'top', label: 'Top category', value: c.Top_Category__c || '—' },
            { key: 'change', label: 'vs last week', value: c.Spend_Change_Percent__c == null ? '—' : signedPct(c.Spend_Change_Percent__c) }
        ];
    }

    get categorySegments() {
        return segments(this.expenses.byCategory, money);
    }

    get paymentRows() {
        return barRows(this.expenses.byPayment, money);
    }

    get hasPayments() {
        return (this.expenses.byPayment || []).length > 0;
    }

    // Income and bills

    get moneyFlow() {
        return this.chart.money || {};
    }

    get hasMoneyFlow() {
        const c = this.current;
        return (
            num(c.Income_Received__c) > 0 ||
            num(c.Bills_Paid__c) > 0 ||
            num(c.Bills_Overdue__c) > 0 ||
            num(c.Bills_Due_Next_Week__c) > 0 ||
            this.hasSpendAccounts
        );
    }

    get savingsCaption() {
        const c = this.current;
        if (!num(c.Income_Received__c)) {
            return 'No income logged this week';
        }
        const rate = Math.round(num(c.Savings_Rate__c));
        return rate >= 0 ? `Kept ${rate}% of income` : `Spent ${Math.abs(rate)}% more than came in`;
    }

    get moneyFacts() {
        const c = this.current;
        const net = num(c.Net_Saved__c);
        const paidCount = num(c.Bills_Paid_Count__c);
        const overdue = num(c.Bills_Overdue__c);
        return [
            { key: 'income', label: 'Income', value: money(c.Income_Received__c), valueClass: 'slds-text-heading_small' },
            {
                key: 'net',
                label: 'Net saved',
                value: `${net > 0 ? '+' : ''}${money(net)}`,
                valueClass: `slds-text-heading_small ${net < 0 ? 'slds-text-color_error' : 'slds-text-color_success'}`
            },
            {
                key: 'paid',
                label: `Bills paid (${whole(paidCount)} ${paidCount === 1 ? 'payment' : 'payments'})`,
                value: money(c.Bills_Paid__c),
                valueClass: 'slds-text-heading_small'
            },
            {
                key: 'overdue',
                label: 'Bills overdue',
                value: whole(overdue),
                valueClass: `slds-text-heading_small${overdue > 0 ? ' slds-text-color_error' : ''}`
            },
            { key: 'next', label: 'Due next week', value: money(c.Bills_Due_Next_Week__c), valueClass: 'slds-text-heading_small' }
        ];
    }

    get incomeAccountRows() {
        return accountRows(this.moneyFlow.incomeByAccount);
    }

    get hasIncomeAccounts() {
        return this.incomeAccountRows.length > 0;
    }

    get spendAccountRows() {
        return accountRows(this.moneyFlow.spendByAccount);
    }

    get hasSpendAccounts() {
        return (this.moneyFlow.spendByAccount || []).some((row) => row.label !== 'No account set');
    }

    get upcomingBills() {
        const fmt = new Intl.DateTimeFormat(undefined, { weekday: 'short', month: 'short', day: 'numeric' });
        return (this.moneyFlow.billsDueNext || []).map((bill, i) => ({
            key: `bill${i}`,
            name: bill.name,
            amount: money(bill.amount),
            due: fmt.format(parseIso(bill.dueDate))
        }));
    }

    get hasUpcomingBills() {
        return this.upcomingBills.length > 0;
    }

    // Fitness

    get fitness() {
        return this.chart.fitness || {};
    }

    get fitnessTargets() {
        return this.fitness.targets || {};
    }

    get hasFitness() {
        const f = this.fitness;
        return ['calories', 'protein', 'cardio', 'workout'].some((k) => (f[k] || []).some((v) => num(v) > 0)) || this.hasWeight;
    }

    get caloriesChart() {
        return columnChart(this.fitness.calories, this.days, {
            color: COLORS.calories,
            target: this.fitnessTargets.calories,
            format: (v) => `${whole(v)} kcal`
        });
    }

    get proteinChart() {
        return columnChart(this.fitness.protein, this.days, {
            color: COLORS.protein,
            target: this.fitnessTargets.protein,
            format: (v) => `${whole(v)} g`
        });
    }

    get activityChart() {
        const cardio = this.fitness.cardio || [];
        const workout = this.fitness.workout || [];
        const max = Math.max(1, ...cardio.map(num), ...workout.map(num));
        return this.days.map((day, i) => ({
            key: `act${i}`,
            label: day.short,
            tooltip: `${day.long}: cardio ${whole(cardio[i])} min, workout ${whole(workout[i])} min`,
            cardioStyle: barStyle(cardio[i], max, COLORS.cardio),
            workoutStyle: barStyle(workout[i], max, COLORS.workout)
        }));
    }

    get activityLegend() {
        return [
            { key: 'cardio', label: `Cardio ${whole(this.current.Cardio_Minutes__c)} min`, style: `background:${COLORS.cardio}` },
            { key: 'workout', label: `Workout ${whole(this.current.Workout_Minutes__c)} min`, style: `background:${COLORS.workout}` }
        ];
    }

    get hasWeight() {
        return (this.fitness.weight || []).some((v) => v !== null && v !== undefined);
    }

    get weightLine() {
        const unit = this.fitness.weightUnit || '';
        return lineChart(this.fitness.weight, this.days, (v) => `${decimal(v, 1)} ${unit}`.trim());
    }

    get weightCaption() {
        const c = this.current;
        if (c.Weight_Change__c == null) {
            return '';
        }
        const unit = this.fitness.weightUnit || '';
        const change = Number(c.Weight_Change__c);
        const sign = change > 0 ? '+' : '';
        return `${decimal(c.Start_Weight__c, 1)} → ${decimal(c.End_Weight__c, 1)} ${unit} (${sign}${decimal(change, 1)})`;
    }

    get targetDots() {
        const flags = this.fitness.onTarget || [];
        return this.days.map((day, i) => ({
            key: `dot${i}`,
            label: day.short,
            className: flags[i] ? 'target-dot target-dot_hit' : 'target-dot',
            title: `${day.long}: ${flags[i] ? 'all targets met' : 'missed a target'}`
        }));
    }

    get daysOnTargetLabel() {
        return `${whole(this.current.Fitness_Days_On_Target__c)} of 7 days on target`;
    }

    get hasFitnessGoal() {
        return !!this.fitness.goalType;
    }

    // Content

    get content() {
        return this.chart.content || {};
    }

    get hasContent() {
        const c = this.current;
        return (
            num(c.Videos_Posted__c) > 0 ||
            num(c.Views_Gained__c) !== 0 ||
            num(c.Followers_Gained__c) !== 0 ||
            num(c.Comments_Received__c) > 0 ||
            num(c.Ideas_Created__c) > 0 ||
            num(c.Ideas_Moved_Stage__c) > 0
        );
    }

    get postingProgress() {
        const posted = num(this.current.Videos_Posted__c);
        const goal = num(this.current.Posting_Goal__c);
        const percent = goal > 0 ? Math.min(100, Math.round((posted / goal) * 100)) : posted > 0 ? 100 : 0;
        return {
            label: goal > 0 ? `${posted} of ${goal} posts` : `${posted} posts (no weekly goal set)`,
            style: `width:${percent}%`
        };
    }

    get viewsLine() {
        return lineChart(this.content.views, this.days, (v) => `${whole(v)} views`);
    }

    get hasViews() {
        return (this.content.views || []).some((v) => num(v) !== 0);
    }

    get contentFacts() {
        const c = this.current;
        return [
            { key: 'views', label: 'Views gained', value: signedWhole(c.Views_Gained__c) },
            { key: 'followers', label: 'Followers gained', value: signedWhole(c.Followers_Gained__c) },
            { key: 'comments', label: 'Comments', value: whole(c.Comments_Received__c) },
            { key: 'ideas', label: 'Ideas added', value: whole(c.Ideas_Created__c) },
            { key: 'moved', label: 'Ideas moved', value: whole(c.Ideas_Moved_Stage__c) }
        ];
    }

    get platformRows() {
        return barRows(this.content.byPlatform, (v) => `${whole(v)} posts`);
    }

    get hasPlatforms() {
        return (this.content.byPlatform || []).length > 0;
    }

    get topPosts() {
        const posts = [...(this.content.posts || [])].sort((a, b) => num(b.views) - num(a.views)).slice(0, 5);
        return posts.map((post, i) => ({
            key: `post${i}`,
            title: post.title || 'Untitled',
            meta: `${post.platform} • ${this.days[post.day]?.long || ''}`,
            views: `${whole(post.views)} views`,
            url: post.url
        }));
    }

    get hasPosts() {
        return this.topPosts.length > 0;
    }

    // To-dos

    get todos() {
        return this.chart.todos || {};
    }

    get hasTodos() {
        const c = this.current;
        return (
            num(c.ToDos_Completed__c) > 0 ||
            num(c.ToDos_Created__c) > 0 ||
            num(c.ToDos_Abandoned__c) > 0 ||
            num(c.Progress_Entries__c) > 0 ||
            num(c.Recurring_Due__c) > 0
        );
    }

    get todoChart() {
        const done = this.todos.completed || [];
        const missed = this.todos.abandoned || [];
        const max = Math.max(1, ...done.map((v, i) => num(v) + num(missed[i])));
        return this.days.map((day, i) => ({
            key: `todo${i}`,
            label: day.short,
            tooltip: `${day.long}: ${whole(done[i])} completed, ${whole(missed[i])} abandoned`,
            doneStyle: barStyle(done[i], max, COLORS.completed),
            missedStyle: barStyle(missed[i], max, COLORS.abandoned)
        }));
    }

    get todoLegend() {
        return [
            { key: 'done', label: `Completed ${whole(this.current.ToDos_Completed__c)}`, style: `background:${COLORS.completed}` },
            { key: 'missed', label: `Abandoned ${whole(this.current.ToDos_Abandoned__c)}`, style: `background:${COLORS.abandoned}` }
        ];
    }

    get todoTypeRows() {
        return barRows(this.todos.byType, (v) => whole(v));
    }

    get hasTodoTypes() {
        return (this.todos.byType || []).length > 0;
    }

    get recurringProgress() {
        const due = num(this.current.Recurring_Due__c);
        const done = num(this.current.Recurring_Completed__c);
        const percent = due > 0 ? Math.round((done / due) * 100) : 0;
        return { has: due > 0, label: `${done} of ${due} recurring done`, style: `width:${percent}%` };
    }

    get todoFacts() {
        const c = this.current;
        return [
            { key: 'created', label: 'Created', value: whole(c.ToDos_Created__c) },
            { key: 'entries', label: 'Progress updates', value: whole(c.Progress_Entries__c) },
            { key: 'time', label: 'Time logged', value: duration(c.Time_Spent_Minutes__c) }
        ];
    }

    // Travel

    get travel() {
        return this.chart.travel || {};
    }

    get hasTravel() {
        return num(this.current.Trip_Spend__c) > 0 || num(this.current.Trips_Active__c) > 0 || !!this.travel.nextTrip;
    }

    get tripRows() {
        return barRows(this.travel.byTrip, money);
    }

    get hasTripSpend() {
        return (this.travel.byTrip || []).length > 0;
    }

    get nextTrip() {
        const trip = this.travel.nextTrip;
        if (!trip) {
            return null;
        }
        const fmt = new Intl.DateTimeFormat(undefined, { month: 'short', day: 'numeric' });
        return {
            destination: trip.destination,
            countdown: `${trip.daysAway} ${trip.daysAway === 1 ? 'day' : 'days'} after this week`,
            dates: `${fmt.format(parseIso(trip.startDate))} – ${fmt.format(parseIso(trip.endDate))} • ${trip.status}`
        };
    }

    get travelFacts() {
        return [
            { key: 'spend', label: 'Trip spend', value: money(this.current.Trip_Spend__c) },
            { key: 'active', label: 'Trips this week', value: whole(this.current.Trips_Active__c) }
        ];
    }

    toast(title, message, variant) {
        this.dispatchEvent(new ShowToastEvent({ title, message, variant }));
    }
}

function parseChart(raw) {
    if (!raw) {
        return {};
    }
    try {
        return JSON.parse(raw);
    } catch {
        return {};
    }
}

function parseIso(iso) {
    const [year, month, day] = String(iso).split('-').map(Number);
    return new Date(year, month - 1, day);
}

function num(value) {
    const n = Number(value);
    return Number.isFinite(n) ? n : 0;
}

function whole(value) {
    return new Intl.NumberFormat(undefined, { maximumFractionDigits: 0 }).format(num(value));
}

function signedWhole(value) {
    const n = num(value);
    return `${n > 0 ? '+' : ''}${whole(n)}`;
}

function decimal(value, digits) {
    return new Intl.NumberFormat(undefined, { maximumFractionDigits: digits, minimumFractionDigits: digits }).format(num(value));
}

function money(value) {
    return new Intl.NumberFormat(undefined, { style: 'currency', currency: CURRENCY, maximumFractionDigits: 0 }).format(num(value));
}

function pctText(value) {
    return `${Math.round(num(value))}%`;
}

function signedPct(value) {
    const n = Math.round(num(value));
    return `${n > 0 ? '+' : ''}${n}%`;
}

function duration(minutes) {
    const total = Math.round(num(minutes));
    const hours = Math.floor(total / 60);
    const rest = total % 60;
    return hours > 0 ? `${hours}h ${rest}m` : `${rest}m`;
}

function errorText(error, fallback) {
    return error?.body?.message || error?.message || fallback;
}

function ring(key, label, score, primary) {
    const has = score !== null && score !== undefined;
    const value = has ? Math.max(0, Math.min(100, Number(score))) : 0;
    let tone = 'ring-arc';
    if (has) {
        tone += value >= 75 ? ' ring-arc_good' : value >= 50 ? ' ring-arc_ok' : ' ring-arc_low';
    }
    return {
        key,
        label,
        text: has ? String(Math.round(value)) : '—',
        dash: `${(value / 100) * RING_CIRCUMFERENCE} ${RING_CIRCUMFERENCE}`,
        arcClass: tone,
        wrapClass: primary ? 'ring ring_primary' : 'ring',
        title: has ? `${label} score ${Math.round(value)} of 100` : `${label}: nothing to score this week`
    };
}

function kpi(key, label, valueText, value, previousValue, hasPrevious, higherIsBetter) {
    let deltaText = hasPrevious ? 'Same as last week' : 'No previous week';
    let deltaClass = 'kpi-delta';
    const now = num(value);
    const before = num(previousValue);
    if (hasPrevious && now !== before) {
        const up = now > before;
        const change = before !== 0 ? `${Math.round(Math.abs(((now - before) / before) * 100))}%` : 'new';
        deltaText = `${up ? '▲' : '▼'} ${change} vs last week`;
        if (higherIsBetter !== null) {
            deltaClass += up === higherIsBetter ? ' kpi-delta_good' : ' kpi-delta_bad';
        }
    }
    return { key, label, valueText, deltaText, deltaClass };
}

function barStyle(value, max, color) {
    const height = max > 0 ? Math.max(num(value) > 0 ? 3 : 0, (num(value) / max) * 100) : 0;
    return `height:${height}%;background:${color}`;
}

function columnChart(values, days, { color, target, format }) {
    const series = values || [];
    const targetValue = num(target);
    const max = Math.max(1, targetValue, ...series.map(num));
    return {
        bars: days.map((day, i) => ({
            key: `col${i}`,
            label: day.short,
            tooltip: `${day.long}: ${format(series[i])}`,
            style: barStyle(series[i], max, color)
        })),
        hasTarget: targetValue > 0,
        targetStyle: `bottom:${(targetValue / max) * 100}%`,
        targetLabel: targetValue > 0 ? `Target ${format(targetValue)}` : '',
        total: format(series.reduce((sum, v) => sum + num(v), 0))
    };
}

function lineChart(values, days, format) {
    const series = (values || []).map((v) => (v === null || v === undefined ? null : Number(v)));
    const present = series.filter((v) => v !== null);
    if (!present.length) {
        return { points: '', dots: [], hasLine: false };
    }
    const min = Math.min(...present);
    const max = Math.max(...present);
    const range = max - min;
    const step = (LINE_WIDTH - LINE_PAD * 2) / 6;
    const dots = [];
    series.forEach((v, i) => {
        if (v === null) {
            return;
        }
        const x = LINE_PAD + i * step;
        const y = range === 0 ? LINE_HEIGHT / 2 : LINE_PAD + (1 - (v - min) / range) * (LINE_HEIGHT - LINE_PAD * 2);
        dots.push({ key: `pt${i}`, cx: x.toFixed(1), cy: y.toFixed(1), title: `${days[i]?.long || ''}: ${format(v)}` });
    });
    return {
        hasLine: true,
        points: dots.map((d) => `${d.cx},${d.cy}`).join(' '),
        dots,
        labels: days.map((day, i) => ({ key: `lbl${i}`, label: day.short })),
        minLabel: format(min),
        maxLabel: format(max)
    };
}

function segments(slices, format) {
    const rows = slices || [];
    const total = rows.reduce((sum, row) => sum + num(row.value), 0);
    return rows.map((row, i) => {
        const color = /^#[0-9A-Fa-f]{6}$/.test(row.color || '') ? row.color : PALETTE[i % PALETTE.length];
        const share = total > 0 ? (num(row.value) / total) * 100 : 0;
        return {
            key: `seg${i}`,
            label: row.label,
            amount: format(row.value),
            share: `${Math.round(share)}%`,
            segmentStyle: `width:${share}%;background:${color}`,
            dotStyle: `background:${color}`,
            title: `${row.label}: ${format(row.value)} (${Math.round(share)}%)`
        };
    });
}

function accountRows(slices) {
    const rows = slices || [];
    const max = Math.max(1, ...rows.map((row) => num(row.value)));
    return rows.map((row, i) => ({
        key: `acct${i}`,
        label: row.label,
        value: money(row.value),
        percent: Math.round((num(row.value) / max) * 100)
    }));
}

function barRows(slices, format) {
    const rows = slices || [];
    const max = Math.max(1, ...rows.map((row) => num(row.value)));
    return rows.map((row, i) => ({
        key: `row${i}`,
        label: row.label,
        value: format(row.value),
        style: `width:${(num(row.value) / max) * 100}%;background:${PALETTE[i % PALETTE.length]}`
    }));
}