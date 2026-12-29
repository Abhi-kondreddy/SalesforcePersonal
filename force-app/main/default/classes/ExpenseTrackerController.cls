/**
 * Server side of the Money app: quick logging, the home snapshot, category budgets, and monthly analysis.
 */
public with sharing class ExpenseTrackerController {
    private static final Integer DEFAULT_RECENT_LIMIT = 10;

    /**
     * Snapshot DTO returned to the mobile Quick Expense Logger component.
     */
    public class TrackerSnapshotDTO {
        @AuraEnabled public List<Expense_Category__c> categories;
        @AuraEnabled public List<Expense__c> recentExpenses;
        @AuraEnabled public List<String> paymentMethods;
        @AuraEnabled public Decimal todayTotal;
        @AuraEnabled public Decimal monthTotal;
        @AuraEnabled public Decimal budgetedMonthTotal;
        @AuraEnabled public Decimal totalMonthlyBudget;
        @AuraEnabled public List<Deposited_Account__c> accounts;

        public TrackerSnapshotDTO() {
            this.accounts = new List<Deposited_Account__c>();
            this.categories = new List<Expense_Category__c>();
            this.recentExpenses = new List<Expense__c>();
            this.paymentMethods = new List<String>();
            this.todayTotal = 0;
            this.monthTotal = 0;
            this.budgetedMonthTotal = 0;
            this.totalMonthlyBudget = 0;
        }
    }

    /**
     * Category detail DTO returned to the Category Budget Card component.
     */
    public class CategorySummaryDTO {
        @AuraEnabled public Expense_Category__c category;
        @AuraEnabled public List<Expense__c> recentExpenses;
        @AuraEnabled public List<String> paymentMethods;

        public CategorySummaryDTO() {
            this.recentExpenses = new List<Expense__c>();
            this.paymentMethods = new List<String>();
        }
    }

    /**
     * Retrieves active categories, monthly/daily spend totals, payment methods, and recent expenses.
     *
     * @return TrackerSnapshotDTO containing mobile home screen data.
     */
    @AuraEnabled(cacheable=true)
    public static TrackerSnapshotDTO getTrackerSnapshot() {
        try {
            TrackerSnapshotDTO snapshot = new TrackerSnapshotDTO();
            snapshot.categories = ExpenseCategorySelector.selectActiveCategories();
            snapshot.recentExpenses = ExpenseSelector.selectRecentExpenses(DEFAULT_RECENT_LIMIT);
            snapshot.paymentMethods = getActivePaymentMethods();
            Date monthStart = Date.today().toStartOfMonth();
            snapshot.todayTotal = MoneyMath.spentFor(Date.today(), Date.today().addDays(1));
            snapshot.monthTotal = MoneyMath.spentFor(monthStart, monthStart.addMonths(1));
            snapshot.accounts = [
                SELECT Id, Name, Account_Type__c FROM Deposited_Account__c WHERE Active__c = TRUE WITH USER_MODE ORDER BY Name LIMIT 50
            ];

            Decimal budgetSum = 0;
            for (Expense_Category__c category : snapshot.categories) {
                if (category.Monthly_Budget__c != null && category.Monthly_Budget__c > 0) {
                    budgetSum += category.Monthly_Budget__c;
                    snapshot.budgetedMonthTotal += category.Current_Month_Spent__c ?? 0;
                }
            }
            snapshot.totalMonthlyBudget = budgetSum;
            return snapshot;
        } catch (Exception ex) {
            throw buildAuraException('Unable to load your money data.');
        }
    }

    /**
     * Retrieves category budget metrics and recent child expenses for a single category record.
     *
     * @param categoryId Target Expense_Category__c record ID.
     * @return CategorySummaryDTO with category metrics and recent expenses.
     */
    @AuraEnabled(cacheable=true)
    public static CategorySummaryDTO getCategorySummary(Id categoryId) {
        if (categoryId == null) {
            throw buildAuraException('Category ID is required.');
        }
        try {
            List<Expense_Category__c> categories = ExpenseCategorySelector.selectByIds(
                new Set<Id>{ categoryId }
            );
            if (categories.isEmpty()) {
                throw buildAuraException('Expense category was not found.');
            }
            CategorySummaryDTO summary = new CategorySummaryDTO();
            summary.category = categories[0];
            summary.recentExpenses = ExpenseSelector.selectRecentByCategory(
                categoryId,
                DEFAULT_RECENT_LIMIT
            );
            summary.paymentMethods = getActivePaymentMethods();
            return summary;
        } catch (AuraHandledException ex) {
            throw ex;
        } catch (Exception ex) {
            throw buildAuraException('Unable to load category summary.');
        }
    }

    /**
     * Month-filtered expense ledger returned to the Category Expenses tab.
     */
    public class CategoryExpensesDTO {
        @AuraEnabled public List<Expense__c> expenses;
        @AuraEnabled public List<String> availableMonths;
        @AuraEnabled public List<String> paymentMethods;
        @AuraEnabled public Decimal filteredTotal;
        @AuraEnabled public Integer expenseCount;

        public CategoryExpensesDTO() {
            this.expenses = new List<Expense__c>();
            this.availableMonths = new List<String>();
            this.paymentMethods = new List<String>();
            this.filteredTotal = 0;
            this.expenseCount = 0;
        }
    }

    /**
     * Retrieves expenses for a category, optionally limited to one YYYY-MM month.
     *
     * @param categoryId Target Expense_Category__c record ID.
     * @param expenseMonth Month key in YYYY-MM format, ALL, or blank for every month.
     * @return CategoryExpensesDTO with matching expenses, available months, and totals.
     */
    @AuraEnabled(cacheable=true)
    public static CategoryExpensesDTO getCategoryExpenses(Id categoryId, String expenseMonth) {
        if (categoryId == null) {
            throw buildAuraException('Category ID is required.');
        }
        try {
            CategoryExpensesDTO ledger = new CategoryExpensesDTO();
            ledger.expenses = ExpenseSelector.selectByCategoryAndMonth(categoryId, expenseMonth);
            ledger.availableMonths = ExpenseSelector.selectDistinctMonthsByCategory(categoryId);
            ledger.paymentMethods = getActivePaymentMethods();
            Decimal total = 0;
            for (Expense__c expense : ledger.expenses) {
                total += expense.Amount__c ?? 0;
            }
            ledger.filteredTotal = total;
            ledger.expenseCount = ledger.expenses.size();
            return ledger;
        } catch (AuraHandledException ex) {
            throw ex;
        } catch (Exception ex) {
            throw buildAuraException('Unable to load category expenses.');
        }
    }

    /**
     * Creates a new Expense__c record in user mode.
     *
     * @param categoryId Parent Expense_Category__c ID.
     * @param amount Positive expense amount.
     * @param expenseDate Calendar date of expense; defaults to today if null.
     * @param merchant Optional merchant or short description.
     * @param paymentMethod Optional payment method picklist value.
     * @param notes Optional additional notes.
     * @param paidFromAccountId Optional Deposited_Account__c the money came out of.
     * @return Created Expense__c record ID.
     */
    @AuraEnabled
    public static Id logExpense(
        Id categoryId,
        Decimal amount,
        Date expenseDate,
        String merchant,
        String paymentMethod,
        String notes,
        Id paidFromAccountId
    ) {
        if (categoryId == null) {
            throw buildAuraException('Please select an expense category.');
        }
        if (amount == null || amount <= 0) {
            throw buildAuraException('Please enter an amount greater than zero.');
        }

        try {
            Expense__c expense = new Expense__c(
                Expense_Category__c = categoryId,
                Amount__c = amount,
                Expense_Date__c = expenseDate ?? Date.today(),
                Merchant__c = String.isBlank(merchant) ? null : merchant.trim(),
                Payment_Method__c = String.isBlank(paymentMethod) ? null : paymentMethod,
                Notes__c = String.isBlank(notes) ? null : notes.trim(),
                Paid_From_Account__c = paidFromAccountId
            );
            Database.insert(expense, AccessLevel.USER_MODE);
            return expense.Id;
        } catch (DmlException ex) {
            throw buildAuraException(ex.getDmlMessage(0));
        } catch (Exception ex) {
            throw buildAuraException('Unable to save expense.');
        }
    }

    /**
     * Deletes an Expense__c record by ID in user mode.
     *
     * @param expenseId Record ID of the Expense__c to delete.
     */
    @AuraEnabled
    public static void deleteExpense(Id expenseId) {
        if (expenseId == null) {
            throw buildAuraException('Expense ID is required.');
        }
        try {
            List<Expense__c> expenses = ExpenseSelector.selectById(expenseId);
            if (expenses.isEmpty()) {
                throw buildAuraException('Expense record was not found.');
            }
            Database.delete(expenses, AccessLevel.USER_MODE);
        } catch (AuraHandledException ex) {
            throw ex;
        } catch (DmlException ex) {
            throw buildAuraException(ex.getDmlMessage(0));
        } catch (Exception ex) {
            throw buildAuraException('Unable to delete expense.');
        }
    }

    /**
     * Aggregated spend bucket for category, payment method, category type, or merchant charts.
     */
    public class AnalysisBucketDTO {
        @AuraEnabled public String label;
        @AuraEnabled public String secondaryId;
        @AuraEnabled public String colorHex;
        @AuraEnabled public Decimal totalAmount;
        @AuraEnabled public Integer expenseCount;
        @AuraEnabled public Decimal budgetAmount;
        @AuraEnabled public Decimal sharePercent;

        public AnalysisBucketDTO() {
            this.totalAmount = 0;
            this.expenseCount = 0;
            this.budgetAmount = 0;
            this.sharePercent = 0;
        }
    }

    /**
     * Daily spend point for the selected month.
     */
    public class DailySpendDTO {
        @AuraEnabled public Date expenseDate;
        @AuraEnabled public Integer dayOfMonth;
        @AuraEnabled public Decimal totalAmount;
        @AuraEnabled public Integer expenseCount;
    }

    /**
     * Monthly spend point for the rolling 12-month trend.
     */
    public class MonthlyTrendDTO {
        @AuraEnabled public String monthKey;
        @AuraEnabled public Decimal totalAmount;
        @AuraEnabled public Integer expenseCount;
        @AuraEnabled public Decimal incomeAmount;
    }

    /**
     * Full analytics payload returned to the Analyze tab LWC.
     */
    public class ExpenseAnalysisDTO {
        @AuraEnabled public String selectedMonth;
        @AuraEnabled public String previousMonth;
        @AuraEnabled public List<String> availableMonths;
        @AuraEnabled public Decimal totalSpent;
        @AuraEnabled public Integer expenseCount;
        @AuraEnabled public Decimal averageExpense;
        @AuraEnabled public Decimal previousMonthSpent;
        @AuraEnabled public Decimal monthOverMonthDelta;
        @AuraEnabled public Decimal monthOverMonthPercent;
        @AuraEnabled public Decimal totalMonthlyBudget;
        @AuraEnabled public Decimal budgetUsedPercent;
        @AuraEnabled public Decimal budgetRemaining;
        @AuraEnabled public Decimal largestExpenseAmount;
        @AuraEnabled public List<AnalysisBucketDTO> byCategory;
        @AuraEnabled public List<DailySpendDTO> byDay;
        @AuraEnabled public List<AnalysisBucketDTO> byPaymentMethod;
        @AuraEnabled public List<AnalysisBucketDTO> byCategoryType;
        @AuraEnabled public List<AnalysisBucketDTO> topMerchants;
        @AuraEnabled public List<MonthlyTrendDTO> monthlyTrend;
        @AuraEnabled public List<Expense__c> largestExpenses;
        @AuraEnabled public Decimal totalIncome;
        @AuraEnabled public Decimal savedAmount;
        @AuraEnabled public Decimal savingsRate;
        @AuraEnabled public Decimal previousSavingsRate;

        public ExpenseAnalysisDTO() {
            this.totalIncome = 0;
            this.savedAmount = 0;
            this.availableMonths = new List<String>();
            this.totalSpent = 0;
            this.expenseCount = 0;
            this.averageExpense = 0;
            this.previousMonthSpent = 0;
            this.monthOverMonthDelta = 0;
            this.totalMonthlyBudget = 0;
            this.budgetUsedPercent = 0;
            this.budgetRemaining = 0;
            this.largestExpenseAmount = 0;
            this.byCategory = new List<AnalysisBucketDTO>();
            this.byDay = new List<DailySpendDTO>();
            this.byPaymentMethod = new List<AnalysisBucketDTO>();
            this.byCategoryType = new List<AnalysisBucketDTO>();
            this.topMerchants = new List<AnalysisBucketDTO>();
            this.monthlyTrend = new List<MonthlyTrendDTO>();
            this.largestExpenses = new List<Expense__c>();
        }
    }

    /**
     * Retrieves comprehensive monthly spending analytics and a 12-month trend for the Analyze tab.
     *
     * @param expenseMonth Target month in YYYY-MM format; blank defaults to the current calendar month.
     * @return ExpenseAnalysisDTO containing KPIs, breakdowns, trend, and largest expenses.
     */
    @AuraEnabled(cacheable=true)
    public static ExpenseAnalysisDTO getExpenseAnalysis(String expenseMonth) {
        try {
            Date monthStart = parseMonthStart(expenseMonth);
            Date nextMonthStart = monthStart.addMonths(1);
            Date prevMonthStart = monthStart.addMonths(-1);

            ExpenseAnalysisDTO analysis = new ExpenseAnalysisDTO();
            analysis.selectedMonth = formatMonthKey(monthStart);
            analysis.previousMonth = formatMonthKey(prevMonthStart);
            analysis.availableMonths = ExpenseSelector.selectDistinctMonths();

            AggregateResult summary = ExpenseSelector.selectMonthSummary(monthStart, nextMonthStart);
            Decimal totalLogged = 0;
            analysis.totalSpent = MoneyMath.spentFor(monthStart, nextMonthStart);
            if (summary != null) {
                totalLogged = (Decimal) summary.get('totalAmount') ?? 0;
                analysis.expenseCount = (Integer) summary.get('expenseCount') ?? 0;
                analysis.largestExpenseAmount = (Decimal) summary.get('maxAmount') ?? 0;
            }
            if (analysis.expenseCount > 0) {
                analysis.averageExpense = (totalLogged / analysis.expenseCount).setScale(2, RoundingMode.HALF_UP);
            }

            analysis.previousMonthSpent = MoneyMath.spentFor(prevMonthStart, monthStart);
            analysis.monthOverMonthDelta = analysis.totalSpent - analysis.previousMonthSpent;
            if (analysis.previousMonthSpent > 0) {
                analysis.monthOverMonthPercent = (
                    (analysis.monthOverMonthDelta / analysis.previousMonthSpent) * 100
                ).setScale(1, RoundingMode.HALF_UP);
            }

            Decimal budgetSum = 0;
            Map<Id, Decimal> budgetByCategoryId = new Map<Id, Decimal>();
            for (Expense_Category__c category : ExpenseCategorySelector.selectActiveCategories()) {
                if (category.Monthly_Budget__c != null && category.Monthly_Budget__c > 0) {
                    budgetSum += category.Monthly_Budget__c;
                    budgetByCategoryId.put(category.Id, category.Monthly_Budget__c);
                }
            }
            analysis.totalMonthlyBudget = budgetSum;

            Decimal budgetedSpent = 0;
            for (AggregateResult row : ExpenseSelector.selectTotalsByCategoryForRange(monthStart, nextMonthStart)) {
                AnalysisBucketDTO bucket = new AnalysisBucketDTO();
                Id catId = (Id) row.get('categoryId');
                bucket.secondaryId = (String) catId;
                bucket.label = (String) row.get('categoryName');
                bucket.colorHex = (String) row.get('colorHex');
                bucket.totalAmount = (Decimal) row.get('totalAmount') ?? 0;
                bucket.expenseCount = (Integer) row.get('expenseCount') ?? 0;
                bucket.budgetAmount = budgetByCategoryId.containsKey(catId) ? budgetByCategoryId.get(catId) : 0;
                bucket.sharePercent = calculateShare(bucket.totalAmount, totalLogged);
                analysis.byCategory.add(bucket);
                if (budgetByCategoryId.containsKey(catId)) {
                    budgetedSpent += bucket.totalAmount;
                }
            }
            if (budgetSum > 0) {
                analysis.budgetUsedPercent = ((budgetedSpent / budgetSum) * 100).setScale(1, RoundingMode.HALF_UP);
                analysis.budgetRemaining = budgetSum - budgetedSpent;
            }

            for (AggregateResult row : ExpenseSelector.selectTotalsByDayForRange(monthStart, nextMonthStart)) {
                Date dayDate = (Date) row.get('expenseDate');
                if (dayDate == null) {
                    continue;
                }
                DailySpendDTO point = new DailySpendDTO();
                point.expenseDate = dayDate;
                point.dayOfMonth = dayDate.day();
                point.totalAmount = (Decimal) row.get('totalAmount') ?? 0;
                point.expenseCount = (Integer) row.get('expenseCount') ?? 0;
                analysis.byDay.add(point);
            }

            for (AggregateResult row : ExpenseSelector.selectTotalsByPaymentMethodForRange(monthStart, nextMonthStart)) {
                AnalysisBucketDTO bucket = new AnalysisBucketDTO();
                String method = (String) row.get('paymentMethod');
                bucket.label = String.isBlank(method) ? 'Unspecified' : method;
                bucket.totalAmount = (Decimal) row.get('totalAmount') ?? 0;
                bucket.expenseCount = (Integer) row.get('expenseCount') ?? 0;
                bucket.sharePercent = calculateShare(bucket.totalAmount, totalLogged);
                analysis.byPaymentMethod.add(bucket);
            }

            for (AggregateResult row : ExpenseSelector.selectTotalsByCategoryTypeForRange(monthStart, nextMonthStart)) {
                AnalysisBucketDTO bucket = new AnalysisBucketDTO();
                String catType = (String) row.get('categoryType');
                bucket.label = String.isBlank(catType) ? 'Uncategorized' : catType;
                bucket.totalAmount = (Decimal) row.get('totalAmount') ?? 0;
                bucket.expenseCount = (Integer) row.get('expenseCount') ?? 0;
                bucket.sharePercent = calculateShare(bucket.totalAmount, totalLogged);
                analysis.byCategoryType.add(bucket);
            }

            for (AggregateResult row : ExpenseSelector.selectTopMerchantsForRange(monthStart, nextMonthStart, 8)) {
                AnalysisBucketDTO bucket = new AnalysisBucketDTO();
                bucket.label = (String) row.get('merchant');
                bucket.totalAmount = (Decimal) row.get('totalAmount') ?? 0;
                bucket.expenseCount = (Integer) row.get('expenseCount') ?? 0;
                bucket.sharePercent = calculateShare(bucket.totalAmount, totalLogged);
                analysis.topMerchants.add(bucket);
            }

            MoneyMath.Savings savings = MoneyMath.savingsFor(monthStart, nextMonthStart);
            analysis.totalIncome = savings.income;
            analysis.savedAmount = savings.saved;
            analysis.savingsRate = savings.rate;
            analysis.previousSavingsRate = MoneyMath.savingsFor(prevMonthStart, monthStart).rate;

            Date trendStart = Date.today().toStartOfMonth().addMonths(-11);
            Map<String, Decimal> incomeByKey = MoneyMath.incomeByMonth(trendStart);
            Map<String, MonthlyTrendDTO> trendByKey = new Map<String, MonthlyTrendDTO>();
            for (AggregateResult row : ExpenseSelector.selectMonthlyTrend(trendStart)) {
                Integer y = (Integer) row.get('expenseYear');
                Integer m = (Integer) row.get('expenseMonth');
                String key = String.valueOf(y) + '-' + String.valueOf(m).leftPad(2, '0');
                MonthlyTrendDTO point = new MonthlyTrendDTO();
                point.monthKey = key;
                point.totalAmount = (Decimal) row.get('totalAmount') ?? 0;
                point.expenseCount = (Integer) row.get('expenseCount') ?? 0;
                trendByKey.put(key, point);
            }
            for (Integer i = 0; i < 12; i++) {
                String key = formatMonthKey(trendStart.addMonths(i));
                if (trendByKey.containsKey(key)) {
                    analysis.monthlyTrend.add(trendByKey.get(key));
                } else {
                    MonthlyTrendDTO emptyPoint = new MonthlyTrendDTO();
                    emptyPoint.monthKey = key;
                    emptyPoint.totalAmount = 0;
                    emptyPoint.expenseCount = 0;
                    analysis.monthlyTrend.add(emptyPoint);
                }
                analysis.monthlyTrend[i].incomeAmount = incomeByKey.containsKey(key) ? incomeByKey.get(key) : 0;
            }

            analysis.largestExpenses = ExpenseSelector.selectLargestExpensesForRange(monthStart, nextMonthStart, 8);
            return analysis;
        } catch (AuraHandledException ex) {
            throw ex;
        } catch (Exception ex) {
            throw buildAuraException('Unable to load expense analytics.');
        }
    }

    private static Date parseMonthStart(String expenseMonth) {
        if (String.isBlank(expenseMonth)) {
            return Date.today().toStartOfMonth();
        }
        List<String> parts = expenseMonth.trim().split('-');
        if (parts.size() == 2) {
            try {
                Integer yearVal = Integer.valueOf(parts[0]);
                Integer monthVal = Integer.valueOf(parts[1]);
                if (monthVal >= 1 && monthVal <= 12) {
                    return Date.newInstance(yearVal, monthVal, 1);
                }
            } catch (Exception ignored) {
                return Date.today().toStartOfMonth();
            }
        }
        return Date.today().toStartOfMonth();
    }

    private static String formatMonthKey(Date value) {
        return String.valueOf(value.year()) + '-' + String.valueOf(value.month()).leftPad(2, '0');
    }

    private static Decimal calculateShare(Decimal part, Decimal whole) {
        if (whole == null || whole <= 0 || part == null || part <= 0) {
            return 0;
        }
        return ((part / whole) * 100).setScale(1, RoundingMode.HALF_UP);
    }

    private static List<String> getActivePaymentMethods() {
        List<String> values = new List<String>();
        for (Schema.PicklistEntry entry : Expense__c.Payment_Method__c.getDescribe().getPicklistValues()) {
            if (entry.isActive()) {
                values.add(entry.getValue());
            }
        }
        return values;
    }

    private static AuraHandledException buildAuraException(String message) {
        AuraHandledException ex = new AuraHandledException(message);
        ex.setMessage(message);
        return ex;
    }
}