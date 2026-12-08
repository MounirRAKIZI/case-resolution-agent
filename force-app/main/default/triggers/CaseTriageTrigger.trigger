trigger CaseTriageTrigger on Case (after insert) {
    if (Limits.getQueueableJobs() < Limits.getLimitQueueableJobs()) {
        System.enqueueJob(new CaseTriageJob(Trigger.newMap.keySet()));
    }
}
