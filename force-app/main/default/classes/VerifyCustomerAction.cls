public with sharing class VerifyCustomerAction {

    public class Request {
        @InvocableVariable(label='Case Number' description='The 8-digit case number the customer gave, exactly as typed.' required=true)
        public String caseNumber;
        @InvocableVariable(label='Email' description='The email address the customer says is on the case, exactly as typed.' required=true)
        public String email;
    }

    public class Result {
        @InvocableVariable(label='Verified' description='True only if the email matches the contact on this case.')
        public Boolean verified;
        @InvocableVariable(label='Message' description='A sentence to relay to the customer.')
        public String message;
        @InvocableVariable(label='Verified Case Number' description='The case number that was verified. Empty if verification failed.')
        public String verifiedCaseNumber;
        @InvocableVariable(label='Verified Case Id' description='Record Id of the verified case. Empty if verification failed.')
        public String verifiedCaseId;
        @InvocableVariable(label='Customer Tier' description='Support tier of the verified customer: VIP or Standard. Empty if verification failed.')
        public String customerTier;
    }

    private static final Pattern CASE_NUMBER_PATTERN = Pattern.compile('^\\d{8}$');
    private static final String FAILED = 'We could not verify your identity with these details.';
    private static final String DEFAULT_TIER = 'Standard';

    @InvocableMethod(label='Verify Customer' description='Checks that the email address given by the customer matches the contact on the given case.')
    public static List<Result> verify(List<Request> requests) {
        Set<String> numbers = new Set<String>();
        for (Request r : requests) {
            if (isValid(r)) {
                numbers.add(r.caseNumber.trim());
            }
        }

        Map<String, String> emailByCase = new Map<String, String>();
        Map<String, Id> caseIdByNumber = new Map<String, Id>();
        Map<String, String> tierByNumber = new Map<String, String>();
        Boolean queryFailed = false;
        if (!numbers.isEmpty()) {
            try {
                for (Case c : [SELECT CaseNumber, Contact.Email, Account.Support_Tier__c
                               FROM Case WHERE CaseNumber IN :numbers WITH USER_MODE]) {
                    if (c.Contact != null && c.Contact.Email != null) {
                        emailByCase.put(c.CaseNumber, c.Contact.Email);
                        caseIdByNumber.put(c.CaseNumber, c.Id);
                        String tier = c.Account == null ? null : c.Account.Support_Tier__c;
                        tierByNumber.put(c.CaseNumber, String.isBlank(tier) ? DEFAULT_TIER : tier);
                    }
                }
            } catch (QueryException e) {
                queryFailed = true;
            }
        }

        List<Result> results = new List<Result>();
        for (Request r : requests) {
            Result res = new Result();
            res.verified = false;
            res.message = FAILED;
            if (isValid(r) && !queryFailed) {
                String expected = emailByCase.get(r.caseNumber.trim());
                if (expected != null && expected.equalsIgnoreCase(r.email.trim())) {
                    res.verified = true;
                    res.message = 'Thank you, your identity is verified.';
                    res.verifiedCaseNumber = r.caseNumber.trim();
                    res.verifiedCaseId = caseIdByNumber.get(r.caseNumber.trim());
                    res.customerTier = tierByNumber.get(r.caseNumber.trim());
                }
            }
            results.add(res);
        }
        return results;
    }

    private static Boolean isValid(Request r) {
        return r != null
            && String.isNotBlank(r.caseNumber)
            && String.isNotBlank(r.email)
            && CASE_NUMBER_PATTERN.matcher(r.caseNumber.trim()).matches();
    }
}
