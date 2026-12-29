import { LightningElement, api, wire } from 'lwc';
import { refreshApex } from '@salesforce/apex';
import { RefreshEvent, registerRefreshHandler, unregisterRefreshHandler } from 'lightning/refresh';
import { ShowToastEvent } from 'lightning/platformShowToastEvent';
import getTrackerSnapshot from '@salesforce/apex/FitnessTrackerController.getTrackerSnapshot';
import createFoodCategory from '@salesforce/apex/FitnessTrackerController.createFoodCategory';
import createFoodItem from '@salesforce/apex/FitnessTrackerController.createFoodItem';
import logFood from '@salesforce/apex/FitnessTrackerController.logFood';
import logAdhocFood from '@salesforce/apex/FitnessTrackerController.logAdhocFood';
import logCardio from '@salesforce/apex/FitnessTrackerController.logCardio';
import logExercise from '@salesforce/apex/FitnessTrackerController.logExercise';
import logWeight from '@salesforce/apex/FitnessTrackerController.logWeight';
import copyFoodDay from '@salesforce/apex/FitnessTrackerController.copyFoodDay';

function getLocalTodayIso() {
    const now = new Date();
    const year = now.getFullYear();
    const month = String(now.getMonth() + 1).padStart(2, '0');
    const day = String(now.getDate()).padStart(2, '0');
    return `${year}-${month}-${day}`;
}

export default class QuickFitnessLogger extends LightningElement {
    activeMode = 'food';

    @api
    get initialMode() {
        return this.activeMode;
    }

    set initialMode(value) {
        if (value) {
            this.activeMode = value;
        }
    }
    isSaving = false;
    showNewFoodForm = false;
    showPaceDetails = false;

    wiredSnapshotResult;
    activeGoal;
    foodCategories = [];
    foodItems = [];
    recentFoodLogs = [];
    recentCardioLogs = [];
    recentExerciseLogs = [];
    recentWeightLogs = [];
    latestWeightLog;
    todayCaloriesIn = 0;
    todayProteinG = 0;
    todayCaloriesBurned = 0;
    dailyBmr = 0;
    todayNetCalories = 0;
    todayCardioMinutes = 0;
    todayExerciseMinutes = 0;
    frequentFoods = [];
    foodStreak = 0;
    workoutStreak = 0;
    yesterdayFoodCount = 0;

    // Shared
    todayIso = getLocalTodayIso();
    logDate = getLocalTodayIso();
    notes = '';

    // Food form
    foodEntryMode = 'catalog';
    selectedFoodItemId = '';
    selectedFoodCategoryId = '';
    foodSearch = '';
    foodQuantity = 1;
    foodServingUnit = '';
    mealType = 'Lunch';
    quantityChips = ['0.5', '1', '1.5', '2', '3'];

    // Adhoc food form
    adhocFoodName = '';
    adhocCalories = null;
    adhocProtein = null;
    adhocCarbs = null;
    adhocFat = null;
    adhocQuantity = 1;
    adhocServingUnit = 'Portion';

    // New master food form
    newFoodName = '';
    newFoodCategoryId = '';
    newCategoryName = '';
    newFoodUnit = 'Piece';
    newFoodLabel = '';
    newFoodCalories = null;
    newFoodProtein = 0;
    newFoodCarbs = 0;
    newFoodFat = 0;

    // Cardio form
    cardioActivity = 'Running';
    cardioDuration = 30;
    cardioDistance = null;
    cardioDistanceUnit = 'km';
    cardioCalories = null;

    // Exercise session form
    selectedFocusGroups = ['Full Body'];
    exerciseDuration = 45;
    exerciseCalories = null;
    exerciseIntensity = 'Moderate';
    exerciseLocation = 'Gym';

    // Weigh-in form
    weightValue = null;
    bmiValue = null;
    bodyFatValue = null;
    muscleRateValue = null;

    mealTypeOptions = [
        { label: 'Breakfast', value: 'Breakfast' },
        { label: 'Lunch', value: 'Lunch' },
        { label: 'Dinner', value: 'Dinner' },
        { label: 'Snack', value: 'Snack' }
    ];

    servingUnitOptions = [
        { label: 'Piece', value: 'Piece' },
        { label: 'Portion', value: 'Portion' },
        { label: 'Bowl', value: 'Bowl' },
        { label: 'Cup', value: 'Cup' },
        { label: 'Scoop', value: 'Scoop' },
        { label: 'Slice', value: 'Slice' },
        { label: '100g', value: '100g' },
        { label: 'Tbsp', value: 'Tbsp' },
        { label: 'Glass', value: 'Glass' }
    ];

