@IsTest
private class CaseSlaRiskControllerTest {

    private static final Datetime CREATED = Datetime.newInstanceGmt(2026, 1, 5, 8, 0, 0);

    private static CaseSlaRiskController.SlaRisk open(String priority) {
        return CaseSlaRiskController.calculate(priority, CREATED, false, null);
    }

    private static CaseSlaRiskController.SlaRisk closedAfter(String priority, Integer secondsAfterCreated) {
        return CaseSlaRiskController.calculate(priority, CREATED, true, CREATED.addSeconds(secondsAfterCreated));
    }

    // ---- open case: time-independent dates the browser uses ----

    @IsTest
    static void deadlineAndAtRiskDateForEachPriority() {
        CaseSlaRiskController.SlaRisk high = open('High');
        CaseSlaRiskController.SlaRisk medium = open('Medium');
        CaseSlaRiskController.SlaRisk low = open('Low');

        Assert.areEqual(CREATED.addHours(4), high.deadline, 'High SLA is 4 hours from CreatedDate');
        Assert.areEqual(CREATED.addHours(3), high.atRiskDate, 'At risk starts at 75% of the 4 hour SLA');
        Assert.areEqual(CREATED.addHours(24), medium.deadline, 'Medium SLA is 24 hours from CreatedDate');
        Assert.areEqual(CREATED.addHours(18), medium.atRiskDate, 'At risk starts at 75% of the 24 hour SLA');
        Assert.areEqual(CREATED.addHours(72), low.deadline, 'Low SLA is 72 hours from CreatedDate');
        Assert.areEqual(CREATED.addHours(54), low.atRiskDate, 'At risk starts at 75% of the 72 hour SLA');
        Assert.areEqual(4, high.slaHours);
        Assert.areEqual(24, medium.slaHours);
        Assert.areEqual(72, low.slaHours);
        Assert.areEqual(CREATED, high.createdDate);
    }

    @IsTest
    static void openCaseHasNoStatusOrPercentFromApex() {
        CaseSlaRiskController.SlaRisk r = open('High');

        Assert.isTrue(r.hasSla);
        Assert.isFalse(r.isClosed);
        Assert.isNull(r.status, 'The live status of an open case depends on the clock, so the browser works it out');
        Assert.isNull(r.percentElapsed, 'Percent elapsed of an open case depends on the clock');
    }

    @IsTest
    static void priorityMatchIgnoresCase() {
        Assert.areEqual(4, open('HIGH').slaHours);
    }

    // ---- closed case: Met / Breached (ClosedDate vs deadline) ----

    @IsTest
    static void closedBeforeDeadlineIsMet() {
        CaseSlaRiskController.SlaRisk r = closedAfter('High', 14399);

        Assert.areEqual('MET', r.status, 'A case closed before its SLA deadline must be Met, never On track');
        Assert.isTrue(r.isClosed);
    }

    @IsTest
    static void closedExactlyAtDeadlineIsBreached() {
        CaseSlaRiskController.SlaRisk r = closedAfter('High', 14400);

        Assert.areEqual('BREACHED', r.status, 'Reaching 100% of the SLA time is a breach, same as for an open case');
    }

    @IsTest
    static void closedAfterDeadlineIsBreached() {
        CaseSlaRiskController.SlaRisk r = closedAfter('High', 14400 * 3);

        Assert.areEqual('BREACHED', r.status, 'A case closed after its SLA deadline must be Breached, never On track');
    }

    @IsTest
    static void closedStatusFollowsPriorityDeadline() {
        Integer fiveHours = 5 * 3600;

        Assert.areEqual('BREACHED', closedAfter('High', fiveHours).status, 'High: 5h is past the 4h deadline');
        Assert.areEqual('MET', closedAfter('Medium', fiveHours).status, 'Medium: 5h is inside the 24h deadline');
        Assert.areEqual('MET', closedAfter('Low', fiveHours).status, 'Low: 5h is inside the 72h deadline');
    }

    @IsTest
    static void closedCaseIsNeverOnTrackOrAtRisk() {
        // 80% of the SLA time used: an OPEN case would be At risk, a closed case is Met.
        CaseSlaRiskController.SlaRisk r = closedAfter('High', 11520);

        Assert.areEqual('MET', r.status, 'A closed case is Met or Breached, never On track or At risk');
    }

    // ---- closed case: percentElapsed is measured to ClosedDate ----

    @IsTest
    static void percentElapsedOfClosedCaseStopsAtClosedDate() {
        CaseSlaRiskController.SlaRisk met = closedAfter('High', 7200);
        CaseSlaRiskController.SlaRisk breached = closedAfter('High', 14400 + 90 * 60);

        Assert.areEqual(50, met.percentElapsed, 'Closed 2h into a 4h SLA: percentElapsed is measured to ClosedDate');
        Assert.areEqual(137, breached.percentElapsed, 'Closed 5.5h into a 4h SLA is 137.5%, rounded down');
    }

    @IsTest
    static void percentElapsedOfClosedCaseDoesNotGrowWithTime() {
        // CREATED is in the past, so "now" is far beyond the SLA. The value must still be the ClosedDate one.
        CaseSlaRiskController.SlaRisk r = closedAfter('Medium', 6 * 3600);

        Assert.areEqual(25, r.percentElapsed, 'Closed 6h into a 24h SLA must stay 25%, not use the current time');
    }

    // ---- missing data ----

    @IsTest
    static void closedCaseWithoutClosedDateHasNoOutcome() {
        CaseSlaRiskController.SlaRisk r = CaseSlaRiskController.calculate('High', CREATED, true, null);

        Assert.isTrue(r.hasSla);
        Assert.isNull(r.status, 'Without a ClosedDate the SLA outcome cannot be judged');
        Assert.isNull(r.percentElapsed);
    }

