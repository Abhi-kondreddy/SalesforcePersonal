// Removes everything created by scripts/apex/sample-data.apex.
// Trip expenses are deleted first so their copies in Money are removed too.
String pattern = 'Sample · %';
List<Trip__c> trips = [SELECT Id FROM Trip__c WHERE Name LIKE :pattern];
delete [SELECT Id FROM Trip_Expense__c WHERE Trip__c IN :trips];
delete [SELECT Id FROM To_Do__c WHERE Trip__c IN :trips OR Name LIKE :pattern];
delete trips;
delete [SELECT Id FROM Income__c WHERE Name LIKE :pattern];
List<Recurring_Bill__c> bills = [SELECT Id FROM Recurring_Bill__c WHERE Name LIKE :pattern];
delete [SELECT Id FROM Expense__c WHERE Recurring_Bill__c IN :bills];
delete [SELECT Id FROM To_Do__c WHERE Recurring_Bill__c IN :bills];
delete bills;
delete [SELECT Id FROM Deposited_Account__c WHERE Name LIKE :pattern];
delete [SELECT Id FROM Content_Idea__c WHERE Name LIKE :pattern];
System.debug('Sample data removed.');
