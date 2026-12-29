import { LightningElement, api, wire } from 'lwc';
import { registerRefreshHandler, unregisterRefreshHandler, RefreshEvent } from 'lightning/refresh';
import { refreshApex } from '@salesforce/apex';
import { ShowToastEvent } from 'lightning/platformShowToastEvent';
import { notifyRecordUpdateAvailable } from 'lightning/uiRecordApi';
import getGoalProgress from '@salesforce/apex/FitnessTrackerController.getGoalProgress';
import applySuggestedTargets from '@salesforce/apex/FitnessTrackerController.applySuggestedTargets';

export default class FitnessGoalProgress extends LightningElement {
    @api recordId;
    progress;
    wiredResult;
    isApplying = false;

    connectedCallback() {
        this.refreshHandlerId = registerRefreshHandler(this, this.reloadFromPage);
    }

    disconnectedCallback() {
        unregisterRefreshHandler(this.refreshHandlerId);
    }

    reloadFromPage() {
        return this.wiredResult ? refreshApex(this.wiredResult) : Promise.resolve();
    }

    @wire(getGoalProgress, { goalId: '$recordId' })
    wiredProgress(result) {
        this.wiredResult = result;
        if (result.data) {
            this.progress = result.data;
        }
    }

    get weightAverageLabel() {
        const avg = this.progress?.weightAverage7;
        return avg === null || avg === undefined ? 'No weigh-ins this week' : `${avg} ${this.progress.weightUnit}`;
    }

    get weeklyRateLabel() {
        const rate = this.progress?.weeklyRate;
        if (rate === null || rate === undefined) {
            return '—';
        }
        const prefix = rate > 0 ? '+' : '';
        return `${prefix}${rate} ${this.progress.weightUnit}/week`;
    }

    get hasSuggestion() {
        return this.progress?.suggestedCalories !== null && this.progress?.suggestedCalories !== undefined;
    }

    get currentCalorieTarget() {
        const value = this.progress?.goal?.Daily_Calorie_Target__c;
        return value ? `${value} kcal` : 'not set';
    }

    get currentProteinTarget() {
        const value = this.progress?.goal?.Daily_Protein_Target_g__c;
        return value ? `${value} g` : 'not set';
    }

    get canApplySuggestion() {
        if (!this.hasSuggestion) {
            return false;
        }
        const goal = this.progress.goal || {};
        return goal.Daily_Calorie_Target__c !== this.progress.suggestedCalories
            || goal.Daily_Protein_Target_g__c !== this.progress.suggestedProtein;
    }

    async handleApplySuggestion() {
        this.isApplying = true;
        try {
            await applySuggestedTargets({ goalId: this.recordId });
            this.dispatchEvent(new ShowToastEvent({ title: 'Targets updated', message: 'Daily calorie and protein targets now use the suggestion.', variant: 'success' }));
            await notifyRecordUpdateAvailable([{ recordId: this.recordId }]);
            await refreshApex(this.wiredResult);
            this.dispatchEvent(new RefreshEvent());
        } catch (error) {
            this.dispatchEvent(new ShowToastEvent({ title: 'Could not update targets', message: error?.body?.message || 'Unexpected error.', variant: 'error' }));
        } finally {
            this.isApplying = false;
        }
    }

    get heroClass() {
        const tone = this.statusTone(this.progress?.paceLabel);
        return `hero hero-${tone}`;
    }

    get weightDeltaLabel() {
        const delta = this.progress?.weightDelta;
        if (delta === null || delta === undefined) {
            return '—';
        }
        const prefix = delta > 0 ? '+' : '';
        return `${prefix}${delta} ${this.progress.weightUnit}`;
    }

    get weightChart() {
        return this.buildLineChart(this.progress?.weightPoints, 640, 220);
    }

    get hasWeightChart() {
        return this.weightChart.dots.length > 0;
    }

    get weightExpectedPoints() {
        return this.weightChart.expectedPoints;
    }

    get weightActualPoints() {
        return this.weightChart.actualPoints;
    }

    get weightDots() {
        return this.weightChart.dots;
    }

    get compositionCharts() {
        return [
            this.namedChart('bmi', 'BMI', this.progress?.bmiPoints),
            this.namedChart('fat', 'Body Fat %', this.progress?.fatPoints),
            this.namedChart('muscle', 'Muscle Rate %', this.progress?.musclePoints)
        ];
    }

