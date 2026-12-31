/**
 * AuraEnabled controller for the Trip Planner home page, itinerary, bookings, places, media, budget, and packing list.
 */
public with sharing class TripPlannerController {
    private static final Set<String> ASSIGNABLE_OBJECTS = new Set<String>{
        'Booking__c',
        'Place_To_Visit__c',
        'Media__c'
    };

    /**
     * Home screen payload: upcoming trips and, when one is already underway, that day's plan.
     */
    public class HomeDTO {
        @AuraEnabled
        public List<Trip__c> upcomingTrips;
        @AuraEnabled
        public TripOverviewDTO activeOverview;

        /**
         * Empty home payload.
         */
        public HomeDTO() {
            this.upcomingTrips = new List<Trip__c>();
        }
    }

    /**
     * One trip plus the items scheduled for today and packing progress.
     */
    public class TripOverviewDTO {
        @AuraEnabled
        public Trip__c trip;
        @AuraEnabled
        public Trip_Day__c today;
        @AuraEnabled
        public List<Booking__c> todayBookings;
        @AuraEnabled
        public List<Place_To_Visit__c> todayPlaces;
        @AuraEnabled
        public List<Media__c> todayMedia;
        @AuraEnabled
        public List<To_Do__c> todayTodos;
        @AuraEnabled
        public Integer packingPacked;
        @AuraEnabled
        public Integer packingTotal;

        /**
         * Empty overview.
         */
        public TripOverviewDTO() {
            this.todayBookings = new List<Booking__c>();
            this.todayPlaces = new List<Place_To_Visit__c>();
            this.todayMedia = new List<Media__c>();
            this.todayTodos = new List<To_Do__c>();
            this.packingPacked = 0;
            this.packingTotal = 0;
        }
    }

    /**
     * One day of the itinerary, with the records assigned to it.
     */
    public class DayPlanDTO {
        @AuraEnabled
        public Trip_Day__c day;
        @AuraEnabled
        public List<Booking__c> bookings;
        @AuraEnabled
        public List<Place_To_Visit__c> places;
        @AuraEnabled
        public List<Media__c> media;

        /**
         * @param day Trip day this column represents.
         */
        public DayPlanDTO(Trip_Day__c day) {
            this.day = day;
            this.bookings = new List<Booking__c>();
            this.places = new List<Place_To_Visit__c>();
            this.media = new List<Media__c>();
        }
    }

    /**
     * Full itinerary, including records that are not on a day yet.
     */
    public class ItineraryDTO {
        @AuraEnabled
        public Trip__c trip;
        @AuraEnabled
        public List<DayPlanDTO> days;
        @AuraEnabled
        public List<Booking__c> unscheduledBookings;
        @AuraEnabled
        public List<Place_To_Visit__c> unscheduledPlaces;
        @AuraEnabled
        public List<Media__c> unscheduledMedia;

        /**
         * Empty itinerary.
         */
        public ItineraryDTO() {
            this.days = new List<DayPlanDTO>();
            this.unscheduledBookings = new List<Booking__c>();
            this.unscheduledPlaces = new List<Place_To_Visit__c>();
            this.unscheduledMedia = new List<Media__c>();
        }
    }

    /**
     * Booked and spent totals for one spend type.
     */
    public class SpendTypeTotalDTO {
        @AuraEnabled
        public String spendType;
        @AuraEnabled
        public Decimal budget;
        @AuraEnabled
        public Decimal booked;
        @AuraEnabled
        public Decimal spent;
        @AuraEnabled
        public Decimal remaining;

        /**
         * @param spendType Budget bucket name.
         * @param budget Amount planned for this category.
         * @param booked Sum of booking costs.
         * @param spent Sum of trip expenses.
         */
        public SpendTypeTotalDTO(String spendType, Decimal budget, Decimal booked, Decimal spent) {
            this.spendType = spendType;
            this.budget = budget == null ? 0 : budget;
            this.booked = booked == null ? 0 : booked;
            this.spent = spent == null ? 0 : spent;
            this.remaining = this.budget - this.spent;
        }
    }

    /**
     * Trip budget compared with bookings and actual spend.
     */
    public class BudgetSummaryDTO {
        @AuraEnabled
        public Decimal totalBudget;
        @AuraEnabled
        public Decimal totalBooked;
        @AuraEnabled
        public Decimal totalSpent;
        @AuraEnabled
        public Decimal budgetRemaining;
        @AuraEnabled
        public Decimal budgetUsedPercent;
        @AuraEnabled
        public List<SpendTypeTotalDTO> byType;
        @AuraEnabled
        public List<Trip_Expense__c> expenses;

        /**
         * Empty budget summary.
         */
        public BudgetSummaryDTO() {
            this.totalBudget = 0;
            this.totalBooked = 0;
            this.totalSpent = 0;
            this.budgetRemaining = 0;
            this.budgetUsedPercent = 0;
            this.byType = new List<SpendTypeTotalDTO>();
            this.expenses = new List<Trip_Expense__c>();
        }
    }

    /**
     * Values the quick trip expense logger needs before the first save.
     */
    public class LoggerContextDTO {
        @AuraEnabled
        public List<Trip__c> trips;
        @AuraEnabled
        public List<Expense_Category__c> categories;
        @AuraEnabled
        public List<String> paymentMethods;
        @AuraEnabled
        public List<Deposited_Account__c> accounts;

        /**
         * Empty logger context.
         */
        public LoggerContextDTO() {
            this.accounts = new List<Deposited_Account__c>();
            this.trips = new List<Trip__c>();
            this.categories = new List<Expense_Category__c>();
            this.paymentMethods = new List<String>();
        }
    }

    /**
     * The trip's packing items plus the reusable packing lists that can be added to it.
     */
    public class PackingBoardDTO {
        @AuraEnabled
        public List<Packing_Item__c> items;
        @AuraEnabled
        public List<Packing_List__c> packingLists;

        /**
         * Empty packing board.
         */
        public PackingBoardDTO() {
            this.items = new List<Packing_Item__c>();
            this.packingLists = new List<Packing_List__c>();
        }
    }

    /**
     * @return Upcoming trips and the active trip's day plan when today falls inside a trip.
     */
    @AuraEnabled(cacheable=true)
    public static HomeDTO getHome() {
        try {
            HomeDTO home = new HomeDTO();
            home.upcomingTrips = getUpcomingTrips();
            for (Trip__c trip : home.upcomingTrips) {
                if (trip.Days_Until_Start__c != null && trip.Days_Until_Start__c <= 0) {
                    home.activeOverview = getTripOverview(trip.Id);
                    break;
                }
            }
            return home;
        } catch (AuraHandledException ex) {
            throw ex;
        } catch (Exception ex) {
            throw failure('Unable to load the trip planner.', ex);
        }
    }

    /**
     * @return Trips that have not ended and are not cancelled.
     */
    private static List<Trip__c> getUpcomingTrips() {
        try {
            return TripSelector.selectUpcoming(20);
        } catch (Exception ex) {
            throw failure('Unable to load upcoming trips.', ex);
        }
    }

    /**
     * @param tripId Trip to summarize.
     * @return The trip, today's assigned items, and packing progress.
     */
    @AuraEnabled(cacheable=true)
    public static TripOverviewDTO getTripOverview(Id tripId) {
        if (tripId == null) {
            throw buildAuraException('Trip is required.');
        }
        try {
            List<Trip__c> trips = TripSelector.selectById(tripId);
            if (trips.isEmpty()) {
                throw buildAuraException('Trip was not found.');
            }
            TripOverviewDTO overview = new TripOverviewDTO();
            overview.trip = trips[0];
            overview.packingPacked = integerValue(trips[0].Items_Packed__c);
            overview.packingTotal = TripSelector.selectPacking(tripId).size();

            Date today = Date.today();
            for (Trip_Day__c day : TripSelector.selectDays(tripId)) {
                if (day.Day_Date__c == today) {
                    overview.today = day;
                    break;
                }
            }
            loadTodayTodos(overview, tripId, today);
            if (overview.today == null) {
                return overview;
            }
            Id todayId = overview.today.Id;
            for (Booking__c booking : TripSelector.selectBookings(tripId)) {
                if (booking.Trip_Day__c == todayId) {
                    overview.todayBookings.add(booking);
                }
            }
            for (Place_To_Visit__c place : TripSelector.selectPlaces(tripId)) {
                if (place.Trip_Day__c == todayId) {
                    overview.todayPlaces.add(place);
                }
            }
            for (Media__c media : TripSelector.selectMedia(tripId)) {
                if (media.Trip_Day__c == todayId) {
                    overview.todayMedia.add(media);
                }
            }
            return overview;
        } catch (AuraHandledException ex) {
            throw ex;
        } catch (Exception ex) {
            throw failure('Unable to load this trip.', ex);
        }
    }

    private static void loadTodayTodos(TripOverviewDTO overview, Id tripId, Date today) {
        overview.todayTodos = [
            SELECT Id, Name, Status__c, Due_Date__c, Description__c
            FROM To_Do__c
            WHERE Trip__c = :tripId
                AND (Due_Date__c = :today OR To_Do_Date__c = :today)
                AND Status__c != :ToDoConstants.STATUS_CANCELLED
            WITH USER_MODE
            ORDER BY Status__c ASC, Name ASC
        ];
    }

    /**
     * @param tripId Trip to lay out by day.
     * @return Days, their scheduled records, and anything still unscheduled.
     */
    @AuraEnabled(cacheable=true)
    public static ItineraryDTO getItinerary(Id tripId) {
        if (tripId == null) {
            throw buildAuraException('Trip is required.');
        }
        try {
            ItineraryDTO itinerary = new ItineraryDTO();
            List<Trip__c> trips = TripSelector.selectById(tripId);
            itinerary.trip = trips.isEmpty() ? null : trips[0];
            Map<Id, DayPlanDTO> daysById = new Map<Id, DayPlanDTO>();
            for (Trip_Day__c day : TripSelector.selectDays(tripId)) {
                DayPlanDTO plan = new DayPlanDTO(day);
                itinerary.days.add(plan);
                daysById.put(day.Id, plan);
            }
            for (Booking__c booking : TripSelector.selectBookings(tripId)) {
                if (booking.Trip_Day__c != null && daysById.containsKey(booking.Trip_Day__c)) {
                    daysById.get(booking.Trip_Day__c).bookings.add(booking);
                } else {
                    itinerary.unscheduledBookings.add(booking);
                }
            }
            for (Place_To_Visit__c place : TripSelector.selectPlaces(tripId)) {
                if (place.Trip_Day__c != null && daysById.containsKey(place.Trip_Day__c)) {
                    daysById.get(place.Trip_Day__c).places.add(place);
                } else {
                    itinerary.unscheduledPlaces.add(place);
                }
            }
            for (Media__c media : TripSelector.selectMedia(tripId)) {
                if (media.Trip_Day__c != null && daysById.containsKey(media.Trip_Day__c)) {
                    daysById.get(media.Trip_Day__c).media.add(media);
                } else {
                    itinerary.unscheduledMedia.add(media);
                }
            }
            return itinerary;
        } catch (Exception ex) {
            throw failure('Unable to load the itinerary.', ex);
        }
    }

    /**
     * Assigns a booking, place, or media record to a trip day, or clears the day when tripDayId is null.
     *
     * @param recordId Booking, place, or media Id.
     * @param objectApiName Booking__c, Place_To_Visit__c, or Media__c.
     * @param tripDayId Day to assign, or null to unschedule.
     */
    @AuraEnabled
    public static void assignToDay(Id recordId, String objectApiName, Id tripDayId) {
        if (recordId == null || String.isBlank(objectApiName) || !ASSIGNABLE_OBJECTS.contains(objectApiName)) {
            throw buildAuraException('Choose a booking, place, or media to schedule.');
        }
        try {
            String soql = 'SELECT Id, Trip__c FROM ' + objectApiName + ' WHERE Id = :recordId';
            List<SObject> rows = Database.queryWithBinds(
                soql,
                new Map<String, Object>{ 'recordId' => recordId },
                AccessLevel.USER_MODE
            );
            if (rows.isEmpty()) {
                throw buildAuraException('That record was not found.');
            }
            Id parentTripId = (Id) rows[0].get('Trip__c');
            if (tripDayId != null) {
                List<Trip_Day__c> days = [
                    SELECT Id, Trip__c
                    FROM Trip_Day__c
                    WHERE Id = :tripDayId
                    WITH USER_MODE
                    LIMIT 1
                ];
                if (days.isEmpty() || days[0].Trip__c != parentTripId) {
                    throw buildAuraException('That day belongs to a different trip.');
                }
            }
            SObject updateRow = (SObject) Type.forName(objectApiName).newInstance();
            updateRow.put('Id', recordId);
            updateRow.put('Trip_Day__c', tripDayId);
            Database.update(updateRow, AccessLevel.USER_MODE);
        } catch (AuraHandledException ex) {
            throw ex;
        } catch (Exception ex) {
            throw failure('Unable to schedule that item.', ex);
        }
    }

    /**
     * @param tripId Trip to total.
     * @return Budget, booked cost, spend, and a row per spend type.
     */
    @AuraEnabled(cacheable=true)
    public static BudgetSummaryDTO getBudgetSummary(Id tripId) {
        if (tripId == null) {
            throw buildAuraException('Trip is required.');
        }
        try {
            List<Trip__c> trips = TripSelector.selectById(tripId);
            if (trips.isEmpty()) {
                throw buildAuraException('Trip was not found.');
            }
            Trip__c trip = trips[0];
            Map<String, Decimal> booked = TripExpenseSelector.selectBookedByType(tripId);
            Map<String, Decimal> spent = TripExpenseSelector.selectSpentByType(tripId);
            BudgetSummaryDTO summary = new BudgetSummaryDTO();
            summary.totalBudget = trip.Total_Budget__c == null ? 0 : trip.Total_Budget__c;
            summary.totalBooked = trip.Booked_Cost__c == null ? 0 : trip.Booked_Cost__c;
            summary.totalSpent = trip.Total_Spent__c == null ? 0 : trip.Total_Spent__c;
            summary.budgetRemaining = trip.Budget_Remaining__c == null ? 0 : trip.Budget_Remaining__c;
            summary.budgetUsedPercent = trip.Budget_Used_Percent__c == null ? 0 : trip.Budget_Used_Percent__c;
            List<Trip_Spend_Type__c> spendTypes = [
                SELECT Name, Budget_Amount__c
                FROM Trip_Spend_Type__c
                WHERE Trip__c = :tripId
                WITH USER_MODE
                ORDER BY Sort_Order__c ASC NULLS LAST, Name ASC
            ];
            Set<String> listed = new Set<String>();
            for (Trip_Spend_Type__c spendType : spendTypes) {
                listed.add(spendType.Name);
                summary.byType.add(
                    new SpendTypeTotalDTO(
                        spendType.Name,
                        spendType.Budget_Amount__c,
                        booked.get(spendType.Name),
                        spent.get(spendType.Name)
                    )
                );
            }
            for (String typeName : booked.keySet()) {
                if (typeName != null && !listed.contains(typeName)) {
                    summary.byType.add(new SpendTypeTotalDTO(typeName, 0, booked.get(typeName), spent.get(typeName)));
                }
            }
            for (String typeName : spent.keySet()) {
                if (typeName != null && !listed.contains(typeName) && !booked.containsKey(typeName)) {
                    summary.byType.add(new SpendTypeTotalDTO(typeName, 0, 0, spent.get(typeName)));
                }
            }
            summary.expenses = [
                SELECT Id, Name, Expense_Date__c, Amount__c, Merchant__c, Trip_Spend_Type__r.Name
                FROM Trip_Expense__c
                WHERE Trip__c = :tripId
                WITH USER_MODE
                ORDER BY Expense_Date__c DESC, CreatedDate DESC
                LIMIT 20
            ];
            return summary;
        } catch (AuraHandledException ex) {
            throw ex;
        } catch (Exception ex) {
            throw failure('Unable to load the trip budget.', ex);
        }
    }

    /**
     * @param tripId Parent trip.
     * @return Spend types for that trip, in display order.
     */
    @AuraEnabled
    public static List<Trip_Spend_Type__c> getSpendTypes(Id tripId) {
        if (tripId == null) {
            throw buildAuraException('Trip is required.');
        }
        try {
            return [
                SELECT Id, Name, Sort_Order__c, Budget_Amount__c
                FROM Trip_Spend_Type__c
                WHERE Trip__c = :tripId
                WITH USER_MODE
                ORDER BY Sort_Order__c ASC NULLS LAST, Name ASC
            ];
        } catch (Exception ex) {
            throw failure('Unable to load spend types.', ex);
        }
    }

    /**
     * Adds a spend type that belongs only to this trip.
     *
     * @param tripId Parent trip.
     * @param typeName Name such as Visas or SIM card.
     * @return New or existing spend type Id.
     */
    @AuraEnabled
    public static Id createSpendType(Id tripId, String typeName, Decimal budgetAmount) {
        if (tripId == null || String.isBlank(typeName)) {
            throw buildAuraException('Enter a spend type name.');
        }
        if (budgetAmount != null && budgetAmount < 0) {
            throw buildAuraException('Budget cannot be negative.');
        }
        try {
            Id typeId = TripSpendTypeService.ensureOne(tripId, typeName);
            if (budgetAmount != null) {
                Database.update(
                    new Trip_Spend_Type__c(Id = typeId, Budget_Amount__c = budgetAmount),
                    AccessLevel.USER_MODE
                );
            }
            return typeId;
        } catch (Exception ex) {
            throw failure('Unable to add that spend type.', ex);
        }
    }

    /**
     * @param tripId Parent trip.
     * @return To-dos for the trip, open items first.
     */
    @AuraEnabled(cacheable=true)
    public static List<To_Do__c> getToDos(Id tripId) {
        if (tripId == null) {
            throw buildAuraException('Trip is required.');
        }
        try {
            return [
                SELECT Id, Name, Status__c, Due_Date__c, Description__c, Is_Priority__c
                FROM To_Do__c
                WHERE Trip__c = :tripId AND Status__c != :ToDoConstants.STATUS_CANCELLED
                WITH USER_MODE
                ORDER BY Completed_Date__c ASC NULLS FIRST, Due_Date__c ASC NULLS LAST, Name ASC
            ];
        } catch (Exception ex) {
            throw failure('Unable to load to-dos.', ex);
        }
    }

    /**
     * Adds a Travel to-do linked to this trip, so it also appears in the main to-do list.
     *
     * @param tripId Parent trip.
     * @param toDoName What needs doing.
     * @param dueDate Optional due date.
     * @return New to-do Id.
     */
    @AuraEnabled
    public static Id addToDo(Id tripId, String toDoName, Date dueDate) {
        if (tripId == null || String.isBlank(toDoName)) {
            throw buildAuraException('Enter a to-do name.');
        }
        try {
            Date anchor = dueDate;
            if (anchor == null) {
                List<Trip__c> trips = TripSelector.selectById(tripId);
                anchor = trips.isEmpty() ? null : trips[0].Start_Date__c;
            }
            To_Do__c item = new To_Do__c(
                Trip__c = tripId,
                Name = toDoName.trim(),
                Type__c = ToDoConstants.TYPE_TRAVEL,
                Source__c = ToDoConstants.SOURCE_MANUAL,
                Status__c = ToDoConstants.STATUS_NEW,
                Due_Date__c = dueDate,
                Priority_Start_Date__c = travelPriorityStart(anchor, Date.today())
            );
            Database.insert(item, AccessLevel.USER_MODE);
            return item.Id;
        } catch (Exception ex) {
            throw failure('Unable to add that to-do.', ex);
        }
    }

    /**
     * Travel to-dos join the priority list a few days before they are due, never before today.
     *
     * @param anchor Due date, or the trip start when there is no due date.
     * @param today Current day.
     * @return Priority start date.
     */
    @TestVisible
    private static Date travelPriorityStart(Date anchor, Date today) {
        if (anchor == null) {
            return today;
        }
        Date start = anchor.addDays(-3);
        return start < today ? today : start;
    }

    /**
     * Marks a trip to-do done, or reopens it as Prioritized or In Progress when it was before, otherwise New.
     *
     * @param toDoId To-do to update.
     * @param status Open or Done.
     */
    @AuraEnabled
    public static void setToDoStatus(Id toDoId, String status) {
        if (toDoId == null) {
            throw buildAuraException('Choose a to-do.');
        }
        try {
            Boolean done = status == 'Done';
            String reopenStatus = ToDoConstants.STATUS_NEW;
            if (!done) {
                To_Do__c current = [
                    SELECT Is_Priority__c, Progress_Count__c FROM To_Do__c WHERE Id = :toDoId WITH USER_MODE
                ];
                if (current.Is_Priority__c == true) {
                    reopenStatus = ToDoConstants.STATUS_PRIORITIZED;
                } else if (current.Progress_Count__c != null && current.Progress_Count__c > 0) {
                    reopenStatus = ToDoConstants.STATUS_IN_PROGRESS;
                }
            }
            Database.update(
                new To_Do__c(
                    Id = toDoId,
                    Status__c = done ? ToDoConstants.STATUS_COMPLETED : reopenStatus,
                    Completed_Date__c = done ? Date.today() : null
                ),
                AccessLevel.USER_MODE
            );
        } catch (Exception ex) {
            throw failure('Unable to update that to-do.', ex);
        }
    }

    /**
     * Puts a planned trip on the calendar. Day 1 becomes the start date and every planned day keeps its bookings,
     * places, and media. Without an end date the trip keeps its planned length. A trip that is still an Idea moves
     * to Planning.
     *
     * @param tripId Trip to date.
     * @param startDate First day of the trip.
     * @param endDate Optional last day. Blank keeps the planned number of days.
     */
    @AuraEnabled
    public static void setTripDates(Id tripId, Date startDate, Date endDate) {
        if (tripId == null) {
            throw buildAuraException('Trip is required.');
        }
        if (startDate == null) {
            throw buildAuraException('Choose a start date.');
        }
        if (endDate != null && endDate < startDate) {
            throw buildAuraException('End date must be on or after the start date.');
        }
        try {
            Trip__c current = [SELECT Id, Status__c FROM Trip__c WHERE Id = :tripId WITH USER_MODE];
            Trip__c updated = new Trip__c(Id = tripId, Start_Date__c = startDate, End_Date__c = endDate);
            if (current.Status__c == 'Idea') {
                updated.Status__c = 'Planning';
            }
            Database.update(updated, AccessLevel.USER_MODE);
        } catch (Exception ex) {
            throw failure('Unable to set the trip dates.', ex);
        }
    }

    /**
     * @param tripId Parent trip.
     * @return Days for that trip, in day order.
     */
    @AuraEnabled(cacheable=true)
    public static List<Trip_Day__c> getTripDays(Id tripId) {
        if (tripId == null) {
            throw buildAuraException('Trip is required.');
        }
        try {
            return TripSelector.selectDays(tripId);
        } catch (Exception ex) {
            throw failure('Unable to load trip days.', ex);
        }
    }

    /**
     * @param tripId Parent trip.
     * @return Bookings for the trip.
     */
    @AuraEnabled(cacheable=true)
    public static List<Booking__c> getBookings(Id tripId) {
        if (tripId == null) {
            throw buildAuraException('Trip is required.');
        }
        try {
            return TripSelector.selectBookings(tripId);
        } catch (Exception ex) {
            throw failure('Unable to load bookings.', ex);
        }
    }

    /**
     * @param tripId Parent trip.
     * @return Places for the trip.
     */
    @AuraEnabled(cacheable=true)
    public static List<Place_To_Visit__c> getPlaces(Id tripId) {
        if (tripId == null) {
            throw buildAuraException('Trip is required.');
        }
        try {
            return TripSelector.selectPlaces(tripId);
        } catch (Exception ex) {
            throw failure('Unable to load places.', ex);
        }
    }

    /**
     * @param tripId Parent trip.
     * @return Media for the trip.
     */
    @AuraEnabled(cacheable=true)
    public static List<Media__c> getMedia(Id tripId) {
        if (tripId == null) {
            throw buildAuraException('Trip is required.');
        }
        try {
            return TripSelector.selectMedia(tripId);
        } catch (Exception ex) {
            throw failure('Unable to load media.', ex);
        }
    }

    /**
     * @param tripId Parent trip.
     * @return Packing items and the packing lists that can be added.
     */
    @AuraEnabled(cacheable=true)
    public static PackingBoardDTO getPackingBoard(Id tripId) {
        if (tripId == null) {
            throw buildAuraException('Trip is required.');
        }
        try {
            PackingBoardDTO board = new PackingBoardDTO();
            board.items = TripSelector.selectPacking(tripId);
            board.packingLists = TripSelector.selectPackingLists(50);
            return board;
        } catch (Exception ex) {
            throw failure('Unable to load the packing list.', ex);
        }
    }

    /**
     * @return Trips, categories, and picklists for the quick expense logger.
     */
    @AuraEnabled(cacheable=true)
    public static LoggerContextDTO getLoggerContext() {
        try {
            LoggerContextDTO context = new LoggerContextDTO();
            context.trips = TripSelector.selectTripsForLogging(50);
            context.categories = ExpenseCategorySelector.selectActiveCategories();
            context.paymentMethods = activePicklistValues(Trip_Expense__c.Payment_Method__c);
            context.accounts = [
                SELECT Id, Name, Account_Type__c
                FROM Deposited_Account__c
                WHERE Active__c = TRUE
                WITH USER_MODE
                ORDER BY Name
                LIMIT 50
            ];
            return context;
        } catch (Exception ex) {
            throw failure('Unable to load the expense logger.', ex);
        }
    }

    /**
     * Logs a trip expense. The trip expense trigger mirrors it into this month's expenses.
     *
     * @param tripId Trip the spend belongs to.
     * @param amount Amount spent. Must be greater than zero.
     * @param expenseDate Date of the spend. Defaults to today.
     * @param spendType Budget bucket.
     * @param merchant Who was paid.
     * @param paymentMethod How it was paid.
     * @param notes Optional note.
     * @param categoryId Monthly category. Blank uses Travel.
     * @param bookingId Optional booking this payment is for.
     * @param paidFromAccountId Optional account the money came from.
     * @return New trip expense Id.
     */
    @AuraEnabled
    public static Id logTripExpense(
        Id tripId,
        Decimal amount,
        Date expenseDate,
        String spendType,
        String merchant,
        String paymentMethod,
        String notes,
        Id categoryId,
        Id bookingId,
        Id paidFromAccountId
    ) {
        if (tripId == null) {
            throw buildAuraException('Choose a trip.');
        }
        if (amount == null || amount <= 0) {
            throw buildAuraException('Enter an amount greater than zero.');
        }
        if (String.isBlank(spendType)) {
            throw buildAuraException('Choose a spend type.');
        }
        try {
            if (bookingId != null) {
                List<Booking__c> bookings = [SELECT Trip__c FROM Booking__c WHERE Id = :bookingId WITH USER_MODE LIMIT 1];
                if (bookings.isEmpty() || bookings[0].Trip__c != tripId) {
                    throw buildAuraException('That booking belongs to a different trip.');
                }
            }
            String typeName = spendType.trim();
            Trip_Expense__c expense = new Trip_Expense__c(
                Trip__c = tripId,
                Amount__c = amount,
                Expense_Date__c = expenseDate == null ? Date.today() : expenseDate,
                Spend_Type__c = TripSpendTypeService.picklistValue(typeName),
                Trip_Spend_Type__c = TripSpendTypeService.ensureOne(tripId, typeName),
                Merchant__c = String.isBlank(merchant) ? null : merchant.trim(),
                Payment_Method__c = String.isBlank(paymentMethod) ? null : paymentMethod,
                Notes__c = String.isBlank(notes) ? null : notes.trim(),
                Expense_Category__c = categoryId,
                Booking__c = bookingId,
                Paid_From_Account__c = paidFromAccountId
            );
            Database.insert(expense, AccessLevel.USER_MODE);
            return expense.Id;
        } catch (AuraHandledException ex) {
            throw ex;
        } catch (Exception ex) {
            throw failure('Unable to log that expense.', ex);
        }
    }

    /**
     * Creates a booking on a trip. The day is optional.
     *
     * @param tripId Parent trip.
     * @param bookingName Booking name.
     * @param bookingType Flight, Hotel, Train, Car Rental, Tour, or Restaurant.
     * @param confirmationNumber Optional confirmation code.
     * @param cost Optional cost.
     * @param fromLocation Optional origin.
     * @param toLocation Optional destination.
     * @param tripDayId Optional trip day.
     * @return New booking Id.
     */
    @AuraEnabled
    public static Id createBooking(
        Id tripId,
        String bookingName,
        String bookingType,
        String confirmationNumber,
        Decimal cost,
        String fromLocation,
        String toLocation,
        Id tripDayId,
        String spendTypeName
    ) {
        if (tripId == null || String.isBlank(bookingName)) {
            throw buildAuraException('Enter a booking name.');
        }
        try {
            Booking__c booking = new Booking__c(
                Trip__c = tripId,
                Name = bookingName.trim(),
                Booking_Type__c = String.isBlank(bookingType) ? 'Flight' : bookingType,
                Confirmation_Number__c = blankToNull(confirmationNumber),
                Cost__c = cost,
                From_Location__c = blankToNull(fromLocation),
                To_Location__c = blankToNull(toLocation),
                Trip_Day__c = tripDayId
            );
            if (String.isNotBlank(spendTypeName)) {
                booking.Trip_Spend_Type__c = TripSpendTypeService.ensureOne(tripId, spendTypeName);
                booking.Spend_Type__c = TripSpendTypeService.picklistValue(spendTypeName);
            }
            Database.insert(booking, AccessLevel.USER_MODE);
            return booking.Id;
        } catch (Exception ex) {
            throw failure('Unable to add that booking.', ex);
        }
    }

    /**
     * Creates a place on a trip. The day is optional.
     *
     * @param tripId Parent trip.
     * @param placeName Place name.
     * @param priority Must See, Nice to Have, or If Time.
     * @param category Place category.
     * @param tripDayId Optional trip day.
     * @return New place Id.
     */
    @AuraEnabled
    public static Id createPlace(Id tripId, String placeName, String priority, String category, Id tripDayId) {
        if (tripId == null || String.isBlank(placeName)) {
            throw buildAuraException('Enter a place name.');
        }
        try {
            Place_To_Visit__c place = new Place_To_Visit__c(
                Trip__c = tripId,
                Name = placeName.trim(),
                Priority__c = String.isBlank(priority) ? 'Must See' : priority,
                Category__c = String.isBlank(category) ? 'Sight' : category,
                Status__c = 'Wishlist',
                Trip_Day__c = tripDayId
            );
            Database.insert(place, AccessLevel.USER_MODE);
            return place.Id;
        } catch (Exception ex) {
            throw failure('Unable to add that place.', ex);
        }
    }

    /**
     * Creates a media record on a trip. The day is optional.
     *
     * @param tripId Parent trip.
     * @param mediaName Media name.
     * @param format Short, video, photo, timelapse, or drone.
     * @param platform Optional platform.
     * @param hook Optional opening idea.
     * @param tripDayId Optional trip day.
     * @return New media Id.
     */
    @AuraEnabled
    public static Id createMedia(
        Id tripId,
        String mediaName,
        String format,
        String platform,
        String hook,
        Id tripDayId
    ) {
        if (tripId == null || String.isBlank(mediaName)) {
            throw buildAuraException('Enter a media name.');
        }
        try {
            Media__c media = new Media__c(
                Trip__c = tripId,
                Name = mediaName.trim(),
                Format__c = String.isBlank(format) ? 'Short/Reel' : format,
                Platform__c = blankToNull(platform),
                Hook__c = blankToNull(hook),
                Status__c = 'Idea',
                Trip_Day__c = tripDayId
            );
            Database.insert(media, AccessLevel.USER_MODE);
            return media.Id;
        } catch (Exception ex) {
            throw failure('Unable to add that media.', ex);
        }
    }

    /**
     * @param mediaId Media to update.
     * @param status New status value.
     */
    @AuraEnabled
    public static void updateMediaStatus(Id mediaId, String status) {
        if (mediaId == null || String.isBlank(status)) {
            throw buildAuraException('Choose a media and a status.');
        }
        try {
            Database.update(new Media__c(Id = mediaId, Status__c = status), AccessLevel.USER_MODE);
        } catch (Exception ex) {
            throw failure('Unable to update that media.', ex);
        }
    }

    /**
     * @param placeId Place to update.
     * @param status New status.
     * @param rating Optional rating from 1 to 5.
     */
    @AuraEnabled
    public static void updatePlaceStatus(Id placeId, String status, Decimal rating) {
        if (placeId == null || String.isBlank(status)) {
            throw buildAuraException('Choose a place and a status.');
        }
        try {
            Place_To_Visit__c place = new Place_To_Visit__c(Id = placeId, Status__c = status);
            if (rating != null) {
                place.Rating__c = rating;
            }
            Database.update(place, AccessLevel.USER_MODE);
        } catch (Exception ex) {
            throw failure('Unable to update that place.', ex);
        }
    }

    /**
     * Adds the items of one or more packing lists to a trip, unpacked. Items whose name is already on the trip are
     * skipped, so adding overlapping lists never creates duplicates.
     *
     * @param packingListIds Packing lists to add.
     * @param tripId Trip to add them to.
     * @return How many items were added.
     */
    @AuraEnabled
    public static Integer addPackingLists(List<Id> packingListIds, Id tripId) {
        if (tripId == null) {
            throw buildAuraException('Trip is required.');
        }
        Set<Id> listIds = new Set<Id>();
        if (packingListIds != null) {
            listIds.addAll(packingListIds);
            listIds.remove(null);
        }
        if (listIds.isEmpty()) {
            throw buildAuraException('Choose at least one packing list.');
        }
        try {
            Set<String> existingNames = new Set<String>();
            for (Packing_Item__c item : TripSelector.selectPacking(tripId)) {
                existingNames.add(item.Name == null ? '' : item.Name.trim().toLowerCase());
            }
            List<Packing_Item__c> copies = new List<Packing_Item__c>();
            for (Packing_List_Item__c item : TripSelector.selectPackingListItems(listIds)) {
                String key = item.Name == null ? '' : item.Name.trim().toLowerCase();
                if (existingNames.contains(key)) {
                    continue;
                }
                copies.add(
                    new Packing_Item__c(
                        Trip__c = tripId,
                        Name = item.Name.trim(),
                        Category__c = String.isBlank(item.Category__c) ? 'Misc' : item.Category__c,
                        Quantity__c = item.Quantity__c == null || item.Quantity__c <= 0 ? 1 : item.Quantity__c,
                        Sort_Order__c = item.Sort_Order__c,
                        Is_Packed__c = false
                    )
                );
                existingNames.add(key);
            }
            if (!copies.isEmpty()) {
                Database.insert(copies, AccessLevel.USER_MODE);
            }
            return copies.size();
        } catch (Exception ex) {
            throw failure('Unable to add the packing list.', ex);
        }
    }

    /**
     * @param tripId Parent trip.
     * @param itemName Item to pack.
     * @param category Packing category.
     * @param quantity How many. Defaults to 1.
     * @return New packing item Id.
     */
    @AuraEnabled
    public static Id addPackingItem(Id tripId, String itemName, String category, Decimal quantity) {
        if (tripId == null || String.isBlank(itemName)) {
            throw buildAuraException('Enter an item name.');
        }
        try {
            Packing_Item__c item = new Packing_Item__c(
                Trip__c = tripId,
                Name = itemName.trim(),
                Category__c = String.isBlank(category) ? 'Misc' : category,
                Quantity__c = quantity == null || quantity <= 0 ? 1 : quantity,
                Is_Packed__c = false
            );
            Database.insert(item, AccessLevel.USER_MODE);
            return item.Id;
        } catch (Exception ex) {
            throw failure('Unable to add that item.', ex);
        }
    }

    /**
     * @param itemId Packing item to check or uncheck.
     * @param packed Whether it is packed.
     */
    @AuraEnabled
    public static void setPacked(Id itemId, Boolean packed) {
        if (itemId == null) {
            throw buildAuraException('Choose a packing item.');
        }
        try {
            Database.update(
                new Packing_Item__c(Id = itemId, Is_Packed__c = packed == true),
                AccessLevel.USER_MODE
            );
        } catch (Exception ex) {
            throw failure('Unable to update that item.', ex);
        }
    }

    private static String blankToNull(String value) {
        return String.isBlank(value) ? null : value.trim();
    }

    private static Integer integerValue(Decimal value) {
        return value == null ? 0 : value.intValue();
    }

    private static List<String> activePicklistValues(Schema.SObjectField field) {
        List<String> values = new List<String>();
        for (Schema.PicklistEntry entry : field.getDescribe().getPicklistValues()) {
            if (entry.isActive()) {
                values.add(entry.getValue());
            }
        }
        return values;
    }

    private static AuraHandledException failure(String fallback, Exception ex) {
        if (ex instanceof AuraHandledException) {
            return (AuraHandledException) ex;
        }
        if (ex instanceof DmlException && ((DmlException) ex).getNumDml() > 0) {
            return buildAuraException(((DmlException) ex).getDmlMessage(0));
        }
        return buildAuraException(fallback);
    }

    private static AuraHandledException buildAuraException(String message) {
        AuraHandledException ex = new AuraHandledException(message);
        ex.setMessage(message);
        return ex;
    }
}