    cardioActivityOptions = [
        { label: 'Running', value: 'Running' },
        { label: 'Walking', value: 'Walking' },
        { label: 'Cycling', value: 'Cycling' },
        { label: 'Swimming', value: 'Swimming' },
        { label: 'HIIT', value: 'HIIT' },
        { label: 'Rowing', value: 'Rowing' },
        { label: 'Other', value: 'Other' }
    ];

    distanceUnitOptions = [
        { label: 'km', value: 'km' },
        { label: 'mi', value: 'mi' }
    ];

    focusGroupOptions = [
        { label: 'Chest', value: 'Chest' },
        { label: 'Back', value: 'Back' },
        { label: 'Legs', value: 'Legs' },
        { label: 'Shoulders', value: 'Shoulders' },
        { label: 'Arms', value: 'Arms' },
        { label: 'Core', value: 'Core' },
        { label: 'Full Body', value: 'Full Body' },
        { label: 'Cardio/Conditioning', value: 'Cardio/Conditioning' }
    ];

    intensityOptions = [
        { label: 'Low', value: 'Low' },
        { label: 'Moderate', value: 'Moderate' },
        { label: 'High', value: 'High' }
    ];

    locationOptions = [
        { label: 'Gym', value: 'Gym' },
        { label: 'Home', value: 'Home' },
        { label: 'Outdoor', value: 'Outdoor' },
        { label: 'Other', value: 'Other' }
    ];

    connectedCallback() {
        this.refreshHandlerId = registerRefreshHandler(this, this.reloadFromPage);
        this.visibilityHandler = () => this.syncToday();
        document.addEventListener('visibilitychange', this.visibilityHandler);
    }

    disconnectedCallback() {
        unregisterRefreshHandler(this.refreshHandlerId);
        document.removeEventListener('visibilitychange', this.visibilityHandler);
    }

    reloadFromPage() {
        this.syncToday();
        return this.wiredSnapshotResult ? refreshApex(this.wiredSnapshotResult) : Promise.resolve();
    }

    syncToday() {
        const today = getLocalTodayIso();
        if (today === this.todayIso) {
            return;
        }
        if (this.logDate === this.todayIso) {
            this.logDate = today;
        }
        this.todayIso = today;
    }

    get weightLabel() {
        return `Weight (${this.goalUnit})`;
    }

    @wire(getTrackerSnapshot, { clientDate: '$todayIso' })
    wiredSnapshot(result) {
        this.wiredSnapshotResult = result;
        if (result.data) {
            const d = result.data;
            this.activeGoal = d.activeGoal;
            this.foodCategories = d.foodCategories || [];
            this.foodItems = d.foodItems || [];
            this.ensureFoodCategorySelection();
            this.recentFoodLogs = (d.recentFoodLogs || []).map((r) => ({
                ...r,
                foodName: r.Food_Item__r ? r.Food_Item__r.Name : (r.Custom_Food_Name__c || 'Adhoc Food')
            }));
            this.recentCardioLogs = d.recentCardioLogs || [];
            this.recentExerciseLogs = d.recentExerciseLogs || [];
            this.recentWeightLogs = d.recentWeightLogs || [];
            this.latestWeightLog = d.latestWeightLog;
            this.todayCaloriesIn = Math.round(d.todayCaloriesIn || 0);
            this.todayProteinG = Math.round(d.todayProteinG || 0);
            this.todayCaloriesBurned = Math.round(d.todayCaloriesBurned || 0);
            this.dailyBmr = Math.round(d.dailyBmr || 0);
            this.todayNetCalories = Math.round(d.todayNetCalories || 0);
            this.todayCardioMinutes = Math.round(d.todayCardioMinutes || 0);
            this.todayExerciseMinutes = Math.round(d.todayExerciseMinutes || 0);
            this.frequentFoods = d.frequentFoods || [];
            this.foodStreak = d.foodStreak || 0;
            this.workoutStreak = d.workoutStreak || 0;
            this.yesterdayFoodCount = d.yesterdayFoodCount || 0;
        }
    }

    get hasGoal() {
        return Boolean(this.activeGoal);
    }

    get hasBmr() {
        return this.dailyBmr > 0;
    }

    get goalUnit() {
        return this.activeGoal?.Weight_Unit__c || 'kg';
    }

    get hasTargetCards() {
        return Boolean(this.activeGoal);
    }

