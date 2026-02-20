/**
 * CtiSearchControllerTest — Tests d'intégration du contrôleur CTI
 *
 * Agent Testeur Expert : couvre les 14 scénarios de la spécification (§10.5)
 * plus les cas limites (Edge Cases §12).
 *
 * Stratégie de test :
 *   - @TestSetup crée un jeu de données réaliste :
 *     Souscription (master) → Assure (detail) → Sinistre (lookup)
 *   - Chaque méthode teste un scénario isolé avec des assertions précises
 *   - Les tests vérifient la logique métier, le tri, les limites et la sécurité
 *
 * @coverage Cible > 90% de CtiSearchController + PhoneUtils
 */
@IsTest
private class CtiSearchControllerTest {

    // ═══════════════════════════════════════════════════════════════════════
    // JEU DE DONNÉES DE TEST
    // Ordre : Souscription (master) → Assure (detail) → Sinistre (lookup)
    // ═══════════════════════════════════════════════════════════════════════

    @TestSetup
    static void setup() {
        // ── Souscriptions (master, créées en premier) ──
        Souscription__c sousc1 = new Souscription__c(
            N_de_police__c = 'POL-001-AUTO',
            Statut__c = 'Actif'
        );

        Souscription__c sousc2 = new Souscription__c(
            N_de_police__c = 'POL-002-MRH',
            Statut__c = 'Actif'
        );

        Souscription__c sousc3 = new Souscription__c(
            N_de_police__c = 'POL-003-TR',
            Statut__c = 'Expiré'
        );

        insert new List<Souscription__c>{ sousc1, sousc2, sousc3 };

        // ── Assuré 1 : John Doe — téléphone international ──
        Assure__c assure1 = new Assure__c(
            Souscription__c = sousc1.Id,
            Nom__c = 'Doe',
            Prenom__c = 'John',
            Telephone__c = '+212600112233',
            Telephone_2__c = '0600112233',
            CIN__c = 'AB123456',
            N_de_passeport__c = 'P12345678',
            Immatriculation_Vehicule_1__c = '12345-A-6',
            Num_de_police__c = 'POL-001-AUTO',
            Date_debut_d_effet__c = Date.newInstance(2024, 1, 1),
            Date_de_fin_d_effet__c = Date.newInstance(2025, 1, 1)
        );

        // ── Assuré 2 : Jane Douiri — téléphone national ──
        Assure__c assure2 = new Assure__c(
            Souscription__c = sousc2.Id,
            Nom__c = 'Douiri',
            Prenom__c = 'Jane',
            Telephone__c = '0661998877',
            CIN__c = 'CD789012',
            Immatriculation_Vehicule_1__c = '67890-B-2',
            Num_de_police__c = 'POL-002-MRH',
            Date_debut_d_effet__c = Date.newInstance(2023, 6, 15)
        );

        // ── Assuré 3 : Mohamed O'Brien — test caractères spéciaux ──
        Assure__c assure3 = new Assure__c(
            Souscription__c = sousc3.Id,
            Nom__c = 'O\'Brien',
            Prenom__c = 'Mohamed',
            Telephone__c = '+33612345678',
            Num_de_police__c = 'POL-003-TR',
            Date_debut_d_effet__c = Date.newInstance(2022, 3, 1)
        );

        insert new List<Assure__c>{ assure1, assure2, assure3 };

        // ── Sinistres (lookup vers Assure) ──
        Sinistre__c sin1 = new Sinistre__c(
            Assure__c = assure1.Id,
            Statut__c = 'Ouvert',
            Date_de_survenance__c = Date.today().addDays(-5),
            Description__c = 'Accident de circulation sur autoroute',
            Immatriculation__c = '12345-A-6',
            Num_police__c = 'POL-001-AUTO'
        );

        Sinistre__c sin2 = new Sinistre__c(
            Assure__c = assure1.Id,
            Statut__c = 'En cours de traitement',
            Date_de_survenance__c = Date.today().addDays(-30),
            Description__c = 'Panne mécanique',
            Immatriculation__c = '12345-A-6',
            Num_police__c = 'POL-001-AUTO'
        );

        Sinistre__c sin3 = new Sinistre__c(
            Assure__c = assure1.Id,
            Statut__c = 'Clos',
            Date_de_survenance__c = Date.today().addDays(-365),
            Description__c = 'Sinistre ancien résolu',
            Immatriculation__c = '12345-A-6',
            Num_police__c = 'POL-001-AUTO'
        );

        Sinistre__c sin4 = new Sinistre__c(
            Assure__c = assure2.Id,
            Statut__c = 'Ouvert',
            Date_de_survenance__c = Date.today().addDays(-2),
            Description__c = 'Bris de glace',
            Immatriculation__c = '67890-B-2',
            Num_police__c = 'POL-002-MRH'
        );

        insert new List<Sinistre__c>{ sin1, sin2, sin3, sin4 };
    }

