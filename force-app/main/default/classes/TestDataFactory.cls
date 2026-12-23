/**
 * Creates records for Apex tests. Add a method per object as tests need them.
 */
@IsTest
public class TestDataFactory {

    /**
     * Creates cases with the given priority.
     *
     * @param count how many cases to create
     * @param priority Case.Priority value
     * @param doInsert whether to insert the records
     * @return the cases
     */
    public static List<Case> createCases(Integer count, String priority, Boolean doInsert) {
        List<Case> cases = new List<Case>();
        for (Integer i = 0; i < count; i++) {
            cases.add(new Case(Subject = 'SLA test case ' + i, Priority = priority, Status = 'New', Origin = 'Web'));
        }
        if (doInsert) {
            insert cases;
        }
        return cases;
    }

    /**
     * Returns a Case status the org treats as closed, so tests do not hard-code its name.
     *
     * @return the closed status value
     */
    public static String getClosedStatus() {
        return [SELECT MasterLabel FROM CaseStatus WHERE IsClosed = true ORDER BY SortOrder LIMIT 1].MasterLabel;
    }
}
