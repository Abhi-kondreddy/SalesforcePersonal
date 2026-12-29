// Sample data for the walkthrough. Every record name starts with "Sample · ".
// Remove it all with scripts/apex/remove-sample-data.apex.
Date today = Date.today();
String tag = 'Sample · ';

// Money: income and recurring bills (auto-log off so nothing is created after cleanup).
Expense_Category__c billsCategory = [SELECT Id FROM Expense_Category__c WHERE Name = 'Bill payments' LIMIT 1];
Deposited_Account__c salaryAccount = new Deposited_Account__c(Name = tag + 'HDFC Salary', Account_Type__c = 'Salary', Bank__c = 'HDFC Bank', Last_4_Digits__c = '4821');
Deposited_Account__c savingsAccount = new Deposited_Account__c(Name = tag + 'ICICI Savings', Account_Type__c = 'Savings', Bank__c = 'ICICI Bank', Last_4_Digits__c = '1093');
Deposited_Account__c brokerAccount = new Deposited_Account__c(Name = tag + 'Zerodha', Account_Type__c = 'Investment', Bank__c = 'Zerodha');
insert new List<Deposited_Account__c>{ salaryAccount, savingsAccount, brokerAccount };
insert new List<Income__c>{
    new Income__c(Name = tag + 'Salary', Amount__c = 150000, Income_Date__c = today.toStartOfMonth(), Income_Type__c = 'Salary', Deposited_Account__c = salaryAccount.Id),
    new Income__c(Name = tag + 'Freelance video edit', Amount__c = 18000, Income_Date__c = today.addDays(-6), Income_Type__c = 'Freelance', Deposited_Account__c = savingsAccount.Id),
    new Income__c(Name = tag + 'Salary', Amount__c = 150000, Income_Date__c = today.toStartOfMonth().addMonths(-1), Income_Type__c = 'Salary', Deposited_Account__c = salaryAccount.Id)
};
insert new List<Recurring_Bill__c>{
    new Recurring_Bill__c(Name = tag + 'Internet', Amount__c = 999, Expense_Category__c = billsCategory.Id, Frequency__c = 'Monthly',
        Next_Due_Date__c = today.addDays(2), Payment_Method__c = 'UPI', Merchant__c = 'ACT Fibernet', Paid_From_Account__c = savingsAccount.Id, Auto_Log__c = false, Active__c = true, Remind_Days_Before__c = 3),
    new Recurring_Bill__c(Name = tag + 'Rent', Amount__c = 32000, Expense_Category__c = billsCategory.Id, Frequency__c = 'Monthly',
        Next_Due_Date__c = today.addDays(4), Payment_Method__c = 'Bank Transfer', Merchant__c = 'Landlord', Paid_From_Account__c = salaryAccount.Id, Auto_Log__c = false, Active__c = true, Remind_Days_Before__c = 3),
    new Recurring_Bill__c(Name = tag + 'Bike insurance', Amount__c = 2400, Expense_Category__c = billsCategory.Id, Frequency__c = 'Yearly',
        Next_Due_Date__c = today.addDays(40), Payment_Method__c = 'Credit Card', Merchant__c = 'Acko', Auto_Log__c = false, Active__c = true, Remind_Days_Before__c = 7)
};

// Trips: one finished (for the Recap tab) and one coming up (for reminders and planning).
Trip__c past = new Trip__c(Name = tag + 'Coorg weekend', Destination__c = 'Coorg', Start_Date__c = today.addDays(-20), End_Date__c = today.addDays(-17),
    Status__c = 'Completed', Traveler_Count__c = 2, Total_Budget__c = 25000);
Trip__c next = new Trip__c(Name = tag + 'Kyoto in spring', Destination__c = 'Kyoto', Start_Date__c = today.addDays(7), End_Date__c = today.addDays(13),
    Status__c = 'Booked', Traveler_Count__c = 2, Total_Budget__c = 250000);
insert new List<Trip__c>{ past, next };