    get barGroups() {
        const days = this.progress?.dayBars || [];
        return [
            this.barGroup('calories', 'Calories', days, 'calories', 'calorieTone', this.progress?.goal?.Daily_Calorie_Target__c),
            this.barGroup('protein', 'Protein', days, 'protein', 'proteinTone', this.progress?.goal?.Daily_Protein_Target_g__c),
            this.barGroup('cardio', 'Cardio minutes', days, 'cardioMinutes', 'cardioTone', this.progress?.goal?.Daily_Cardio_Minutes_Target__c),
            this.barGroup('exercise', 'Exercise minutes', days, 'exerciseMinutes', 'exerciseTone', this.progress?.goal?.Daily_Exercise_Minutes_Target__c)
        ];
    }

    namedChart(key, title, points) {
        const chart = this.buildLineChart(points, 320, 140);
        return {
            key,
            title,
            hasPoints: chart.dots.length > 0,
            actualPoints: chart.actualPoints,
            targetY: chart.targetY,
            dots: chart.dots
        };
    }

    buildLineChart(points, width, height) {
        const usable = (points || []).filter((point) => point.actual !== null && point.actual !== undefined);
        if (!usable.length) {
            return { expectedPoints: '', actualPoints: '', dots: [], targetY: 20 };
        }
        const byDay = new Map();
        usable.forEach((point) => {
            byDay.set(point.logDate || `point-${byDay.size}`, point);
        });
        let series = Array.from(byDay.values());
        const maxPoints = 60;
        if (series.length > maxPoints) {
            const step = Math.ceil(series.length / maxPoints);
            series = series.filter((point, index) => index % step === 0 || index === series.length - 1);
        }
        const values = [];
        series.forEach((point) => {
            values.push(Number(point.actual));
            if (point.expected !== null && point.expected !== undefined) {
                values.push(Number(point.expected));
            }
        });
        const dataMin = Math.min(...values);
        const dataMax = Math.max(...values);
        const padding = Math.max((dataMax - dataMin) * 0.15, 0.5);
        const min = dataMin - padding;
        const max = dataMax + padding;
        const span = max - min || 1;
        const pad = 16;
        const innerWidth = width - pad * 2;
        const innerHeight = height - pad * 2;
        const yFor = (value) => {
            const clamped = Math.min(max, Math.max(min, Number(value)));
            return pad + innerHeight - ((clamped - min) / span) * innerHeight;
        };
        const xFor = (index) => pad + (series.length === 1 ? innerWidth / 2 : (index / (series.length - 1)) * innerWidth);
        const expected = [];
        const actual = [];
        const dots = series.map((point, index) => {
            const x = xFor(index);
            const y = yFor(point.actual);
            actual.push(`${x},${y}`);
            if (point.expected !== null && point.expected !== undefined) {
                expected.push(`${x},${yFor(point.expected)}`);
            }
            return {
                key: `${point.logDate}-${index}`,
                x,
                y,
                dotClass: `dot dot-${point.tone || 'neutral'}`
            };
        });
        const target = series.find((point) => point.target !== null && point.target !== undefined);
        return {
            expectedPoints: expected.join(' '),
            actualPoints: actual.join(' '),
            dots,
            targetY: target ? yFor(target.target) : pad
        };
    }

    barGroup(key, title, days, valueField, toneField, target) {
        const maxValue = Math.max(target || 0, ...days.map((day) => Number(day[valueField]) || 0), 1);
        return {
            key,
            title,
            bars: days.map((day) => {
                const value = Number(day[valueField]) || 0;
                const height = Math.max(4, Math.round((value / maxValue) * 88));
                return {
                    key: `${key}-${day.logDate}`,
                    dayLabel: day.logDate ? day.logDate.slice(8) : '',
                    title: `${day.logDate}: ${Math.round(value)}`,
                    barClass: `bar bar-${day[toneField] || 'neutral'}`,
                    barStyle: `height:${height}px;`
                };
            })
        };
    }

    statusTone(label) {
        if (label === 'On Pace' || label === 'Achieved') return 'good';
        if (label === 'Close') return 'warn';
        if (label === 'Deviating') return 'bad';
        return 'neutral';
    }
}