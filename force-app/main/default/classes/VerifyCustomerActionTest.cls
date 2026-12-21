@IsTest
private class VerifyCustomerActionTest {

    private static final String EMAIL = 'claire.martin@northwind-customer.test';

    @TestSetup
    static void setup() {
        Account acc = new Account(Name = 'Northwind Customer Ltd');
        insert acc;
        Contact ct = new Contact(LastName = 'Martin', AccountId = acc.Id, Email = EMAIL);
        insert ct;
        insert new Case(Subject = 'With contact', ContactId = ct.Id, Status = 'New', Origin = 'Web');
        insert new Case(Subject = 'No contact', Status = 'New', Origin = 'Web');
    }

    private static String caseNumber(String subject) {
        return [SELECT CaseNumber FROM Case WHERE Subject = :subject LIMIT 1].CaseNumber;
    }

    private static VerifyCustomerAction.Request req(String num, String email) {
        VerifyCustomerAction.Request r = new VerifyCustomerAction.Request();
        r.caseNumber = num;
        r.email = email;
        return r;
    }

        @IsTest
    static void verifiesWhenEmailMatches() {
        String num = caseNumber('With contact');

        Test.startTest();
        List<VerifyCustomerAction.Result> results = VerifyCustomerAction.verify(
            new List<VerifyCustomerAction.Request>{ req(num, EMAIL) });
        Test.stopTest();

        Assert.isTrue(results[0].verified);
        Assert.areEqual(num, results[0].verifiedCaseNumber, 'Must return the case it verified');
        Assert.isNotNull(results[0].verifiedCaseId, 'Must return the verified case Id');
    }

    @IsTest
    static void emailMatchIgnoresCapitals() {
        String num = caseNumber('With contact');

        Test.startTest();
        List<VerifyCustomerAction.Result> results = VerifyCustomerAction.verify(
            new List<VerifyCustomerAction.Request>{ req(num, '  Claire.MARTIN@Northwind-Customer.test ') });
        Test.stopTest();

        Assert.isTrue(results[0].verified);
    }

        @IsTest
    static void refusesWrongEmail() {
        String num = caseNumber('With contact');

        Test.startTest();
        List<VerifyCustomerAction.Result> results = VerifyCustomerAction.verify(
            new List<VerifyCustomerAction.Request>{ req(num, 'someone@else.test') });
        Test.stopTest();

        Assert.isFalse(results[0].verified);
        Assert.isNull(results[0].verifiedCaseNumber, 'A failed check must not return a usable case number');
        Assert.isNull(results[0].verifiedCaseId, 'A failed check must not return a case Id');
    }

    @IsTest
    static void refusesCaseWithoutContact() {
        String num = caseNumber('No contact');

        Test.startTest();
        List<VerifyCustomerAction.Result> results = VerifyCustomerAction.verify(
            new List<VerifyCustomerAction.Request>{ req(num, EMAIL) });
        Test.stopTest();

        Assert.isFalse(results[0].verified);
        Assert.isNull(results[0].verifiedCaseNumber);
    }

    @IsTest
    static void refusesInvalidInputWithoutQuerying() {
        Test.startTest();
        List<VerifyCustomerAction.Result> results = VerifyCustomerAction.verify(
            new List<VerifyCustomerAction.Request>{
                req('1026', EMAIL), req('', EMAIL), req(null, EMAIL),
                req(caseNumber('With contact'), ''), req(caseNumber('With contact'), null) });
        Integer queriesUsed = Limits.getQueries();
        Test.stopTest();

        Assert.areEqual(2, queriesUsed, 'Only the two caseNumber() helper queries; invalid input must not trigger the Apex query');
        for (VerifyCustomerAction.Result r : results) {
            Assert.isFalse(r.verified);
        }
    }

        @IsTest
    static void neverReturnsTheRealEmail() {
        String num = caseNumber('With contact');

        Test.startTest();
        List<VerifyCustomerAction.Result> results = VerifyCustomerAction.verify(
            new List<VerifyCustomerAction.Request>{ req(num, EMAIL), req(num, 'someone@else.test') });
        Test.stopTest();

        for (VerifyCustomerAction.Result r : results) {
            String output = String.valueOf(r.message) + String.valueOf(r.verifiedCaseNumber);
            Assert.isFalse(output.containsIgnoreCase(EMAIL), 'The contact email must never appear in the output');
        }
    }

    @IsTest
    static void keepsResultsInRequestOrder() {
        String num = caseNumber('With contact');

        Test.startTest();
        List<VerifyCustomerAction.Result> results = VerifyCustomerAction.verify(
            new List<VerifyCustomerAction.Request>{
                req(num, 'someone@else.test'), req(num, EMAIL), req('1026', EMAIL) });
        Test.stopTest();

        Assert.areEqual(3, results.size());
        Assert.isFalse(results[0].verified);
        Assert.isTrue(results[1].verified);
        Assert.areEqual(num, results[1].verifiedCaseNumber);
        Assert.isFalse(results[2].verified);
    }

