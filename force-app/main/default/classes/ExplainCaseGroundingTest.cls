@IsTest
private class ExplainCaseGroundingTest {

    @TestSetup
    static void setup() {
        Case c = new Case(Subject = 'Grounding test', Status = 'New', Origin = 'Web');
        insert c;
        insert new List<CaseComment>{
            new CaseComment(ParentId = c.Id, IsPublished = true, CommentBody = 'PUBLIC: firmware update in test.'),
            new CaseComment(ParentId = c.Id, IsPublished = false, CommentBody = 'INTERNAL: do not offer a refund.')
        };
        insert new Case(Subject = 'No comments', Status = 'New', Origin = 'Web');
    }

    private static Case caseBySubject(String subject) {
        return [SELECT Id FROM Case WHERE Subject = :subject LIMIT 1];
    }

    private static List<ExplainCaseGrounding.Response> run(List<Case> cases) {
        List<ExplainCaseGrounding.Request> requests = new List<ExplainCaseGrounding.Request>();
        for (Case c : cases) {
            ExplainCaseGrounding.Request r = new ExplainCaseGrounding.Request();
            r.caseRecord = c;
            requests.add(r);
        }
        return ExplainCaseGrounding.getGrounding(requests);
    }

    @IsTest
    static void includesPublicCommentsOnly() {
        Case c = caseBySubject('Grounding test');
        Test.startTest();
        String prompt = run(new List<Case>{ c })[0].Prompt;
        Test.stopTest();

        Assert.isTrue(prompt.startsWith('Last updated: '), 'Must start with the formatted date');
        Assert.isTrue(prompt.contains('PUBLIC: firmware update in test.'), 'Public comment must be included');
        Assert.isFalse(prompt.contains('INTERNAL'), 'Internal comments must never reach the prompt');
    }

    @IsTest
    static void saysNoneWhenNoPublicComments() {
        Case c = caseBySubject('No comments');
        Test.startTest();
        String prompt = run(new List<Case>{ c })[0].Prompt;
        Test.stopTest();

        Assert.isTrue(prompt.contains('Public updates: none yet.'));
    }

    @IsTest
    static void safeSentenceWhenNoCase() {
        Test.startTest();
        String prompt = run(new List<Case>{ null })[0].Prompt;
        Test.stopTest();

        Assert.areEqual('No customer-safe information is available for this case.', prompt);
    }

        @IsTest
    static void keepsOnlyTheThreeNewestPublicComments() {
        Case c = new Case(Subject = 'Many comments', Status = 'New', Origin = 'Web');
        insert c;
        List<CaseComment> comments = new List<CaseComment>();
        for (Integer i = 1; i <= 4; i++) {
            comments.add(new CaseComment(ParentId = c.Id, IsPublished = true, CommentBody = 'Update ' + i));
        }
        insert comments;
        for (Integer i = 0; i < 4; i++) {
            Test.setCreatedDate(comments[i].Id, Datetime.now().addDays(-4 + i));
        }

        Test.startTest();
        String prompt = run(new List<Case>{ c })[0].Prompt;
        Test.stopTest();

        Assert.isFalse(prompt.contains('Update 1'), 'The oldest comment must be dropped');
        Assert.isTrue(prompt.indexOf('Update 4') < prompt.indexOf('Update 3'), 'Newest first');
        Assert.isTrue(prompt.indexOf('Update 3') < prompt.indexOf('Update 2'), 'Newest first');
    }

    @IsTest
    static void safeSentenceWhenRunningUserHasNoAccess() {
        Case c = caseBySubject('Grounding test');
        User noAccess = new User(
            ProfileId = [SELECT Id FROM Profile WHERE Name = 'Minimum Access - Salesforce' LIMIT 1].Id,
            Username = 'noaccess' + Datetime.now().getTime() + '@grounding.test',
            LastName = 'NoAccess', Email = 'noaccess@grounding.test', Alias = 'noacc',
            TimeZoneSidKey = 'Europe/Paris', LocaleSidKey = 'en_US',
            EmailEncodingKey = 'UTF-8', LanguageLocaleKey = 'en_US');
        insert noAccess;

        String prompt;
        System.runAs(noAccess) {
            Test.startTest();
            prompt = run(new List<Case>{ c })[0].Prompt;
            Test.stopTest();
        }

        Assert.areEqual('No customer-safe information is available for this case.', prompt);
        Assert.isFalse(prompt.contains('PUBLIC'), 'No data without access');
    }

    @IsTest
    static void keepsResultsInRequestOrder() {
        Case withComments = caseBySubject('Grounding test');
        Case noComments = caseBySubject('No comments');

        Test.startTest();
        List<ExplainCaseGrounding.Response> responses = run(new List<Case>{ noComments, withComments, null });
        Test.stopTest();

        Assert.areEqual(3, responses.size());
        Assert.isTrue(responses[0].Prompt.contains('none yet'));
        Assert.isTrue(responses[1].Prompt.contains('PUBLIC: firmware update in test.'));
        Assert.isTrue(responses[2].Prompt.startsWith('No customer-safe'));
    }
}
