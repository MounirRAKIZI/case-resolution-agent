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
    @TestVisible
    private static final String LOCKED = 'Too many attempts for this case. Please try again in 15 minutes, or ask to speak to a specialist.';
    private static final String DEFAULT_TIER = 'Standard';
    @TestVisible
    private static final Integer MAX_FAILURES = 3;
    private static final Integer LOCK_MINUTES = 15;

    @InvocableMethod(label='Verify Customer' description='Checks that the email address given by the customer matches the contact on the given case.')
    public static List<Result> verify(List<Request> requests) {
        Set<String> numbers = new Set<String>();
        for (Request r : requests) {
            if (isValid(r)) {
                numbers.add(r.caseNumber.trim());
            }
        }

        Map<String, Integer> recentFailures = countRecentFailures(numbers);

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
        List<Verification_Attempt__c> attempts = new List<Verification_Attempt__c>();
        for (Request r : requests) {
            Result res = new Result();
            res.verified = false;
            res.message = FAILED;
            if (isValid(r)) {
                String num = r.caseNumber.trim();
                Integer failures = recentFailures.containsKey(num) ? recentFailures.get(num) : 0;
                if (failures >= MAX_FAILURES) {
                    res.message = LOCKED;
                } else if (!queryFailed) {
                    String expected = emailByCase.get(num);
                    if (expected != null && expected.equalsIgnoreCase(r.email.trim())) {
                        res.verified = true;
                        res.message = 'Thank you, your identity is verified.';
                        res.verifiedCaseNumber = num;
                        res.verifiedCaseId = caseIdByNumber.get(num);
                        res.customerTier = tierByNumber.get(num);
                    }
                }
                attempts.add(new Verification_Attempt__c(Case_Number__c = num, Succeeded__c = res.verified));
            }
            results.add(res);
        }
        insert as system attempts;
        return results;
    }

    private static Map<String, Integer> countRecentFailures(Set<String> numbers) {
        Map<String, Integer> result = new Map<String, Integer>();
        if (numbers.isEmpty()) {
            return result;
        }
        Datetime since = Datetime.now().addMinutes(-LOCK_MINUTES);
        for (AggregateResult ar : [SELECT Case_Number__c num, COUNT(Id) n
                                   FROM Verification_Attempt__c
                                   WHERE Case_Number__c IN :numbers AND Succeeded__c = false AND CreatedDate >= :since
                                   WITH SYSTEM_MODE
                                   GROUP BY Case_Number__c]) {
            result.put((String) ar.get('num'), (Integer) ar.get('n'));
        }
        return result;
    }

    private static Boolean isValid(Request r) {
        return r != null
            && String.isNotBlank(r.caseNumber)
            && String.isNotBlank(r.email)
            && CASE_NUMBER_PATTERN.matcher(r.caseNumber.trim()).matches();
    }
}
