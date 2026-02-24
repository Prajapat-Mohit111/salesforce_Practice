/**
 * @description      Apex controller for listing Opportunities with Stage filter and pagination
 * @author           Agentforce
 * @group            Opportunity
 * @last modified    2026-02-23
 * @apex-docs
 * Provides methods to:
 * - Fetch Opportunities with optional StageName filtering
 * - Support pagination via pageNumber and pageSize (OFFSET/LIMIT)
 * - Return total count for client-side pagination UI
 * - Enforce org security using WITH SECURITY_ENFORCED and USER_MODE for DML (read-only here)
 */
public with sharing class OpportunityListController {
    /**
     * @description Wrapper containing a page of Opportunity rows and total count
     */
    public class PagedResponse {
        @AuraEnabled public List<OpportunityRow> rows;
        @AuraEnabled public Integer totalCount;
        public PagedResponse(List<OpportunityRow> rows, Integer totalCount) {
            this.rows = rows;
            this.totalCount = totalCount;
        }
    }

    /**
     * @description Lightweight DTO for Opportunity list view
     */
    public class OpportunityRow {
        @AuraEnabled public Id id;
        @AuraEnabled public String name;
        @AuraEnabled public String stageName;
        @AuraEnabled public Date closeDate;
        @AuraEnabled public Decimal amount;
        @AuraEnabled public String accountName;

        public OpportunityRow(Opportunity o, Map<Id, Account> accountsById) {
            this.id = o.Id;
            this.name = o.Name;
            this.stageName = o.StageName;
            this.closeDate = o.CloseDate;
            this.amount = o.Amount;
            this.accountName = (o.AccountId != null && accountsById.containsKey(o.AccountId)) ? accountsById.get(o.AccountId).Name : null;
        }
    }

    /**
     * @description Returns a page of Opportunities with optional StageName filter and total count
     * @param stageName Optional StageName to filter. Pass null or empty for all stages.
     * @param pageNumber 1-based page number
     * @param pageSize Number of records per page (max 200 recommended)
     */
    @AuraEnabled(cacheable=true)
    public static PagedResponse getOpportunities(String stageName, Integer pageNumber, Integer pageSize) {
        // Return early on invalid pagination to avoid unnecessary work
        Integer safePageSize = (pageSize == null || pageSize <= 0) ? 25 : Math.min(pageSize, 200);
        Integer safePageNumber = (pageNumber == null || pageNumber <= 0) ? 1 : pageNumber;

        // Build base WHERE clause
        List<String> whereParts = new List<String>();
        if (!String.isBlank(stageName)) {
            // Prevent SOQL injection by using bind variables instead of string concatenation
            // We will use a dynamic query with bind variable via Database.query with :stageName
        }

        // Compute OFFSET
        Integer offsetRows = (safePageNumber - 1) * safePageSize;

        // Build and execute count query using bind where
        Integer totalCount;
        if (String.isBlank(stageName)) {
            totalCount = [SELECT COUNT() FROM Opportunity WITH SECURITY_ENFORCED];
        } else {
            totalCount = [SELECT COUNT() FROM Opportunity WHERE StageName = :stageName WITH SECURITY_ENFORCED];
        }

        // Build page query selecting only required fields
        List<Opportunity> opps;
        if (String.isBlank(stageName)) {
            opps = [
                SELECT Id, Name, StageName, CloseDate, Amount, AccountId
                FROM Opportunity
                WITH SECURITY_ENFORCED
                ORDER BY LastModifiedDate DESC, Id
                LIMIT :safePageSize
                OFFSET :offsetRows
            ];
        } else {
            opps = [
                SELECT Id, Name, StageName, CloseDate, Amount, AccountId
                FROM Opportunity
                WHERE StageName = :stageName
                WITH SECURITY_ENFORCED
                ORDER BY LastModifiedDate DESC, Id
                LIMIT :safePageSize
                OFFSET :offsetRows
            ];
        }

        // Preload Accounts for display names without extra SOQL in loops
        Set<Id> accountIds = new Set<Id>();
        for (Opportunity o : opps) {
            if (o.AccountId != null) accountIds.add(o.AccountId);
        }
        Map<Id, Account> accountsById = accountIds.isEmpty()
            ? new Map<Id, Account>()
            : new Map<Id, Account>([SELECT Id, Name FROM Account WHERE Id IN :accountIds WITH SECURITY_ENFORCED]);

        // Map to DTO
        List<OpportunityRow> rows = new List<OpportunityRow>();
        for (Opportunity o : opps) {
            rows.add(new OpportunityRow(o, accountsById));
        }

        return new PagedResponse(rows, totalCount);
    }
}