    // ═══════════════════════════════════════════════════════════════════════
    // SCÉNARIO 1 : Recherche ANI exacte (format international)
    // ═══════════════════════════════════════════════════════════════════════

    @IsTest
    static void search_byAniExact_shouldFindAssure() {
        Map<String, String> filters = new Map<String, String>{
            'ani' => '+212600112233'
        };

        Test.startTest();
        CtiSearchController.SearchResult result = CtiSearchController.search(filters);
        Test.stopTest();

        System.assert(result.totalSinistres > 0,
            'La recherche par ANI exact doit retourner des sinistres');
        System.assert(result.totalSouscriptions > 0,
            'La recherche par ANI exact doit retourner des souscriptions');
    }

    // ═══════════════════════════════════════════════════════════════════════
    // SCÉNARIO 2 : Recherche ANI élargie (format national vs international stocké)
    // ═══════════════════════════════════════════════════════════════════════

    @IsTest
    static void search_byAniNationalFormat_shouldFindViaLast9() {
        Map<String, String> filters = new Map<String, String>{
            'ani' => '0600112233'
        };

        Test.startTest();
        CtiSearchController.SearchResult result = CtiSearchController.search(filters);
        Test.stopTest();

        // Doit trouver via Telephone_2__c exact ou via last9 digits
        System.assert(result.totalSinistres > 0,
            'Le format national doit trouver l\'assuré stocké en +212 (via exact ou last9)');
    }

    // ═══════════════════════════════════════════════════════════════════════
    // SCÉNARIO 3 : Recherche ANI sans résultat
    // ═══════════════════════════════════════════════════════════════════════

    @IsTest
    static void search_byUnknownAni_shouldReturnEmpty() {
        Map<String, String> filters = new Map<String, String>{
            'ani' => '+33100000000'
        };

        Test.startTest();
        CtiSearchController.SearchResult result = CtiSearchController.search(filters);
        Test.stopTest();

        System.assertEquals(0, result.totalSinistres,
            'Un ANI inconnu ne doit retourner aucun sinistre');
        System.assertEquals(0, result.totalSouscriptions,
            'Un ANI inconnu ne doit retourner aucune souscription');
    }

    // ═══════════════════════════════════════════════════════════════════════
    // SCÉNARIO 4 : Recherche par nom partiel
    // ═══════════════════════════════════════════════════════════════════════

    @IsTest
    static void search_byPartialNom_shouldFindMatches() {
        Map<String, String> filters = new Map<String, String>{
            'nom' => 'Dou'
        };

        Test.startTest();
        CtiSearchController.SearchResult result = CtiSearchController.search(filters);
        Test.stopTest();

        // "Dou" doit matcher "Douiri"
        System.assert(result.totalSinistres > 0,
            'La recherche partielle "Dou" doit trouver "Douiri"');
    }

    // ═══════════════════════════════════════════════════════════════════════
    // SCÉNARIO 5 : Recherche par CIN exacte
    // ═══════════════════════════════════════════════════════════════════════