    get targetCards() {
        const t = this.activeGoal;
        if (!t) return [];
        const unit = t.Weight_Unit__c || 'kg';
        const cards = [];

        const pendingCard = (key, label, targetDisplay) => {
            cards.push({
                key,
                label,
                currentDisplay: '—',
                targetDisplay,
                deltaDisplay: 'Not logged yet',
                statusLabel: 'Pending',
                cardClass: 'sc-card sc-neutral',
                badgeClass: 'sc-badge badge-neutral'
            });
        };

        const buildCard = (key, label, current, target, suffix, mode) => {
            if (target === undefined || target === null) return;
            const targetDisplay = `${target}${suffix}`;
            const isDaily = mode === 'daily_min' || mode === 'daily_cap';
            if (current === undefined || current === null || (isDaily && Number(current) === 0)) {
                pendingCard(key, label, targetDisplay);
                return;
            }
            const diff = Number((current - target).toFixed(1));
            let tone = 'good';
            let statusLabel = 'On Pace';
            let deltaDisplay = diff === 0 ? 'At target' : `${diff > 0 ? '+' : ''}${diff}${suffix} vs target`;

            if (mode === 'daily_min') {
                const ratio = target > 0 ? current / target : 1;
                if (ratio >= 0.9) { tone = 'good'; statusLabel = 'On Pace'; }
                else if (ratio >= 0.5) { tone = 'warn'; statusLabel = 'Close'; }
                else { tone = 'bad'; statusLabel = 'Deviating'; }
            } else if (mode === 'daily_cap') {
                const ratio = target > 0 ? current / target : 1;
                if (ratio >= 0.8 && ratio <= 1.05) { tone = 'good'; statusLabel = 'On Pace'; }
                else if (ratio >= 0.5 && ratio <= 1.15) { tone = 'warn'; statusLabel = 'Close'; }
                else { tone = 'bad'; statusLabel = 'Deviating'; }
            }

            cards.push({
                key,
                label,
                currentDisplay: `${current}${suffix}`,
                targetDisplay: `${target}${suffix}`,
                deltaDisplay,
                statusLabel,
                cardClass: `sc-card sc-${tone}`,
                badgeClass: `sc-badge badge-${tone}`
            });
        };

        const calcPaceFraction = () => {
            if (!t.Start_Date__c || !t.Target_Date__c) return null;
            const startMs = new Date(`${t.Start_Date__c}T00:00:00`).getTime();
            const endMs = new Date(`${t.Target_Date__c}T00:00:00`).getTime();
            const todayMs = new Date(`${this.todayIso}T00:00:00`).getTime();
            if (endMs <= startMs) return 1;
            return Math.min(1, Math.max(0, (todayMs - startMs) / (endMs - startMs)));
        };
        const paceFraction = calcPaceFraction();

        const buildPaceCard = (key, label, current, startVal, targetVal, suffix, mode) => {
            if (targetVal === undefined || targetVal === null) return;
            const hasPace = paceFraction !== null && startVal !== undefined && startVal !== null;
            const expectedToday = hasPace
                ? Number((startVal + (targetVal - startVal) * paceFraction).toFixed(1))
                : targetVal;
            const targetDisplay = hasPace
                ? `Exp ${expectedToday}${suffix} (Goal ${targetVal}${suffix})`
                : `${targetVal}${suffix}`;

            if (current === undefined || current === null) {
                pendingCard(key, label, targetDisplay);
                return;
            }

            const diff = Number((current - expectedToday).toFixed(1));
            const gap = Math.abs(diff);
            let tone = 'good';
            let statusLabel = 'On Pace';
            if (mode === 'higher') {
                if (diff >= -0.5) { tone = 'good'; statusLabel = 'On Pace'; }
                else if (diff >= -1.5) { tone = 'warn'; statusLabel = 'Close'; }
                else { tone = 'bad'; statusLabel = 'Deviating'; }
            } else if (mode === 'closer') {
                if (gap <= 0.5) { tone = 'good'; statusLabel = 'On Pace'; }
                else if (gap <= 1.5) { tone = 'warn'; statusLabel = 'Close'; }
                else { tone = 'bad'; statusLabel = 'Deviating'; }
            } else if (diff <= 0.5) {
                tone = 'good';
                statusLabel = 'On Pace';
            } else if (diff <= 1.5) {
                tone = 'warn';
                statusLabel = 'Close';
            } else {
                tone = 'bad';
                statusLabel = 'Deviating';
            }

            const paceRef = hasPace ? 'vs expected today' : 'vs target';
            const deltaDisplay = diff === 0 ? 'Right on pace' : `${diff > 0 ? '+' : ''}${diff}${suffix} ${paceRef}`;
            let covered = 0;
            if (startVal !== undefined && startVal !== null && targetVal !== startVal) {
                if (mode === 'closer') {
                    covered = 100 - (Math.abs(current - targetVal) / Math.abs(targetVal - startVal)) * 100;
                } else {
                    covered = ((current - startVal) / (targetVal - startVal)) * 100;
                }
            } else if (Math.abs(current - targetVal) <= 0.5) {
                covered = 100;
            }
            covered = Math.min(100, Math.max(0, Math.round(covered)));
            cards.push({
                key,
                label,
                currentDisplay: `${current}${suffix}`,
                targetDisplay,
                deltaDisplay,
                statusLabel,
                tone,
                progressStyle: `width: ${covered}%;`,
                fillClass: `mini-fill mini-${tone}`,
                cardClass: `sc-card sc-${tone}`,
                badgeClass: `sc-badge badge-${tone}`
            });
        };

        const goalType = t.Goal_Type__c;
        const weightMode = goalType === 'Weight Gain' ? 'higher' : goalType === 'Maintenance' ? 'closer' : 'lower';
        const compositionMode = goalType === 'Weight Loss' ? 'lower' : 'closer';
        const latestWeight = this.latestWeightLog?.Weight__c ?? this.activeGoal?.Current_Weight__c;
        buildPaceCard('weight', 'Weight', latestWeight, t.Start_Weight__c, t.Target_Weight__c, ` ${unit}`, weightMode);
        buildPaceCard('bmi', 'BMI', this.latestWeightLog?.BMI__c, t.Start_BMI__c, t.Target_BMI__c, '', compositionMode);
        buildPaceCard('fat', 'Body Fat', this.latestWeightLog?.Body_Fat_Percent__c, t.Start_Body_Fat_Percent__c, t.Target_Body_Fat_Percent__c, '%', compositionMode);
        buildPaceCard('muscle', 'Muscle Rate', this.latestWeightLog?.Muscle_Rate_Percent__c, t.Start_Muscle_Rate_Percent__c, t.Target_Muscle_Rate_Percent__c, '%', 'higher');
        buildCard('cal', 'Today Calories', this.todayCaloriesIn, t.Daily_Calorie_Target__c, ' kcal', 'daily_cap');
        buildCard('pro', 'Today Protein', this.todayProteinG, t.Daily_Protein_Target_g__c, 'g', 'daily_min');
        buildCard('cardio', 'Today Cardio', this.todayCardioMinutes, t.Daily_Cardio_Minutes_Target__c, ' min', 'daily_min');
        buildCard('exercise', 'Today Exercise', this.todayExerciseMinutes, t.Daily_Exercise_Minutes_Target__c, ' min', 'daily_min');

        return cards;
    }

