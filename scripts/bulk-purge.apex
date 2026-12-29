Integer food = Database.countQuery('SELECT COUNT() FROM Food_Log__c WHERE IsDeleted = true ALL ROWS');
Integer cardio = Database.countQuery('SELECT COUNT() FROM Cardio_Log__c WHERE IsDeleted = true ALL ROWS');
Integer exercise = Database.countQuery('SELECT COUNT() FROM Exercise_Log__c WHERE IsDeleted = true ALL ROWS');
Integer weight = Database.countQuery('SELECT COUNT() FROM Weight_Log__c WHERE IsDeleted = true ALL ROWS');
Integer items = Database.countQuery('SELECT COUNT() FROM Food_Item__c WHERE IsDeleted = true ALL ROWS');
Integer goals = Database.countQuery('SELECT COUNT() FROM Fitness_Goal__c');
Integer milestones = Database.countQuery('SELECT COUNT() FROM Fitness_Milestone__c');
System.debug('LEFT food=' + food + ' cardio=' + cardio + ' exercise=' + exercise + ' weight=' + weight + ' items=' + items + ' goals=' + goals + ' milestones=' + milestones);

Map<String, System.OrgLimit> limits = OrgLimits.getMap();
System.OrgLimit storage = limits.get('DataStorageMB');
System.debug('STORAGE used=' + storage.getValue() + ' max=' + storage.getLimit());

List<SObject> rows = Database.query('SELECT Id FROM Food_Log__c WHERE IsDeleted = true LIMIT 10000 ALL ROWS');
Database.EmptyRecycleBinResult[] emptied = Database.emptyRecycleBin(rows);
Integer ok = 0;
Integer missing = 0;
for (Database.EmptyRecycleBinResult result : emptied) {
    if (result.isSuccess()) {
        ok++;
    } else {
        missing++;
    }
}
System.debug('EMPTIED=' + ok + ' MISSING=' + missing);