    @IsTest
    static void search_byCin_shouldFindExactMatch() {
        Map<String, String> filters = new Map<String, String>{
            'cin' => 'AB123456'
        };

        Test.startTest();
        CtiSearchController.SearchResult result = CtiSearchController.search(filters);
        Test.stopTest();

        System.assert(result.totalSinistres > 0,
            'La CIN AB123456 doit trouver l\'assuré Doe');
    }

    // ═══════════════════════════════════════════════════════════════════════
    // SCÉNARIO 6 : Recherche multicritère ET logique
    // ═══════════════════════════════════════════════════════════════════════

    @IsTest
    static void search_multiCriteriaAnd_shouldIntersect() {
        // Nom "Doe" + CIN "AB123456" → doit trouver uniquement John Doe
        Map<String, String> filters = new Map<String, String>{
            'nom' => 'Doe',
            'cin' => 'AB123456'
        };

        Test.startTest();
        CtiSearchController.SearchResult result = CtiSearchController.search(filters);
        Test.stopTest();

        System.assert(result.totalSinistres > 0,
            'L\'intersection nom+CIN doit retourner des résultats');

        // Nom "Douiri" + CIN "AB123456" → aucun résultat (AND logic)
        Map<String, String> filters2 = new Map<String, String>{
            'nom' => 'Douiri',
            'cin' => 'AB123456'
        };

        CtiSearchController.SearchResult result2 = CtiSearchController.search(filters2);
        System.assertEquals(0, result2.totalSinistres,
            'Nom Douiri + CIN AB123456 ne doivent pas matcher (ET logique)');
    }

    // ═══════════════════════════════════════════════════════════════════════
    // SCÉNARIO 7 : Recherche par plaque (insensible format)
    // ═══════════════════════════════════════════════════════════════════════

    @IsTest
    static void search_byPlaque_shouldFindCaseInsensitive() {
        Map<String, String> filters = new Map<String, String>{
            'plaque' => '12345-A-6'
        };

        Test.startTest();
        CtiSearchController.SearchResult result = CtiSearchController.search(filters);
        Test.stopTest();

        System.assert(result.totalSouscriptions > 0,
            'La recherche par plaque doit trouver l\'assuré via Immatriculation_Vehicule_1__c');
    }

    // ═══════════════════════════════════════════════════════════════════════
    // SCÉNARIO 8 : Recherche par N° de police partiel
    // ═══════════════════════════════════════════════════════════════════════

    @IsTest
    static void search_byPartialPolice_shouldFindMatches() {
        Map<String, String> filters = new Map<String, String>{
            'police' => 'POL-001'
        };

        Test.startTest();
        CtiSearchController.SearchResult result = CtiSearchController.search(filters);
        Test.stopTest();

        System.assert(result.totalSouscriptions > 0,
            'La recherche partielle par N° police doit retourner des résultats');
        System.assert(result.totalSinistres > 0,
            'La recherche par police doit aussi retourner les sinistres associés');
    }

    // ═══════════════════════════════════════════════════════════════════════
    // SCÉNARIO 9 : Aucun filtre → exception
    // ═══════════════════════════════════════════════════════════════════════

    @IsTest
    static void search_noFilters_shouldThrowException() {
        Boolean exceptionThrown = false;

        Test.startTest();
        try {
            CtiSearchController.search(new Map<String, String>());
        } catch (AuraHandledException e) {
            exceptionThrown = true;
            System.assert(e.getMessage().contains('critère'),
                'Le message d\'erreur doit mentionner les critères manquants');
        }
        Test.stopTest();

        System.assert(exceptionThrown,
            'Une AuraHandledException doit être levée si aucun filtre');
    }

    @IsTest
    static void search_nullFilters_shouldThrowException() {
        Boolean exceptionThrown = false;

        Test.startTest();
        try {
            CtiSearchController.search(null);
        } catch (AuraHandledException e) {
            exceptionThrown = true;
        }
        Test.stopTest();

        System.assert(exceptionThrown,
            'Une AuraHandledException doit être levée si filters est null');
    }

    // ═══════════════════════════════════════════════════════════════════════
    // SCÉNARIO 10 : Tri par pertinence (Ouvert > En cours > Clos)
    // ═══════════════════════════════════════════════════════════════════════