    get goalCards() {
        const keys = new Set(['weight', 'bmi', 'fat', 'muscle']);
        return this.targetCards.filter((card) => keys.has(card.key));
    }

    get dailyCards() {
        const keys = new Set(['cal', 'pro', 'cardio', 'exercise']);
        return this.targetCards.filter((card) => keys.has(card.key));
    }

    get currentWeightDisplay() {
        return this.activeGoal?.Current_Weight__c ?? this.activeGoal?.Start_Weight__c ?? '-';
    }

    get goalProgressPercent() {
        return Math.round(this.activeGoal?.Goal_Progress_Percent__c || 0);
    }

    get goalProgressStyle() {
        return `width: ${Math.min(100, Math.max(0, this.goalProgressPercent))}%;`;
    }

    get progressFillClass() {
        const status = this.activeGoal?.Goal_Status__c;
        if (status === 'On Pace' || status === 'Achieved') {
            return 'progress-fill fill-good';
        }
        if (status === 'Close') {
            return 'progress-fill fill-warn';
        }
        if (status === 'Deviating') {
            return 'progress-fill fill-bad';
        }
        return 'progress-fill fill-neutral';
    }

    get paceToggleLabel() {
        return this.showPaceDetails ? 'Hide pace' : 'Show pace';
    }

    handleTogglePace() {
        this.showPaceDetails = !this.showPaceDetails;
    }

    get isFoodMode() { return this.activeMode === 'food'; }
    get isCatalogFoodMode() { return this.foodEntryMode === 'catalog'; }
    get isAdhocFoodMode() { return this.foodEntryMode === 'adhoc'; }
    get catalogChipClass() { return `category-chip ${this.isCatalogFoodMode ? 'selected' : ''}`; }
    get adhocChipClass() { return `category-chip ${this.isAdhocFoodMode ? 'selected' : ''}`; }
    get isCardioMode() { return this.activeMode === 'cardio'; }
    get isExerciseMode() { return this.activeMode === 'exercise'; }
    get isWeightMode() { return this.activeMode === 'weight'; }

    get foodTabClass() { return `mode-tab ${this.isFoodMode ? 'active' : ''}`; }
    get cardioTabClass() { return `mode-tab ${this.isCardioMode ? 'active' : ''}`; }
    get exerciseTabClass() { return `mode-tab ${this.isExerciseMode ? 'active' : ''}`; }
    get weightTabClass() { return `mode-tab ${this.isWeightMode ? 'active' : ''}`; }

