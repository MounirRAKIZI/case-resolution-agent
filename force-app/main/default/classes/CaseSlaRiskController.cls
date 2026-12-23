/**
 * Provides the SLA data of a Case for the caseSlaRisk Lightning Web Component.
 *
 * SLA by Case.Priority, counted from CreatedDate: High = 4h, Medium = 24h, Low = 72h.
 *
 * Everything returned here is independent of the current time, so the method is cacheable.
 * The component works out the live status of an OPEN case in the browser from the returned
 * dates: BREACHED once the deadline has been reached, AT_RISK once more than 75% of the
 * SLA time has passed (after atRiskDate), otherwise ON_TRACK.
 *
 * A CLOSED case has a final outcome, which is returned in status:
 * - MET:      closed before the deadline.
 * - BREACHED: closed at or after the deadline.
 */
public with sharing class CaseSlaRiskController {

    /**
     * Status codes returned for a closed case. The component maps them to labels and colours.
     * ON_TRACK and AT_RISK exist only in the component: they depend on the current time.
     */
    public static final String STATUS_BREACHED = 'BREACHED';
    public static final String STATUS_MET = 'MET';

    private static final Long MS_PER_HOUR = 3600000L;

    // Keys are lower case so the lookup does not depend on picklist label casing.
    private static final Map<String, Integer> SLA_HOURS_BY_PRIORITY = new Map<String, Integer>{
        'high' => 4,
        'medium' => 24,
        'low' => 72
    };

    /**
     * Result returned to the component. No field depends on the current time.
     */
    public class SlaRisk {
        /** Final outcome of a closed case (MET or BREACHED). Null while the case is open, or when it cannot be judged. */
        @AuraEnabled public String status;
        /** False when Priority is blank or has no SLA defined. */
        @AuraEnabled public Boolean hasSla;
        @AuraEnabled public Boolean isClosed;
        @AuraEnabled public String priority;
        @AuraEnabled public Integer slaHours;
        @AuraEnabled public Datetime createdDate;
        /** CreatedDate + SLA. Null when there is no SLA. */
        @AuraEnabled public Datetime deadline;
        /** The moment 75% of the SLA time has passed. The case is At risk after it. Null when there is no SLA. */
        @AuraEnabled public Datetime atRiskDate;
        /** Closed cases only: share of the SLA time used up to ClosedDate, rounded down. Can exceed 100. */
        @AuraEnabled public Integer percentElapsed;
    }

    /**
     * Returns the SLA data of one case.
     *
     * @param caseId Id of the case
     * @return the SLA data
     * @throws AuraHandledException when the case id is missing or the case cannot be read
     */
    @AuraEnabled(cacheable=true)
    public static SlaRisk getSlaRisk(Id caseId) {
        if (caseId == null) {
            throw newAuraException(Label.CaseSlaRisk_CaseIdRequired);
        }

        List<Case> cases;
        try {
            cases = [
                SELECT Id, Priority, CreatedDate, IsClosed, ClosedDate
                FROM Case
                WHERE Id = :caseId
                WITH USER_MODE
                LIMIT 1
            ];
        } catch (QueryException e) {
            throw newAuraException(Label.CaseSlaRisk_NoAccess);
        }
        if (cases.isEmpty()) {
            throw newAuraException(Label.CaseSlaRisk_CaseNotFound);
        }

        Case record = cases[0];
        return calculate(record.Priority, record.CreatedDate, record.IsClosed, record.ClosedDate);
    }

    /**
     * Pure SLA calculation, separated from the query so it can be tested directly.
     *
     * @param priority Case priority
     * @param createdDate Case created date
     * @param isClosed Whether the case is closed
     * @param closedDate Case closed date
     * @return the SLA data
     */
    @TestVisible
    private static SlaRisk calculate(String priority, Datetime createdDate, Boolean isClosed, Datetime closedDate) {
        SlaRisk result = new SlaRisk();
        result.priority = priority;
        result.isClosed = isClosed == true;
        result.createdDate = createdDate;

        Integer hours = String.isBlank(priority) ? null : SLA_HOURS_BY_PRIORITY.get(priority.toLowerCase());
        result.hasSla = hours != null && createdDate != null;
        if (!result.hasSla) {
            return result;
        }

        Long createdMs = createdDate.getTime();
        Long slaMs = hours * MS_PER_HOUR;
        result.slaHours = hours;
        result.deadline = Datetime.newInstance(createdMs + slaMs);
        result.atRiskDate = Datetime.newInstance(createdMs + (slaMs * 3) / 4);

        // A closed case without a ClosedDate cannot be judged, so it gets no outcome.
        if (result.isClosed && closedDate != null) {
            Long elapsedMs = closedDate.getTime() - createdMs;
            result.percentElapsed = (Integer) ((elapsedMs * 100) / slaMs);
            result.status = elapsedMs < slaMs ? STATUS_MET : STATUS_BREACHED;
        }
        return result;
    }

    private static AuraHandledException newAuraException(String message) {
        AuraHandledException e = new AuraHandledException(message);
        e.setMessage(message);
        return e;
    }
}