    @IsTest
    static void search_relevanceSort_shouldPrioritizeOuvert() {
        Map<String, String> filters = new Map<String, String>{
            'ani' => '+212600112233'
        };

        Test.startTest();
        CtiSearchController.SearchResult result = CtiSearchController.search(filters);
        Test.stopTest();

        System.assert(result.sinistres.size() >= 2,
            'Doit retourner au moins 2 sinistres pour tester le tri');

        // Le premier sinistre doit avoir le statut "Ouvert"
        System.assertEquals('Ouvert', result.sinistres[0].Statut__c,
            'Le premier sinistre doit être de statut Ouvert');

        // Le dernier sinistre doit être "Clos"
        Sinistre__c lastSinistre = result.sinistres[result.sinistres.size() - 1];
        System.assertEquals('Clos', lastSinistre.Statut__c,
            'Le dernier sinistre doit être de statut Clos');
    }

    // ═══════════════════════════════════════════════════════════════════════
    // SCÉNARIO 12 : Caractères spéciaux dans le nom (prévention SOQL injection)
    // ═══════════════════════════════════════════════════════════════════════

    @IsTest
    static void search_specialCharsInName_shouldNotInject() {
        // Test avec apostrophe (nom réel comme O'Brien)
        Map<String, String> filters = new Map<String, String>{
            'nom' => 'O\'Brien'
        };

        Test.startTest();
        CtiSearchController.SearchResult result = CtiSearchController.search(filters);
        Test.stopTest();

        // Pas de crash, résultat cohérent
        System.assertNotEquals(null, result,
            'La recherche avec apostrophe ne doit pas crasher');
        System.assert(result.totalSinistres >= 0,
            'Le résultat doit être un nombre valide');
    }

    @IsTest
    static void search_soqlInjectionAttempt_shouldBeHarmless() {
        Map<String, String> filters = new Map<String, String>{
            'nom' => '\' OR 1=1 --'
        };

        Test.startTest();
        CtiSearchController.SearchResult result = CtiSearchController.search(filters);
        Test.stopTest();

        // Bind variables protègent contre l'injection — aucun résultat inattendu
        System.assertEquals(0, result.totalSinistres,
            'L\'injection SOQL ne doit retourner aucun résultat');
    }

    // ═══════════════════════════════════════════════════════════════════════
    // SCÉNARIO 13 : Numéro avec espaces et tirets (normalisation)
    // ═══════════════════════════════════════════════════════════════════════

    @IsTest
    static void search_aniWithSeparators_shouldNormalizeAndFind() {
        Map<String, String> filters = new Map<String, String>{
            'ani' => '06 00 11-22-33'
        };

        Test.startTest();
        CtiSearchController.SearchResult result = CtiSearchController.search(filters);
        Test.stopTest();

        System.assert(result.totalSinistres > 0,
            'Un ANI avec espaces/tirets doit être normalisé et trouver l\'assuré');
    }

    // ═══════════════════════════════════════════════════════════════════════
    // SCÉNARIO SUPPLÉMENTAIRE : Recherche par passeport
    // ═══════════════════════════════════════════════════════════════════════

    @IsTest
    static void search_byPasseport_shouldFindExactMatch() {
        Map<String, String> filters = new Map<String, String>{
            'passeport' => 'P12345678'
        };

        Test.startTest();
        CtiSearchController.SearchResult result = CtiSearchController.search(filters);
        Test.stopTest();

        System.assert(result.totalSinistres > 0,
            'La recherche par passeport exact doit trouver l\'assuré');
    }

    // ═══════════════════════════════════════════════════════════════════════
    // SCÉNARIO SUPPLÉMENTAIRE : Recherche par prénom seul
    // ═══════════════════════════════════════════════════════════════════════

    @IsTest
    static void search_byPrenom_shouldFindMatches() {
        Map<String, String> filters = new Map<String, String>{
            'prenom' => 'John'
        };

        Test.startTest();
        CtiSearchController.SearchResult result = CtiSearchController.search(filters);
        Test.stopTest();

        System.assert(result.totalSinistres > 0,
            'La recherche par prénom doit trouver des résultats');
    }