    get toggleNewFoodLabel() {
        return this.showNewFoodForm ? 'Close' : '+ Add New Food';
    }

    get foodCategoryChips() {
        const counts = new Map();
        let uncategorized = 0;
        this.foodItems.forEach((item) => {
            if (item.Food_Category__c) {
                counts.set(item.Food_Category__c, (counts.get(item.Food_Category__c) || 0) + 1);
            } else {
                uncategorized += 1;
            }
        });
        const chips = this.foodCategories.map((category) => ({
            id: category.Id,
            label: `${category.Name} ${counts.get(category.Id) || 0}`,
            className: `category-chip ${this.selectedFoodCategoryId === category.Id ? 'selected' : ''}`
        }));
        if (uncategorized > 0) {
            chips.push({
                id: 'uncategorized',
                label: `Uncategorized ${uncategorized}`,
                className: `category-chip ${this.selectedFoodCategoryId === 'uncategorized' ? 'selected' : ''}`
            });
        }
        if (this.foodItems.length > 0) {
            chips.push({
                id: 'all',
                label: `All ${this.foodItems.length}`,
                className: `category-chip ${this.selectedFoodCategoryId === 'all' ? 'selected' : ''}`
            });
        }
        return chips;
    }

    get hasFrequentFoods() {
        return this.frequentFoodChips.length > 0;
    }

    get frequentFoodChips() {
        const itemsById = new Map(this.foodItems.map((item) => [item.Id, item]));
        return this.frequentFoods
            .filter((food) => itemsById.has(food.foodItemId))
            .map((food) => {
                const item = itemsById.get(food.foodItemId);
                const qty = Number(food.typicalQuantity) || 1;
                const kcal = Math.round((item.Calories_Per_Serving__c || 0) * qty);
                const unit = item.Serving_Unit__c || 'serving';
                const servingLabel = qty === 1 ? `1 ${unit}` : `${qty} ${unit}`;
                return {
                    id: food.foodItemId,
                    qty,
                    name: food.name,
                    metaLabel: `${servingLabel} · ${kcal} kcal`,
                    quickLogLabel: `Log ${food.name} now`,
                    tileClass: this.selectedFoodItemId === food.foodItemId ? 'usual-tile selected' : 'usual-tile'
                };
            });
    }

    handleFrequentFoodSelect(event) {
        const { id, qty } = event.currentTarget.dataset;
        const item = this.foodItems.find((food) => food.Id === id);
        if (!item) {
            return;
        }
        this.selectedFoodCategoryId = item.Food_Category__c || 'uncategorized';
        this.foodSearch = '';
        this.selectedFoodItemId = item.Id;
        this.foodServingUnit = item.Serving_Unit__c;
        this.foodQuantity = Number(qty) || 1;
    }

    async handleQuickLogUsual(event) {
        event.stopPropagation();
        const { id, qty } = event.currentTarget.dataset;
        const item = this.foodItems.find((food) => food.Id === id);
        if (!item || this.isSaving) {
            return;
        }
        this.syncToday();
        this.isSaving = true;
        try {
            await logFood({
                foodItemId: item.Id,
                quantity: Number(qty) || 1,
                servingUnit: item.Serving_Unit__c,
                mealType: this.mealType,
                logDate: this.logDate,
                notes: ''
            });
            this.showToast('Logged', `${item.Name} saved.`, 'success');
            await refreshApex(this.wiredSnapshotResult);
            this.dispatchEvent(new RefreshEvent());
        } catch (err) {
            this.showToast('Error', this.extractError(err), 'error');
        } finally {
            this.isSaving = false;
        }
    }

    get foodStreakLabel() {
        return this.streakLabel(this.foodStreak, 'Food logged');
    }

    get workoutStreakLabel() {
        return this.streakLabel(this.workoutStreak, 'Workouts');
    }

    streakLabel(days, label) {
        if (!days) {
            return `${label}: start a streak today`;
        }
        return `${label}: ${days} day${days === 1 ? '' : 's'} in a row`;
    }

    get canCopyYesterday() {
        return this.yesterdayFoodCount > 0 && this.todayCaloriesIn === 0;
    }

    get copyYesterdayLabel() {
        return `Copy yesterday (${this.yesterdayFoodCount})`;
    }

