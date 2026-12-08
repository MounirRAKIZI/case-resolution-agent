@isTest
private class CaseTriageServiceTest {

    private class FakeLlmClient implements LlmClient {
        private final String answer;
        private final Boolean fail;
        FakeLlmClient(String answer, Boolean fail) {
            this.answer = answer;
            this.fail = fail;
        }
        public String generate(String prompt) {
            if (fail) {
                throw new CalloutException('LLM is down');
            }
            return answer;
        }
    }

    private static Case createCase() {
        Case c = new Case(Subject = 'Warehouse stopped', Description = 'All terminals offline');
        Test.startTest();
        insert c;
        Test.stopTest();
        return [SELECT AI_Urgency__c FROM Case WHERE Id = :c.Id];
    }

    @isTest
    static void savesCleanedValidAnswer() {
        CaseTriageService.llm = new FakeLlmClient(' high.', false);
        Assert.areEqual('HIGH', createCase().AI_Urgency__c, 'A messy but valid answer is cleaned and saved');
    }

    @isTest
    static void savesNothingForInvalidAnswer() {
        CaseTriageService.llm = new FakeLlmClient('banana', false);
        Assert.isNull(createCase().AI_Urgency__c, 'An answer outside LOW/MEDIUM/HIGH is never saved');
    }

    @isTest
    static void llmFailureNeverBlocksTheCase() {
        CaseTriageService.llm = new FakeLlmClient(null, true);
        Case c = createCase();
        Assert.isNotNull(c, 'The case is saved even when the LLM fails');
        Assert.isNull(c.AI_Urgency__c, 'No urgency when the LLM fails');
    }

    @isTest
    static void savesNothingForEmptyAnswer() {
        CaseTriageService.llm = new FakeLlmClient(null, false);
        Assert.isNull(createCase().AI_Urgency__c, 'An empty LLM answer is never saved');
    }
}
