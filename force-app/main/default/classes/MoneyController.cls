/**
 * Powers the Income and Bills card on the Money home page.
 */
public with sharing class MoneyController {
    public class BillRow {
        @AuraEnabled public Id id;
        @AuraEnabled public String name;
        @AuraEnabled public String category;
        @AuraEnabled public Decimal amount;
        @AuraEnabled public Date dueDate;
        @AuraEnabled public String dueLabel;
        @AuraEnabled public Boolean autoLog;
        @AuraEnabled public String paidFrom;
    }

    public class OverviewDTO {
        @AuraEnabled public Decimal incomeThisMonth = 0;
        @AuraEnabled public Decimal spentThisMonth = 0;
        @AuraEnabled public Decimal savedThisMonth = 0;
        @AuraEnabled public Decimal savingsRate;
        @AuraEnabled public Decimal billsDueNext30 = 0;
        @AuraEnabled public List<Income__c> recentIncome = new List<Income__c>();
        @AuraEnabled public List<BillRow> bills = new List<BillRow>();
        @AuraEnabled public List<AccountTotal> incomeByAccount = new List<AccountTotal>();
    }

    public class AccountTotal {
        @AuraEnabled public String account;
        @AuraEnabled public Decimal amount;
    }

    @AuraEnabled(cacheable=true)
    public static OverviewDTO getOverview() {
        try {
            Date today = Date.today();
            Date monthStart = today.toStartOfMonth();
            OverviewDTO dto = new OverviewDTO();
            MoneyMath.Savings savings = MoneyMath.savingsFor(monthStart, monthStart.addMonths(1));
            dto.incomeThisMonth = savings.income;
            dto.spentThisMonth = savings.spent;
            dto.savedThisMonth = savings.saved;
            dto.savingsRate = savings.rate;
            dto.recentIncome = [
                SELECT Id, Name, Amount__c, Income_Date__c, Income_Type__c, Deposited_Account__r.Name
                FROM Income__c
                WITH USER_MODE
                ORDER BY Income_Date__c DESC, CreatedDate DESC
                LIMIT 5
            ];
            Date nextMonthStart = monthStart.addMonths(1);
            for (AggregateResult row : [
                SELECT Deposited_Account__r.Name account, SUM(Amount__c) total
                FROM Income__c
                WHERE Income_Date__c >= :monthStart AND Income_Date__c < :nextMonthStart
                WITH USER_MODE
                GROUP BY Deposited_Account__r.Name
                ORDER BY SUM(Amount__c) DESC
            ]) {
                AccountTotal total = new AccountTotal();
                total.account = row.get('account') == null ? 'No account set' : (String) row.get('account');
                total.amount = (Decimal) row.get('total');
                dto.incomeByAccount.add(total);
            }
            for (Recurring_Bill__c bill : RecurringBillService.selectBills(null)) {
                BillRow row = new BillRow();
                row.id = bill.Id;
                row.name = bill.Name;
                row.category = bill.Expense_Category__r?.Name;
                row.amount = bill.Amount__c;
                row.dueDate = bill.Next_Due_Date__c;
                row.autoLog = bill.Auto_Log__c;
                row.paidFrom = bill.Paid_From_Account__r?.Name;
                Integer days = today.daysBetween(bill.Next_Due_Date__c);
                row.dueLabel = days < 0 ? 'Overdue by ' + (-days) + ' day' + (days == -1 ? '' : 's')
                    : days == 0 ? 'Due today'
                    : 'In ' + days + ' day' + (days == 1 ? '' : 's');
                if (bill.Auto_Log__c) {
                    row.dueLabel += ' · auto';
                }
                if (days <= 30) {
                    dto.billsDueNext30 += bill.Amount__c;
                }
                dto.bills.add(row);
            }
            return dto;
        } catch (Exception ex) {
            throw handled('Unable to load income and bills: ' + ex.getMessage());
        }
    }

    @AuraEnabled
    public static Id markBillPaid(Id billId) {
        try {
            if (billId == null) {
                throw handled('Choose a bill to mark as paid.');
            }
            return RecurringBillService.markPaid(billId, Date.today());
        } catch (AuraHandledException ex) {
            throw ex;
        } catch (Exception ex) {
            throw handled('Unable to mark the bill paid: ' + ex.getMessage());
        }
    }

    private static AuraHandledException handled(String message) {
        AuraHandledException ex = new AuraHandledException(message);
        ex.setMessage(message);
        return ex;
    }
}