    async handleCopyYesterday() {
        this.syncToday();
        const today = new Date(`${this.todayIso}T00:00:00`);
        today.setDate(today.getDate() - 1);
        const pad = (value) => String(value).padStart(2, '0');
        const yesterdayIso = `${today.getFullYear()}-${pad(today.getMonth() + 1)}-${pad(today.getDate())}`;
        this.isSaving = true;
        try {
            const copied = await copyFoodDay({ fromDate: yesterdayIso, toDate: this.todayIso });
            this.showToast('Copied', `${copied} entries from yesterday logged for today.`, 'success');
            await refreshApex(this.wiredSnapshotResult);
            this.dispatchEvent(new RefreshEvent());
        } catch (err) {
            this.showToast('Error', this.extractError(err), 'error');
        } finally {
            this.isSaving = false;
        }
    }

    get newFoodCategoryOptions() {
        return this.foodCategories.map((category) => ({
            label: category.Name,
            value: category.Id
        }));
    }

    get filteredFoodItems() {
        const term = (this.foodSearch || '').trim().toLowerCase();
        return this.foodItems.filter((item) => {
            const categoryId = item.Food_Category__c || 'uncategorized';
            const inCategory = this.selectedFoodCategoryId === 'all' || categoryId === this.selectedFoodCategoryId;
            if (!inCategory) {
                return false;
            }
            if (!term) {
                return true;
            }
            return (item.Name || '').toLowerCase().includes(term);
        });
    }

    get foodItemOptions() {
        return this.filteredFoodItems.map((item) => {
            const base = item.Base_Quantity__c ? ` = ${item.Base_Quantity__c} ${item.Base_Unit__c || ''}`.trim() : '';
            return {
                label: `${item.Name} (${item.Calories_Per_Serving__c} kcal / 1 ${item.Serving_Unit__c}${base})`,
                value: item.Id
            };
        });
    }

    get filteredFoodCountLabel() {
        const count = this.filteredFoodItems.length;
        const noun = count === 1 ? 'food' : 'foods';
        if (this.selectedFoodCategoryId === 'all') {
            return `${count} ${noun}`;
        }
        const chip = this.foodCategoryChips.find((item) => item.id === this.selectedFoodCategoryId);
        const name = chip ? chip.label.replace(/ \d+$/, '') : 'this category';
        return count === 0 ? `No foods in ${name} yet` : `${count} ${noun} in ${name}`;
    }

    get foodPickerPlaceholder() {
        return this.filteredFoodItems.length ? 'Choose a food...' : 'No foods in this category';
    }

    ensureFoodCategorySelection() {
        const validIds = new Set(this.foodCategories.map((category) => category.Id));
        validIds.add('all');
        validIds.add('uncategorized');
        if (this.selectedFoodCategoryId && validIds.has(this.selectedFoodCategoryId)) {
            return;
        }
        const firstWithFood = this.foodCategories.find((category) =>
            this.foodItems.some((item) => item.Food_Category__c === category.Id)
        );
        this.selectedFoodCategoryId = firstWithFood?.Id || this.foodCategories[0]?.Id || '';
        if (!this.newFoodCategoryId && this.selectedFoodCategoryId) {
            this.newFoodCategoryId = this.selectedFoodCategoryId;
        }
    }

    handleFoodCategorySelect(event) {
        this.selectedFoodCategoryId = event.currentTarget.dataset.id;
        this.foodSearch = '';
        if (this.selectedFoodCategoryId !== 'all' && this.selectedFoodCategoryId !== 'uncategorized') {
            this.newFoodCategoryId = this.selectedFoodCategoryId;
        }
        const stillVisible = this.filteredFoodItems.some((item) => item.Id === this.selectedFoodItemId);
        if (!stillVisible) {
            this.selectedFoodItemId = '';
        }
    }

    get selectedFoodItem() {
        return this.foodItems.find((item) => item.Id === this.selectedFoodItemId) || null;
    }

    get previewBaseTotal() {
        const baseQty = this.selectedFoodItem?.Base_Quantity__c;
        if (!baseQty) return '';
        const qty = Number(this.foodQuantity) || 0;
        const total = Number((baseQty * qty).toFixed(1));
        return `${total} ${this.selectedFoodItem?.Base_Unit__c || ''}`.trim();
    }

    get previewCalories() {
        const qty = Number(this.foodQuantity) || 0;
        return Math.round((this.selectedFoodItem?.Calories_Per_Serving__c || 0) * qty);
    }

    get previewProtein() {
        const qty = Number(this.foodQuantity) || 0;
        return ((this.selectedFoodItem?.Protein_Per_Serving_g__c || 0) * qty).toFixed(1);
    }

    get previewCarbs() {
        const qty = Number(this.foodQuantity) || 0;
        return ((this.selectedFoodItem?.Carbs_Per_Serving_g__c || 0) * qty).toFixed(1);
    }

    get previewFat() {
        const qty = Number(this.foodQuantity) || 0;
        return ((this.selectedFoodItem?.Fat_Per_Serving_g__c || 0) * qty).toFixed(1);
    }

