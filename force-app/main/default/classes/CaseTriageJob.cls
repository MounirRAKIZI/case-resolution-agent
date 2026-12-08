public with sharing class CaseTriageJob implements Queueable, Database.AllowsCallouts {

    private final Set<Id> caseIds;

    public CaseTriageJob(Set<Id> caseIds) {
        this.caseIds = caseIds;
    }

    public void execute(QueueableContext context) {
        CaseTriageService.triage(caseIds);
    }
}
