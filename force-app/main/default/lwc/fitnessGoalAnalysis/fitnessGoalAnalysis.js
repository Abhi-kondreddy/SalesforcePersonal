import { LightningElement, wire } from 'lwc';
import { refreshApex } from '@salesforce/apex';
import { registerRefreshHandler, unregisterRefreshHandler } from 'lightning/refresh';
import getFitnessAnalysis from '@salesforce/apex/FitnessTrackerController.getFitnessAnalysis';

export default class FitnessGoalAnalysis extends LightningElement {
    selectedPeriod = 'THIS_WEEK';
    analysis;

    periodOptions = [
        { label: 'Today', value: 'TODAY' },
        { label: 'This Week', value: 'THIS_WEEK' },
        { label: 'This Month', value: 'THIS_MONTH' },
        { label: 'Last 30 Days', value: 'LAST_30_DAYS' }
    ];

    connectedCallback() {
        this.refreshHandlerId = registerRefreshHandler(this, this.reloadFromPage);
    }

    disconnectedCallback() {
        unregisterRefreshHandler(this.refreshHandlerId);
    }

    reloadFromPage() {
        return this.wiredResult ? refreshApex(this.wiredResult) : Promise.resolve();
    }

    @wire(getFitnessAnalysis, { period: '$selectedPeriod' })
    wiredAnalysis(result) {
        this.wiredResult = result;
        const { data } = result;
        if (data) {
            this.analysis = data;
        }
    }

    handleRefresh() {
        return this.reloadFromPage();
    }

    handlePeriodChange(event) {
        this.selectedPeriod = event.detail.value;
    }

    get activeGoal() { return this.analysis?.activeGoal; }
    get hasGoal() { return Boolean(this.activeGoal); }
    get goalUnit() { return this.activeGoal?.Weight_Unit__c || 'kg'; }
    get currentWeightDisplay() { return this.activeGoal?.Current_Weight__c ?? this.activeGoal?.Start_Weight__c ?? '-'; }
    get goalProgressPercent() { return Math.round(this.activeGoal?.Goal_Progress_Percent__c || 0); }
    get goalProgressStyle() { return `width: ${Math.min(100, Math.max(0, this.goalProgressPercent))}%;`; }

    get totalCaloriesIn() { return Math.round(this.analysis?.totalCaloriesIn || 0); }
    get avgDailyCaloriesIn() { return Math.round(this.analysis?.avgDailyCaloriesIn || 0); }
    get totalCaloriesBurned() { return Math.round(this.analysis?.totalCaloriesBurned || 0); }
    get avgDailyNetCalories() { return Math.round(this.analysis?.avgDailyNetCalories || 0); }
    get totalCardioMinutes() { return Math.round(this.analysis?.totalCardioMinutes || 0); }
    get totalCardioDistance() { return (this.analysis?.totalCardioDistance || 0).toFixed(1); }
    get totalExerciseSessions() { return this.analysis?.totalExerciseSessions || 0; }
    get totalExerciseMinutes() { return Math.round(this.analysis?.totalExerciseMinutes || 0); }

    get weightLogs() { return this.analysis?.weightLogs || []; }
    get hasWeightLogs() { return this.weightLogs.length > 0; }
    get mealBreakdown() { return this.analysis?.mealBreakdown || []; }
    get cardioBreakdown() { return this.analysis?.cardioBreakdown || []; }
    get focusGroupBreakdown() { return this.analysis?.focusGroupBreakdown || []; }
}