    get lastWeightPlaceholder() {
        return this.latestWeightLog?.Weight__c ? `Last: ${this.latestWeightLog.Weight__c}` : 'e.g. 78.5';
    }

    get lastBmiPlaceholder() {
        return this.latestWeightLog?.BMI__c ? `Last: ${this.latestWeightLog.BMI__c}` : 'e.g. 24.2';
    }

    get lastBodyFatPlaceholder() {
        return this.latestWeightLog?.Body_Fat_Percent__c ? `Last: ${this.latestWeightLog.Body_Fat_Percent__c}%` : 'e.g. 18.5';
    }

    get lastMuscleRatePlaceholder() {
        return this.latestWeightLog?.Muscle_Rate_Percent__c ? `Last: ${this.latestWeightLog.Muscle_Rate_Percent__c}%` : 'e.g. 42.0';
    }

    get recentSectionTitle() {
        if (this.isFoodMode) return 'Recent Food Logs';
        if (this.isCardioMode) return 'Recent Cardio';
        if (this.isExerciseMode) return 'Recent Workout Sessions';
        return 'Recent Body Check-Ins';
    }

    handleModeChange(event) {
        this.activeMode = event.currentTarget.dataset.mode;
    }

    handleFoodEntryModeChange(event) {
        this.foodEntryMode = event.currentTarget.dataset.entryMode;
        if (this.foodEntryMode === 'adhoc') {
            this.showNewFoodForm = false;
        }
    }

    handleToggleNewFood() {
        this.showNewFoodForm = !this.showNewFoodForm;
    }

    handleInputChange(event) {
        const field = event.target.dataset.field;
        if (field) {
            this[field] = event.detail.value;
        }
    }

    handleFoodItemSelect(event) {
        this.selectedFoodItemId = event.detail.value;
        const item = this.selectedFoodItem;
        if (item) {
            this.foodServingUnit = item.Serving_Unit__c;
        }
    }

    handleQuickQty(event) {
        this.foodQuantity = Number(event.currentTarget.dataset.qty);
    }

    handleFocusGroupChange(event) {
        this.selectedFocusGroups = event.detail.value;
    }

    async handleRefresh() {
        await refreshApex(this.wiredSnapshotResult);
    }

    async handleCreateFoodItem() {
        let categoryId = this.newFoodCategoryId;
        const typedCategory = (this.newCategoryName || '').trim();
        if (!this.newFoodName || this.newFoodName.trim() === '') {
            this.showToast('Error', 'Food name is required.', 'error');
            return;
        }
        if (!typedCategory && (!categoryId || categoryId === 'all' || categoryId === 'uncategorized')) {
            this.showToast('Error', 'Choose a category, or type a new one such as Omelette or Juices.', 'error');
            return;
        }
        this.isSaving = true;
        try {
            if (typedCategory) {
                const category = await createFoodCategory({ name: typedCategory });
                categoryId = category.Id;
                this.newFoodCategoryId = category.Id;
                this.selectedFoodCategoryId = category.Id;
            }
            const created = await createFoodItem({
                name: this.newFoodName,
                categoryId,
                servingUnit: this.newFoodUnit,
                servingSizeLabel: this.newFoodLabel,
                caloriesPerServing: Number(this.newFoodCalories),
                proteinPerServing: Number(this.newFoodProtein || 0),
                carbsPerServing: Number(this.newFoodCarbs || 0),
                fatPerServing: Number(this.newFoodFat || 0)
            });
            this.showToast('Food Added', `${created.Name} saved to Master Database.`, 'success');
            this.showNewFoodForm = false;
            this.newFoodName = '';
            this.newFoodLabel = '';
            this.newFoodCalories = null;
            this.newCategoryName = '';
            this.selectedFoodCategoryId = created.Food_Category__c || categoryId;
            await refreshApex(this.wiredSnapshotResult);
            this.dispatchEvent(new RefreshEvent());
            this.selectedFoodItemId = created.Id;
            this.foodServingUnit = created.Serving_Unit__c;
        } catch (err) {
            this.showToast('Error', this.extractError(err), 'error');
        } finally {
            this.isSaving = false;
        }
    }

    async handleLogFood() {
        this.syncToday();
        this.isSaving = true;
        try {
            await logFood({
                foodItemId: this.selectedFoodItemId,
                quantity: Number(this.foodQuantity),
                servingUnit: this.foodServingUnit,
                mealType: this.mealType,
                logDate: this.logDate,
                notes: this.notes
            });
            this.showToast('Logged', 'Food entry saved.', 'success');
            this.selectedFoodItemId = '';
            this.foodQuantity = 1;
            this.foodServingUnit = '';
            this.notes = '';
            await refreshApex(this.wiredSnapshotResult);
            this.dispatchEvent(new RefreshEvent());
        } catch (err) {
            this.showToast('Error', this.extractError(err), 'error');
        } finally {
            this.isSaving = false;
        }
    }