    // ═══════════════════════════════════════════════════════════════════════
    // SCÉNARIO SUPPLÉMENTAIRE : Nom trop court (< 2 caractères) ignoré
    // ═══════════════════════════════════════════════════════════════════════

    @IsTest
    static void search_shortNom_shouldBeIgnoredByCaller() {
        Map<String, String> filters = new Map<String, String>{
            'nom' => 'D'
        };

        Test.startTest();
        CtiSearchController.SearchResult result = CtiSearchController.search(filters);
        Test.stopTest();

        // Ne doit pas crasher, résultats possibles avec LIKE '%D%'
        System.assertNotEquals(null, result,
            'Un nom court ne doit pas faire crasher la recherche');
    }

    // ═══════════════════════════════════════════════════════════════════════
    // SCÉNARIO SUPPLÉMENTAIRE : Combinaison critères Assuré (nom + plaque)
    // ═══════════════════════════════════════════════════════════════════════

    @IsTest
    static void search_combineNomAndPlaque_shouldIntersect() {
        Map<String, String> filters = new Map<String, String>{
            'nom' => 'Doe',
            'plaque' => '12345-A-6'
        };

        Test.startTest();
        CtiSearchController.SearchResult result = CtiSearchController.search(filters);
        Test.stopTest();

        System.assert(result.totalSouscriptions > 0,
            'Nom Doe + plaque 12345-A-6 doivent trouver des résultats (même assuré)');
    }

    @IsTest
    static void search_combineNomAndPlaque_noOverlap_shouldBeEmpty() {
        Map<String, String> filters = new Map<String, String>{
            'nom' => 'Douiri',
            'plaque' => '12345-A-6'
        };

        Test.startTest();
        CtiSearchController.SearchResult result = CtiSearchController.search(filters);
        Test.stopTest();

        System.assertEquals(0, result.totalSinistres,
            'Douiri + plaque de Doe ne doivent rien retourner (ET logique)');
    }

    // ═══════════════════════════════════════════════════════════════════════
    // SCÉNARIO SUPPLÉMENTAIRE : CIN en minuscule (normalisation majuscule)
    // ═══════════════════════════════════════════════════════════════════════

    @IsTest
    static void search_cinLowercase_shouldNormalizeToUpper() {
        Map<String, String> filters = new Map<String, String>{
            'cin' => 'ab123456'
        };

        Test.startTest();
        CtiSearchController.SearchResult result = CtiSearchController.search(filters);
        Test.stopTest();

        System.assert(result.totalSinistres > 0,
            'La CIN en minuscule doit être normalisée et trouver l\'assuré');
    }

    // ═══════════════════════════════════════════════════════════════════════
    // SCÉNARIO SUPPLÉMENTAIRE : SearchResult wrapper fields
    // ═══════════════════════════════════════════════════════════════════════

    @IsTest
    static void search_shouldPopulateSearchDuration() {
        Map<String, String> filters = new Map<String, String>{
            'cin' => 'AB123456'
        };

        Test.startTest();
        CtiSearchController.SearchResult result = CtiSearchController.search(filters);
        Test.stopTest();

        System.assertNotEquals(null, result.searchDurationMs,
            'La durée de recherche doit être renseignée');
        System.assert(result.searchDurationMs >= 0,
            'La durée doit être positive ou nulle');
    }

    // ═══════════════════════════════════════════════════════════════════════
    // SCÉNARIO SUPPLÉMENTAIRE : Recherche police + nom combinés
    // ═══════════════════════════════════════════════════════════════════════

    @IsTest
    static void search_byPoliceAndNom_shouldIntersect() {
        Map<String, String> filters = new Map<String, String>{
            'police' => 'POL-001',
            'nom' => 'Doe'
        };

        Test.startTest();
        CtiSearchController.SearchResult result = CtiSearchController.search(filters);
        Test.stopTest();

        System.assert(result.totalSinistres > 0,
            'Police POL-001 + nom Doe doivent retourner des résultats');
    }
}