        @IsTest
    static void refusesWhenRunningUserHasNoAccess() {
        String num = caseNumber('With contact');
        User noAccess = new User(
            ProfileId = [SELECT Id FROM Profile WHERE Name = 'Minimum Access - Salesforce' LIMIT 1].Id,
            Username = 'noaccess' + Datetime.now().getTime() + '@verify.test',
            LastName = 'NoAccess', Email = 'noaccess@verify.test', Alias = 'noacc',
            TimeZoneSidKey = 'Europe/Paris', LocaleSidKey = 'en_US',
            EmailEncodingKey = 'UTF-8', LanguageLocaleKey = 'en_US');
        insert noAccess;

        List<VerifyCustomerAction.Result> results;
        System.runAs(noAccess) {
            Test.startTest();
            results = VerifyCustomerAction.verify(
                new List<VerifyCustomerAction.Request>{ req(num, EMAIL) });
            Test.stopTest();
        }

        Assert.isFalse(results[0].verified, 'Without access, verification must fail safely');
        Assert.isNull(results[0].verifiedCaseNumber);
    }

    private static VerifyCustomerAction.Result verifyWith(String email) {
        Case c = [SELECT CaseNumber FROM Case WHERE Subject = 'With contact' LIMIT 1];
        VerifyCustomerAction.Request r = new VerifyCustomerAction.Request();
        r.caseNumber = c.CaseNumber;
        r.email = email;
        return VerifyCustomerAction.verify(new List<VerifyCustomerAction.Request>{ r })[0];
    }

    @isTest
    static void returnsVipTierWhenVerified() {
        Account a = [SELECT Id FROM Account LIMIT 1];
        a.Support_Tier__c = 'VIP';
        update a;
        VerifyCustomerAction.Result res = verifyWith('claire.martin@northwind-customer.test');
        Assert.isTrue(res.verified, 'Should be verified');
        Assert.areEqual('VIP', res.customerTier, 'A VIP account returns VIP');
        Assert.isNotNull(res.verifiedCaseId, 'A verified customer gets the case Id');
    }

    @isTest
    static void returnsStandardTierByDefault() {
        VerifyCustomerAction.Result res = verifyWith('claire.martin@northwind-customer.test');
        Assert.areEqual('Standard', res.customerTier, 'An account without VIP returns Standard');
    }

    @isTest
    static void neverReturnsTierWhenRefused() {
        VerifyCustomerAction.Result res = verifyWith('someone.else@example.com');
        Assert.isFalse(res.verified, 'Wrong email is refused');
        Assert.isNull(res.customerTier, 'A refused caller learns nothing about the tier');
        Assert.isNull(res.verifiedCaseId, 'A refused caller gets no case Id');
    }

    @isTest
    static void locksAfterThreeFailures() {
        for (Integer i = 0; i < VerifyCustomerAction.MAX_FAILURES; i++) {
            verifyWith('wrong' + i + '@example.com');
        }
        VerifyCustomerAction.Result res = verifyWith('claire.martin@northwind-customer.test');
        Assert.isFalse(res.verified, 'Even the right email is refused while locked');
        Assert.areEqual(VerifyCustomerAction.LOCKED, res.message, 'The customer is told why');
        Assert.isNull(res.customerTier, 'A locked caller learns nothing');
    }

    @isTest
    static void oldFailuresDoNotLock() {
        for (Integer i = 0; i < VerifyCustomerAction.MAX_FAILURES; i++) {
            verifyWith('wrong' + i + '@example.com');
        }
        for (Verification_Attempt__c a : [SELECT Id FROM Verification_Attempt__c]) {
            Test.setCreatedDate(a.Id, Datetime.now().addMinutes(-20));
        }
        VerifyCustomerAction.Result res = verifyWith('claire.martin@northwind-customer.test');
        Assert.isTrue(res.verified, 'Failures older than 15 minutes no longer lock the case');
    }

    @isTest
    static void logsEveryAttempt() {
        verifyWith('wrong@example.com');
        verifyWith('claire.martin@northwind-customer.test');
        List<Verification_Attempt__c> logged = [SELECT Succeeded__c FROM Verification_Attempt__c WITH SYSTEM_MODE ORDER BY Name];
        Assert.areEqual(2, logged.size(), 'Every attempt is logged');
        Assert.isFalse(logged[0].Succeeded__c, 'The failure is logged as failed');
        Assert.isTrue(logged[1].Succeeded__c, 'The success is logged as succeeded');
    }
}