    async handleLogAdhocFood() {
        this.syncToday();
        this.isSaving = true;
        try {
            await logAdhocFood({
                foodName: this.adhocFoodName,
                calories: this.adhocCalories !== null && this.adhocCalories !== '' ? Number(this.adhocCalories) : null,
                protein: this.adhocProtein !== null && this.adhocProtein !== '' ? Number(this.adhocProtein) : 0,
                carbs: this.adhocCarbs !== null && this.adhocCarbs !== '' ? Number(this.adhocCarbs) : 0,
                fat: this.adhocFat !== null && this.adhocFat !== '' ? Number(this.adhocFat) : 0,
                quantity: Number(this.adhocQuantity || 1),
                servingUnit: this.adhocServingUnit,
                mealType: this.mealType,
                logDate: this.logDate,
                notes: this.notes
            });
            this.showToast('Logged', 'Adhoc meal saved.', 'success');
            this.adhocFoodName = '';
            this.adhocCalories = null;
            this.adhocProtein = null;
            this.adhocCarbs = null;
            this.adhocFat = null;
            this.adhocQuantity = 1;
            this.adhocServingUnit = 'Portion';
            this.notes = '';
            await refreshApex(this.wiredSnapshotResult);
            this.dispatchEvent(new RefreshEvent());
        } catch (err) {
            this.showToast('Error', this.extractError(err), 'error');
        } finally {
            this.isSaving = false;
        }
    }

    async handleLogCardio() {
        this.syncToday();
        this.isSaving = true;
        try {
            await logCardio({
                activityType: this.cardioActivity,
                durationMinutes: Number(this.cardioDuration),
                distance: this.cardioDistance ? Number(this.cardioDistance) : null,
                distanceUnit: this.cardioDistanceUnit,
                caloriesBurned: this.cardioCalories ? Number(this.cardioCalories) : 0,
                logDate: this.logDate,
                notes: this.notes
            });
            this.showToast('Logged', 'Cardio session saved.', 'success');
            this.cardioDuration = '';
            this.cardioDistance = '';
            this.cardioCalories = '';
            this.notes = '';
            await refreshApex(this.wiredSnapshotResult);
            this.dispatchEvent(new RefreshEvent());
        } catch (err) {
            this.showToast('Error', this.extractError(err), 'error');
        } finally {
            this.isSaving = false;
        }
    }

    async handleLogExercise() {
        this.syncToday();
        this.isSaving = true;
        try {
            await logExercise({
                focusGroups: this.selectedFocusGroups,
                durationMinutes: Number(this.exerciseDuration),
                caloriesBurned: this.exerciseCalories ? Number(this.exerciseCalories) : 0,
                intensity: this.exerciseIntensity,
                location: this.exerciseLocation,
                logDate: this.logDate,
                notes: this.notes
            });
            this.showToast('Logged', 'Workout session saved.', 'success');
            this.selectedFocusGroups = [];
            this.exerciseDuration = '';
            this.exerciseCalories = '';
            this.notes = '';
            await refreshApex(this.wiredSnapshotResult);
            this.dispatchEvent(new RefreshEvent());
        } catch (err) {
            this.showToast('Error', this.extractError(err), 'error');
        } finally {
            this.isSaving = false;
        }
    }

    async handleLogWeight() {
        this.syncToday();
        this.isSaving = true;
        try {
            await logWeight({
                weight: Number(this.weightValue),
                bmi: this.bmiValue ? Number(this.bmiValue) : null,
                bodyFatPercent: this.bodyFatValue ? Number(this.bodyFatValue) : null,
                muscleRatePercent: this.muscleRateValue ? Number(this.muscleRateValue) : null,
                logDate: this.logDate,
                notes: this.notes
            });
            this.showToast('Saved', 'Daily body check-in logged and goal updated.', 'success');
            this.weightValue = '';
            this.bmiValue = '';
            this.bodyFatValue = '';
            this.muscleRateValue = '';
            this.notes = '';
            await refreshApex(this.wiredSnapshotResult);
            this.dispatchEvent(new RefreshEvent());
        } catch (err) {
            this.showToast('Error', this.extractError(err), 'error');
        } finally {
            this.isSaving = false;
        }
    }

    extractError(err) {
        return err?.body?.message || err?.message || 'Unexpected error occurred.';
    }

    showToast(title, message, variant) {
        this.dispatchEvent(new ShowToastEvent({ title, message, variant }));
    }
}