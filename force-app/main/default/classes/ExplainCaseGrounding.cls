public with sharing class ExplainCaseGrounding {

    public class Request {
        @InvocableVariable(required=true)
        public Case caseRecord;
    }

    public class Response {
        @InvocableVariable
        public String Prompt;
    }

    @InvocableMethod(
        label='Explain Case Grounding'
        description='Customer-safe facts for the Explain Case Update template: formatted last update and public comments only.'
        CapabilityType='FlexTemplate://Explain_Case_Update')
    public static List<Response> getGrounding(List<Request> requests) {
        Set<Id> caseIds = new Set<Id>();
        for (Request r : requests) {
            if (r != null && r.caseRecord != null && r.caseRecord.Id != null) {
                caseIds.add(r.caseRecord.Id);
            }
        }

        Map<Id, Case> cases = new Map<Id, Case>();
        Map<Id, List<CaseComment>> commentsByCase = new Map<Id, List<CaseComment>>();
        if (!caseIds.isEmpty()) {
            try {
                cases = new Map<Id, Case>([
                    SELECT Id, LastModifiedDate FROM Case
                    WHERE Id IN :caseIds WITH USER_MODE
                ]);
                for (CaseComment cc : [
                    SELECT ParentId, CommentBody, CreatedDate FROM CaseComment
                    WHERE ParentId IN :caseIds AND IsPublished = true
                    WITH USER_MODE
                    ORDER BY CreatedDate DESC
                ]) {
                    List<CaseComment> bucket = commentsByCase.get(cc.ParentId);
                    if (bucket == null) {
                        bucket = new List<CaseComment>();
                        commentsByCase.put(cc.ParentId, bucket);
                    }
                    if (bucket.size() < 3) {
                        bucket.add(cc);
                    }
                }
            } catch (QueryException e) {
                cases.clear();
                commentsByCase.clear();
            }
        }

        List<Response> responses = new List<Response>();
        for (Request r : requests) {
            Response res = new Response();
            Id caseId = (r == null || r.caseRecord == null) ? null : r.caseRecord.Id;
            Case c = (caseId == null) ? null : cases.get(caseId);
            if (c == null) {
                res.Prompt = 'No customer-safe information is available for this case.';
            } else {
                List<String> lines = new List<String>{
                    'Last updated: ' + c.LastModifiedDate.format('d MMMM yyyy, HH:mm z')
                };
                List<CaseComment> published = commentsByCase.get(caseId);
                if (published == null || published.isEmpty()) {
                    lines.add('Public updates: none yet.');
                } else {
                    lines.add('Public updates (newest first):');
                    for (CaseComment cc : published) {
                        lines.add('- ' + cc.CreatedDate.format('d MMMM yyyy') + ': ' + cc.CommentBody);
                    }
                }
                res.Prompt = String.join(lines, '\n');
            }
            responses.add(res);
        }
        return responses;
    }
}