insert new List<Trip_Expense__c>{
    new Trip_Expense__c(Trip__c = past.Id, Amount__c = 9000, Expense_Date__c = past.Start_Date__c, Spend_Type__c = 'Stay', Merchant__c = tag + 'Plantation homestay', Payment_Method__c = 'UPI'),
    new Trip_Expense__c(Trip__c = past.Id, Amount__c = 4200, Expense_Date__c = past.Start_Date__c.addDays(1), Spend_Type__c = 'Food', Merchant__c = tag + 'Local restaurants', Payment_Method__c = 'UPI'),
    new Trip_Expense__c(Trip__c = past.Id, Amount__c = 3500, Expense_Date__c = past.Start_Date__c, Spend_Type__c = 'Transport', Merchant__c = tag + 'Fuel and tolls', Payment_Method__c = 'Credit Card'),
    new Trip_Expense__c(Trip__c = past.Id, Amount__c = 2000, Expense_Date__c = past.Start_Date__c.addDays(2), Spend_Type__c = 'Activities', Merchant__c = tag + 'Abbey Falls and rafting', Payment_Method__c = 'Cash')
};
insert new List<Place_To_Visit__c>{
    new Place_To_Visit__c(Trip__c = past.Id, Name = 'Abbey Falls', Priority__c = 'Must See', Status__c = 'Visited', Category__c = 'Nature'),
    new Place_To_Visit__c(Trip__c = past.Id, Name = 'Raja\'s Seat', Priority__c = 'Must See', Status__c = 'Visited', Category__c = 'Sight'),
    new Place_To_Visit__c(Trip__c = past.Id, Name = 'Dubare elephant camp', Priority__c = 'Nice to Have', Status__c = 'Visited', Category__c = 'Nature'),
    new Place_To_Visit__c(Trip__c = past.Id, Name = 'Tadiandamol trek', Priority__c = 'If Time', Status__c = 'Skipped', Category__c = 'Nature'),
    new Place_To_Visit__c(Trip__c = next.Id, Name = 'Fushimi Inari', Priority__c = 'Must See', Status__c = 'Wishlist', Category__c = 'Sight'),
    new Place_To_Visit__c(Trip__c = next.Id, Name = 'Arashiyama bamboo grove', Priority__c = 'Must See', Status__c = 'Wishlist', Category__c = 'Nature'),
    new Place_To_Visit__c(Trip__c = next.Id, Name = 'Nishiki market', Priority__c = 'Nice to Have', Status__c = 'Wishlist', Category__c = 'Food'),
    new Place_To_Visit__c(Trip__c = next.Id, Name = 'Kiyomizu-dera', Priority__c = 'Must See', Status__c = 'Wishlist', Category__c = 'Sight')
};
insert new List<Content_Shot__c>{
    new Content_Shot__c(Trip__c = past.Id, Name = 'Waterfall drone pass', Format__c = 'Drone', Status__c = 'Posted'),
    new Content_Shot__c(Trip__c = past.Id, Name = 'Coffee estate morning reel', Format__c = 'Short/Reel', Status__c = 'Posted'),
    new Content_Shot__c(Trip__c = past.Id, Name = 'Sunset timelapse', Format__c = 'Timelapse', Status__c = 'Edited'),
    new Content_Shot__c(Trip__c = next.Id, Name = 'Torii gate walk-through', Format__c = 'Short/Reel', Status__c = 'Planned'),
    new Content_Shot__c(Trip__c = next.Id, Name = 'Bamboo grove at dawn', Format__c = 'Long Video', Status__c = 'Idea')
};
insert new List<Packing_Item__c>{
    new Packing_Item__c(Trip__c = next.Id, Name = 'Passport', Category__c = 'Documents', Quantity__c = 1, Is_Packed__c = true),
    new Packing_Item__c(Trip__c = next.Id, Name = 'JR pass voucher', Category__c = 'Documents', Quantity__c = 1, Is_Packed__c = false),
    new Packing_Item__c(Trip__c = next.Id, Name = 'Camera and spare batteries', Category__c = 'Electronics', Quantity__c = 1, Is_Packed__c = true),
    new Packing_Item__c(Trip__c = next.Id, Name = 'Universal adapter', Category__c = 'Electronics', Quantity__c = 1, Is_Packed__c = false),
    new Packing_Item__c(Trip__c = next.Id, Name = 'Light jacket', Category__c = 'Clothes', Quantity__c = 1, Is_Packed__c = false)
};
insert new List<To_Do__c>{
    new To_Do__c(Trip__c = past.Id, Name = tag + 'Book homestay', Type__c = 'Travel', Source__c = 'Manual', Status__c = 'Completed', Completed_Date__c = past.Start_Date__c.addDays(-10), Priority_Start_Date__c = past.Start_Date__c.addDays(-14)),
    new To_Do__c(Trip__c = past.Id, Name = tag + 'Service the car', Type__c = 'Travel', Source__c = 'Manual', Status__c = 'Completed', Completed_Date__c = past.Start_Date__c.addDays(-2), Priority_Start_Date__c = past.Start_Date__c.addDays(-5)),
    new To_Do__c(Trip__c = past.Id, Name = tag + 'Buy rain covers', Type__c = 'Travel', Source__c = 'Manual', Status__c = 'Cancelled', Priority_Start_Date__c = past.Start_Date__c.addDays(-5)),
    new To_Do__c(Trip__c = next.Id, Name = tag + 'Get yen from the bank', Type__c = 'Travel', Source__c = 'Manual', Status__c = 'New', Due_Date__c = today.addDays(4), Priority_Start_Date__c = today.addDays(1)),
    new To_Do__c(Trip__c = next.Id, Name = tag + 'Activate international roaming', Type__c = 'Travel', Source__c = 'Manual', Status__c = 'New', Due_Date__c = today.addDays(6), Priority_Start_Date__c = today.addDays(3)),
    new To_Do__c(Trip__c = next.Id, Name = tag + 'Print hotel vouchers', Type__c = 'Travel', Source__c = 'Manual', Status__c = 'New', Due_Date__c = today.addDays(5), Priority_Start_Date__c = today.addDays(2))
};
// Inserting the flight as Paid logs a trip expense automatically; the hotel shows a cancellation warning.
insert new List<Booking__c>{
    new Booking__c(Trip__c = next.Id, Name = tag + 'BLR to KIX flights', Booking_Type__c = 'Flight', Cost__c = 62000, Payment_Status__c = 'Paid',
        Confirmation_Number__c = 'AI-7Q2K', Start_Date_Time__c = Datetime.newInstance(next.Start_Date__c, Time.newInstance(6, 30, 0, 0))),
    new Booking__c(Trip__c = next.Id, Name = tag + 'Gion ryokan', Booking_Type__c = 'Hotel', Cost__c = 48000, Payment_Status__c = 'Unpaid',
        Confirmation_Number__c = 'RK-5521', Cancellation_Deadline__c = today.addDays(2), Start_Date_Time__c = Datetime.newInstance(next.Start_Date__c, Time.newInstance(15, 0, 0, 0))),
    new Booking__c(Trip__c = next.Id, Name = tag + 'Tea ceremony tour', Booking_Type__c = 'Tour', Cost__c = 6000, Payment_Status__c = 'Deposit Paid',
        Confirmation_Number__c = 'TC-118', Start_Date_Time__c = Datetime.newInstance(next.Start_Date__c.addDays(2), Time.newInstance(10, 0, 0, 0)))
};