    @IsTest
    static void noSlaWhenPriorityBlank() {
        CaseSlaRiskController.SlaRisk r = open(null);

        Assert.isFalse(r.hasSla);
        Assert.isNull(r.status);
        Assert.isNull(r.deadline);
    }

    @IsTest
    static void noSlaWhenPriorityUnknown() {
        CaseSlaRiskController.SlaRisk r = open('Critical');

        Assert.isFalse(r.hasSla);
        Assert.isNull(r.deadline);
    }

    @IsTest
    static void closedCaseWithoutSlaHasNoStatus() {
        CaseSlaRiskController.SlaRisk r = CaseSlaRiskController.calculate(null, CREATED, true, CREATED.addHours(1));

        Assert.isFalse(r.hasSla);
        Assert.isNull(r.status, 'No SLA means no Met/Breached outcome, and never On track for a closed case');
    }

    @IsTest
    static void noSlaWhenCreatedDateMissing() {
        CaseSlaRiskController.SlaRisk r = CaseSlaRiskController.calculate('High', null, false, null);

        Assert.isFalse(r.hasSla);
    }

    // ---- getSlaRisk: query path ----

    @IsTest
    static void getSlaRiskReturnsDatesForOpenCase() {
        Case c = TestDataFactory.createCases(1, 'Low', true)[0];

        Test.startTest();
        CaseSlaRiskController.SlaRisk r = CaseSlaRiskController.getSlaRisk(c.Id);
        Test.stopTest();

        Case saved = [SELECT CreatedDate FROM Case WHERE Id = :c.Id];
        Assert.isFalse(r.isClosed);
        Assert.isNull(r.status);
        Assert.areEqual(72, r.slaHours);
        Assert.areEqual(saved.CreatedDate.addHours(72), r.deadline);
    }

    @IsTest
    static void getSlaRiskIsBreachedWhenClosedAfterDeadline() {
        Case c = TestDataFactory.createCases(1, 'High', true)[0];
        Test.setCreatedDate(c.Id, System.now().addHours(-10));
        c.Status = TestDataFactory.getClosedStatus();
        update c;

        Test.startTest();
        CaseSlaRiskController.SlaRisk r = CaseSlaRiskController.getSlaRisk(c.Id);
        Test.stopTest();

        Case saved = [SELECT CreatedDate, ClosedDate FROM Case WHERE Id = :c.Id];
        Assert.isTrue(r.isClosed);
        Assert.areEqual('BREACHED', r.status, 'Closed 10h after creation with a 4h SLA must be Breached');
        Integer expectedPercent = (Integer) ((saved.ClosedDate.getTime() - saved.CreatedDate.getTime()) * 100 / (4 * 3600000L));
        Assert.areEqual(expectedPercent, r.percentElapsed, 'Percent elapsed is measured to ClosedDate');
        Assert.isTrue(r.percentElapsed >= 250, 'About 10h of a 4h SLA is at least 250%');
    }

    @IsTest
    static void getSlaRiskIsMetWhenClosedBeforeDeadline() {
        Case c = TestDataFactory.createCases(1, 'High', true)[0];
        Test.setCreatedDate(c.Id, System.now().addHours(-1));
        c.Status = TestDataFactory.getClosedStatus();
        update c;

        Test.startTest();
        CaseSlaRiskController.SlaRisk r = CaseSlaRiskController.getSlaRisk(c.Id);
        Test.stopTest();

        Assert.areEqual('MET', r.status, 'Closed 1h after creation with a 4h SLA must be Met');
        Assert.areEqual(25, r.percentElapsed, 'About 1h of a 4h SLA is 25%');
    }

    // ---- getSlaRisk: errors ----

    @IsTest
    static void getSlaRiskRejectsNullId() {
        try {
            CaseSlaRiskController.getSlaRisk(null);
            Assert.fail('Expected AuraHandledException');
        } catch (AuraHandledException e) {
            Assert.areEqual(Label.CaseSlaRisk_CaseIdRequired, e.getMessage());
        }
    }

    @IsTest
    static void getSlaRiskRejectsUnknownCase() {
        // Valid Case key prefix, but no such record
        Id missing = Case.SObjectType.getDescribe(SObjectDescribeOptions.DEFERRED).getKeyPrefix() + '000000000001';
        try {
            CaseSlaRiskController.getSlaRisk(missing);
            Assert.fail('Expected AuraHandledException');
        } catch (AuraHandledException e) {
            Assert.areEqual(Label.CaseSlaRisk_CaseNotFound, e.getMessage());
        }
    }

    @IsTest
    static void getSlaRiskEnforcesUserAccess() {
        Case c = TestDataFactory.createCases(1, 'High', true)[0];
        User noAccess = new User(
            Alias = 'noacc',
            Email = 'noaccess@example.com',
            LastName = 'NoAccess',
            Username = 'noaccess' + System.currentTimeMillis() + '@example.com',
            ProfileId = [SELECT Id FROM Profile WHERE Name = 'Minimum Access - Salesforce' LIMIT 1].Id,
            TimeZoneSidKey = 'GMT',
            LocaleSidKey = 'en_US',
            EmailEncodingKey = 'UTF-8',
            LanguageLocaleKey = 'en_US'
        );
        insert noAccess;

        System.runAs(noAccess) {
            try {
                CaseSlaRiskController.getSlaRisk(c.Id);
                Assert.fail('Expected AuraHandledException');
            } catch (AuraHandledException e) {
                Assert.areEqual(Label.CaseSlaRisk_NoAccess, e.getMessage());
            }
        }
    }
}
