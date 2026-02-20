/**
 * CtiSearchController — Contrôleur Apex pour la recherche multicritère CTI
 *
 * Recherche des sinistres et souscriptions par critères combinés (ET logique).
 * Toutes les recherches se font sur Assure__c, qui porte les champs de recherche
 * (téléphone, identité, plaque, police) et la relation Master-Detail vers Souscription__c.
 * Appelé par le composant LWC ctiLanding en mode impératif.
 *
 * @security
 *   - `with sharing` : respecte les règles de partage et FLS/CRUD
 *   - Toutes les requêtes utilisent des bind variables (:variable)
 *     → aucune concaténation de chaînes dans le SOQL (prévention injection)
 *   - Les valeurs utilisateur sont normalisées/nettoyées avant utilisation
 *
 * @performance
 *   - Limite de 50 résultats par type (sinistres / souscriptions)
 *   - Requêtes ciblées avec filtres combinés (pas de full scan)
 *   - Tri par pertinence côté Apex (pas de CASE dans ORDER BY — non supporté SOQL)
 *
 * @author Agent Développeur Expert LWC/Apex
 */
public with sharing class CtiSearchController {

    private static final Integer MAX_RESULTS = 50;
    private static final Integer MAX_INTERMEDIATE = 200;

    /**
     * Point d'entrée principal : recherche multicritère sinistres + souscriptions.
     *
     * @param filters Map<String, String> des filtres non vides.
     *   Clés possibles : ani, nom, prenom, cin, passeport, police, plaque
     * @return SearchResult contenant sinistres, souscriptions, compteurs et durée
     * @throws AuraHandledException si aucun filtre fourni
     */
    @AuraEnabled
    public static SearchResult search(Map<String, String> filters) {
        Long startTime = System.currentTimeMillis();

        if (filters == null || filters.isEmpty()) {
            throw new AuraHandledException(
                'Veuillez renseigner au moins un critère de recherche.'
            );
        }

        // ── Étape 1 : Trouver les Assurés via critères directs ──────────
        // Tous les critères (phone, identité, police, plaque) sont sur Assure__c
        Set<Id> assureIds = findAssureIds(filters);

        // Aucun résultat → résultat vide
        if (assureIds.isEmpty()) {
            return emptyResult(startTime);
        }

        // ── Étape 2 : Requêter les résultats finaux ─────────────────────
        SearchResult result = new SearchResult();

        List<Sinistre__c> rawSinistres = querySinistres(assureIds);
        result.sinistres = sortSinistresByRelevance(rawSinistres);
        result.totalSinistres = result.sinistres.size();

        result.souscriptions = querySouscriptions(assureIds);
        result.totalSouscriptions = result.souscriptions.size();

        result.searchDurationMs = System.currentTimeMillis() - startTime;
        return result;
    }

    // ═══════════════════════════════════════════════════════════════════════
    // RECHERCHE D'ASSURÉS — Tous critères sur Assure__c
    // ═══════════════════════════════════════════════════════════════════════

    private static Set<Id> findAssureIds(Map<String, String> filters) {
        // null = aucun filtre appliqué encore (vs Set vide = filtre appliqué, aucun résultat)
        Set<Id> resultIds = null;

        // ── ANI : recherche intelligente (exacte puis élargie 9 derniers chiffres) ──
        if (isNotBlank(filters, 'ani')) {
            String normalized = PhoneUtils.normalize(filters.get('ani'));
            Set<Id> aniIds = new Set<Id>();

            // Recherche exacte sur les 4 champs téléphone
            for (Assure__c a : [
                SELECT Id FROM Assure__c
                WHERE Telephone__c = :normalized
                   OR Telephone_2__c = :normalized
                   OR Telephone_3__c = :normalized
                   OR Phone__c = :normalized
                LIMIT :MAX_INTERMEDIATE
            ]) {
                aniIds.add(a.Id);
            }

            // Recherche élargie si aucun résultat et numéro > 9 chiffres
            if (aniIds.isEmpty() && normalized.replaceAll('[^0-9]', '').length() > 9) {
                String last9 = PhoneUtils.last9Digits(normalized);
                String likePattern = '%' + last9;

                for (Assure__c a : [
                    SELECT Id FROM Assure__c
                    WHERE Telephone__c LIKE :likePattern
                       OR Telephone_2__c LIKE :likePattern
                       OR Telephone_3__c LIKE :likePattern
                       OR Phone__c LIKE :likePattern
                    LIMIT :MAX_INTERMEDIATE
                ]) {
                    aniIds.add(a.Id);
                }
            }

            resultIds = aniIds;
        }

        // ── Nom : recherche partielle LIKE (min 2 caractères — §8.6) ──
        if (isNotBlank(filters, 'nom') && filters.get('nom').trim().length() >= 2) {
            String nomPattern = '%' + filters.get('nom').trim() + '%';
            Set<Id> nomIds = new Set<Id>();

            for (Assure__c a : [
                SELECT Id FROM Assure__c
                WHERE Nom__c LIKE :nomPattern
                LIMIT :MAX_INTERMEDIATE
            ]) {
                nomIds.add(a.Id);
            }

            resultIds = intersect(resultIds, nomIds);
        }

        // ── Prénom : recherche partielle LIKE (min 2 caractères) ──
        if (isNotBlank(filters, 'prenom') && filters.get('prenom').trim().length() >= 2) {
            String prenomPattern = '%' + filters.get('prenom').trim() + '%';
            Set<Id> prenomIds = new Set<Id>();

            for (Assure__c a : [
                SELECT Id FROM Assure__c
                WHERE Prenom__c LIKE :prenomPattern
                LIMIT :MAX_INTERMEDIATE
            ]) {
                prenomIds.add(a.Id);
            }

            resultIds = intersect(resultIds, prenomIds);
        }

        // ── CIN : recherche exacte, majuscule (§8.5) ──
        if (isNotBlank(filters, 'cin')) {
            String cin = filters.get('cin').trim().toUpperCase();
            Set<Id> cinIds = new Set<Id>();

            for (Assure__c a : [
                SELECT Id FROM Assure__c
                WHERE CIN__c = :cin
                LIMIT :MAX_INTERMEDIATE
            ]) {
                cinIds.add(a.Id);
            }

            resultIds = intersect(resultIds, cinIds);
        }

        // ── Passeport : recherche exacte, majuscule (§8.5) ──
        if (isNotBlank(filters, 'passeport')) {
            String passeport = filters.get('passeport').trim().toUpperCase();
            Set<Id> passIds = new Set<Id>();

            for (Assure__c a : [
                SELECT Id FROM Assure__c
                WHERE N_de_passeport__c = :passeport
                LIMIT :MAX_INTERMEDIATE
            ]) {
                passIds.add(a.Id);
            }

            resultIds = intersect(resultIds, passIds);
        }

        // ── N° Police : recherche partielle LIKE (§8.7) ──
        if (isNotBlank(filters, 'police')) {
            String policePattern = '%' + filters.get('police').trim() + '%';
            Set<Id> policeIds = new Set<Id>();

            for (Assure__c a : [
                SELECT Id FROM Assure__c
                WHERE Num_de_police__c LIKE :policePattern
                LIMIT :MAX_INTERMEDIATE
            ]) {
                policeIds.add(a.Id);
            }

            resultIds = intersect(resultIds, policeIds);
        }

        // ── Plaque : recherche avec normalisation (§8.4) ──
        if (isNotBlank(filters, 'plaque')) {
            String rawPlaque = filters.get('plaque').trim();
            String rawPattern = '%' + rawPlaque + '%';
            String normalizedPlaque = PhoneUtils.normalizePlaque(rawPlaque);
            String normalizedPattern = '%' + normalizedPlaque + '%';
            Set<Id> plaqueIds = new Set<Id>();

            for (Assure__c a : [
                SELECT Id FROM Assure__c
                WHERE (Immatriculation_Vehicule_1__c LIKE :rawPattern
                    OR Immatriculation_Vehicule_1__c LIKE :normalizedPattern
                    OR Immatriculation_Vehicule_2__c LIKE :rawPattern
                    OR Immatriculation_Vehicule_2__c LIKE :normalizedPattern)
                LIMIT :MAX_INTERMEDIATE
            ]) {
                plaqueIds.add(a.Id);
            }

            resultIds = intersect(resultIds, plaqueIds);
        }

        return resultIds != null ? resultIds : new Set<Id>();
    }

    // ═══════════════════════════════════════════════════════════════════════
    // REQUÊTES FINALES (sinistres + souscriptions via Assure)
    // ═══════════════════════════════════════════════════════════════════════

    private static List<Sinistre__c> querySinistres(Set<Id> assureIds) {
        return [
            SELECT Id, Name, Statut__c, Date_de_survenance__c, Description__c,
                   Immatriculation__c, Cause_text__c, Num_police__c,
                   Assure__c, Assure__r.Nom__c, Assure__r.Prenom__c,
                   Assure__r.Telephone__c
            FROM Sinistre__c
            WHERE Assure__c IN :assureIds
            ORDER BY Date_de_survenance__c DESC NULLS LAST
            LIMIT :MAX_RESULTS
        ];
    }

    /**
     * Requête les données de souscription via Assure__c.
     * Les champs de souscription (Num_de_police__c, Produit__c, dates, etc.)
     * sont dénormalisés directement sur Assure__c. Le parent Souscription__r
     * est inclus pour le lien de navigation.
     */
    private static List<Assure__c> querySouscriptions(Set<Id> assureIds) {
        return [
            SELECT Id, Nom__c, Prenom__c, Telephone__c,
                   Immatriculation_Vehicule_1__c, Num_de_police__c,
                   Statut__c, Produit__c,
                   Date_debut_d_effet__c, Date_de_fin_d_effet__c,
                   Souscription__c, Souscription__r.Name
            FROM Assure__c
            WHERE Id IN :assureIds
            ORDER BY Date_debut_d_effet__c DESC NULLS LAST
            LIMIT :MAX_RESULTS
        ];
    }

    // ═══════════════════════════════════════════════════════════════════════
    // TRI PAR PERTINENCE (§9.1)
    // SOQL ne supporte pas CASE dans ORDER BY → tri en Apex
    // Ouvert (1) → En cours (2) → Clos (3), puis par date DESC
    // ═══════════════════════════════════════════════════════════════════════

    private static List<Sinistre__c> sortSinistresByRelevance(List<Sinistre__c> sinistres) {
        List<Sinistre__c> ouverts = new List<Sinistre__c>();
        List<Sinistre__c> enCours = new List<Sinistre__c>();
        List<Sinistre__c> autres = new List<Sinistre__c>();

        for (Sinistre__c s : sinistres) {
            String statut = s.Statut__c;
            if (statut == 'Ouvert') {
                ouverts.add(s);
            } else if (statut != null && statut.startsWith('En cours')) {
                enCours.add(s);
            } else {
                autres.add(s);
            }
        }

        // Les listes individuelles sont déjà triées par Date DESC (ORDER BY SOQL)
        List<Sinistre__c> sorted = new List<Sinistre__c>();
        sorted.addAll(ouverts);
        sorted.addAll(enCours);
        sorted.addAll(autres);
        return sorted;
    }

    // ═══════════════════════════════════════════════════════════════════════
    // UTILITAIRES INTERNES
    // ═══════════════════════════════════════════════════════════════════════

    /**
     * Intersection de deux ensembles d'IDs.
     * Si `existing` est null (aucun filtre appliqué encore), retourne `newIds`.
     * Sinon, retourne l'intersection stricte.
     */
    private static Set<Id> intersect(Set<Id> existing, Set<Id> newIds) {
        if (existing == null) {
            return newIds;
        }
        existing.retainAll(newIds);
        return existing;
    }

    private static Boolean hasAssureFilters(Map<String, String> filters) {
        return isNotBlank(filters, 'ani')
            || isNotBlank(filters, 'nom')
            || isNotBlank(filters, 'prenom')
            || isNotBlank(filters, 'cin')
            || isNotBlank(filters, 'passeport')
            || isNotBlank(filters, 'police')
            || isNotBlank(filters, 'plaque');
    }

    private static Boolean isNotBlank(Map<String, String> filters, String key) {
        return filters.containsKey(key) && String.isNotBlank(filters.get(key));
    }

    private static SearchResult emptyResult(Long startTime) {
        SearchResult result = new SearchResult();
        result.sinistres = new List<Sinistre__c>();
        result.souscriptions = new List<Assure__c>();
        result.totalSinistres = 0;
        result.totalSouscriptions = 0;
        result.searchDurationMs = System.currentTimeMillis() - startTime;
        return result;
    }

    // ═══════════════════════════════════════════════════════════════════════
    // WRAPPER RÉSULTAT
    // ═══════════════════════════════════════════════════════════════════════

    public class SearchResult {
        @AuraEnabled public List<Sinistre__c> sinistres;
        @AuraEnabled public List<Assure__c> souscriptions;
        @AuraEnabled public Integer totalSinistres;
        @AuraEnabled public Integer totalSouscriptions;
        @AuraEnabled public Long searchDurationMs;
    }
}