// Content: ideas spread across the publishing calendar.
insert new List<Content_Idea__c>{
    new Content_Idea__c(Name = tag + 'Coorg in 60 seconds', Format__c = 'Reel', Stage__c = 'Editing', Target_Publish_Date__c = today.addDays(-2), Hook__c = 'Coffee, waterfalls, and fog in one minute'),
    new Content_Idea__c(Name = tag + 'Homestay review', Format__c = 'Short', Stage__c = 'Thumbnail', Target_Publish_Date__c = today.addDays(1), Hook__c = 'Was this Rs 4,500 homestay worth it?'),
    new Content_Idea__c(Name = tag + 'Kyoto packing list', Format__c = 'Carousel', Stage__c = 'Scripting', Target_Publish_Date__c = today.addDays(3), Hook__c = 'Everything I am packing for 7 days in Japan'),
    new Content_Idea__c(Name = tag + 'Japan budget breakdown', Format__c = 'Long Video', Stage__c = 'Research', Target_Publish_Date__c = today.addDays(20), Hook__c = 'What a week in Kyoto really costs'),
    new Content_Idea__c(Name = tag + 'Bike maintenance basics', Format__c = 'Long Video', Stage__c = 'Filming', Hook__c = 'Five checks before every ride'),
    new Content_Idea__c(Name = tag + 'Morning routine', Format__c = 'Short', Stage__c = 'Idea')
};
System.debug('Sample data created.');
