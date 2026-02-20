# Spécification Fonctionnelle — Composant LWC `ctiLanding`

## Résumé en une phrase

Composant Lightning Web Component (LWC) servant de page d'atterrissage lors de la prise d'appel sur One-X Agent, affichant automatiquement les résultats de recherche par ANI et permettant une recherche manuelle multicritère sur les sinistres et souscriptions.

---

## Table des matières

- [1. Contexte et problème](#1-contexte-et-problème)
- [2. Objectifs et non-objectifs](#2-objectifs-et-non-objectifs)
- [3. Contraintes techniques](#3-contraintes-techniques)
- [4. Modèle de données](#4-modèle-de-données)
- [5. Architecture du composant](#5-architecture-du-composant)
- [6. Spécification de l'URL et paramètres](#6-spécification-de-lurl-et-paramètres)
- [7. Comportement détaillé](#7-comportement-détaillé)
- [8. Spécification des filtres de recherche](#8-spécification-des-filtres-de-recherche)
- [9. Spécification de l'affichage des résultats](#9-spécification-de-laffichage-des-résultats)
- [10. Logique Apex Controller](#10-logique-apex-controller)
- [11. Gestion des états et erreurs](#11-gestion-des-états-et-erreurs)
- [12. Cas limites (Edge Cases)](#12-cas-limites-edge-cases)
- [13. Critères d'acceptation](#13-critères-dacceptation)
- [14. Structure des fichiers](#14-structure-des-fichiers)
- [15. Annexes — Maquettes textuelles](#15-annexes--maquettes-textuelles)

---

## 1. Contexte et problème

### Situation actuelle

Quand un Chargé d'Assistance (CDA) prend un appel sur le softphone One-X Agent, il n'a aucun lien automatique vers Salesforce. Il doit manuellement copier le numéro appelant, ouvrir Salesforce, chercher le client, trouver le sinistre — ce qui prend 30 à 60 secondes par appel et génère des erreurs.

### Solution

Le téléphone One-X Agent est configuré pour ouvrir automatiquement une URL Salesforce au décrochage d'un appel. Cette URL pointe vers une **page Lightning** qui héberge le composant `ctiLanding`. Le composant reçoit les paramètres de l'appel (numéro appelant, UCID, VDN, etc.) via l'URL, effectue automatiquement une recherche, et affiche les résultats.

Le même composant est aussi accessible **manuellement** (via un onglet dans la navigation Salesforce) pour rechercher un sinistre ou une souscription sans contexte d'appel.

### Deux modes d'utilisation

| Mode | Déclencheur | Paramètres URL | Recherche auto |
|------|-------------|----------------|----------------|
| **Appel entrant** | One-X ouvre l'URL au décrochage | `ani`, `ucid`, `vdn`, `uui`, `canal` | Oui, immédiate sur ANI |
| **Manuel** | L'agent ouvre l'onglet CTI Landing | Aucun | Non, l'agent saisit ses critères |

---

## 2. Objectifs et non-objectifs

### Objectifs (ce que fait ce composant)

1. Recevoir et parser les paramètres URL injectés par One-X Agent
2. Effectuer une recherche automatique sur le numéro appelant (ANI) dès le chargement
3. Permettre la recherche manuelle multicritère (nom, prénom, police, CIN, passeport, plaque, numéro appelant, numéro appelé)
4. Afficher les sinistres correspondants dans un tableau trié par pertinence
5. Afficher les souscriptions (polices) correspondantes dans un second tableau
6. Permettre la navigation vers la fiche sinistre ou souscription en un clic
7. Afficher les métadonnées de l'appel en cours (ANI, VDN, UCID, canal) dans un bandeau contextuel
8. Fonctionner aussi bien en mode appel (avec paramètres URL) qu'en mode manuel (sans paramètres)

### Non-objectifs (ce que ce composant ne fait PAS)

- Ne crée pas la Task d'appel (c'est le T-Server qui le fait via l'API Apex REST)
- Ne rattache pas l'appel au sinistre (c'est le rôle du composant `ctiLinkCall` dans l'utility bar ou sur la page sinistre)
- N'affiche pas le timer d'appel en cours (c'est le rôle de `ctiUtilityBar`)
- Ne gère pas le Click-to-Call sortant (c'est `ctiClickToCall`)
- Ne gère pas le workflow opt-in WhatsApp

---

## 3. Contraintes techniques

### Licence Salesforce

- **Platform Starter** : pas d'Open CTI natif, pas de nouveaux objets custom
- Le composant LWC est hébergé sur une **Lightning Page** (App Page) accessible via un onglet custom ou une URL directe

### Performance

- La recherche doit retourner des résultats en **< 2 secondes** (P95)
- Le composant doit être fonctionnel en **< 3 secondes** après ouverture de l'URL (incluant le chargement de la page Lightning)

### Sécurité

- Tous les paramètres URL doivent être **sanitisés** côté LWC avant toute utilisation (prévention XSS)
- Les requêtes Apex respectent les **FLS** (Field-Level Security) et **CRUD** permissions
- Pas de requêtes SOQL dynamiques construites par concaténation de chaînes (prévention injection SOQL)

### Navigateur

- Le composant est ouvert dans le navigateur par défaut de l'agent (Chrome recommandé)
- One-X Agent ouvre un nouvel onglet ou remplace l'onglet existant (configurable côté One-X)

---

## 4. Modèle de données

### Objets interrogés

```
┌─────────────────────┐       ┌─────────────────────┐
│   Assure__c         │       │   Sinistre__c        │
│                     │       │                      │
│ Name                │──1:N──│ Name (Réf sinistre)  │
│ Prenom__c           │       │ Statut__c            │
│ Nom__c              │       │ Date_Sinistre__c     │
│ CIN__c              │       │ Description__c       │
│ Passeport__c        │       │ Vehicule__c          │
│ Phone               │       │ Assure__c (Lookup)   │
│ MobilePhone         │       │ Souscription__c (Lk) │
│ OtherPhone          │       │ ...                  │
│ WhatsApp_Optin__c   │       └─────────────────────-┘
└─────────────────────┘
         │
         │ 1:N
         ▼
┌─────────────────────┐
│  Souscription__c    │
│  (= Police)         │
│                     │
│ Name (N° police)    │
│ Assure__c (Lookup)  │
│ Statut__c           │
│ Date_Effet__c       │
│ Date_Echeance__c    │
│ Produit__c          │
│ Plaque__c           │
│ ...                 │
└─────────────────────┘
```

> **Note** : Les noms d'API exacts des objets et champs peuvent varier selon l'org. Les noms ci-dessus sont des conventions. Le développeur devra vérifier les noms réels dans l'org et adapter le code Apex en conséquence. Si un objet n'existe pas (ex: `Souscription__c` est en réalité un autre nom), adapter la requête.

### Champs utilisés pour la recherche

| Critère de recherche | Objet(s) cible(s) | Champ(s) API | Type de recherche |
|---|---|---|---|
| Numéro appelant (ANI) | `Assure__c` | `Phone`, `MobilePhone`, `OtherPhone` | Exact puis élargi (derniers 9 digits) |
| Numéro appelé (DNIS) | — | Affiché dans le bandeau, pas utilisé pour recherche directe | — |
| Nom | `Assure__c` | `Nom__c` | LIKE '%value%' (insensible casse) |
| Prénom | `Assure__c` | `Prenom__c` | LIKE '%value%' |
| N° de police | `Souscription__c` | `Name` | Exact ou LIKE '%value%' |
| CIN | `Assure__c` | `CIN__c` | Exact |
| Passeport | `Assure__c` | `Passeport__c` | Exact |
| Plaque d'immatriculation | `Souscription__c` | `Plaque__c` | Recherche intelligente (voir §8) |

---

## 5. Architecture du composant

### Arborescence des fichiers

```
force-app/main/default/
├── lwc/
│   └── ctiLanding/
│       ├── ctiLanding.html
│       ├── ctiLanding.js
│       ├── ctiLanding.css
│       └── ctiLanding.js-meta.xml
├── classes/
│   ├── CtiSearchController.cls
│   ├── CtiSearchControllerTest.cls
│   └── PhoneUtils.cls
└── flexipages/
    └── CTI_Landing.flexipage-meta.xml
```

### Décomposition interne du template HTML

Le composant est un **composant unique** (pas de sous-composants) structuré en zones :

```
┌─────────────────────────────────────────────────────────────┐
│  ZONE A — Bandeau contextuel appel (visible si params URL)  │
│  [Badge canal] ANI: +212600... | UCID: 0000123... | VDN: 8001│
└─────────────────────────────────────────────────────────────┘
┌─────────────────────────────────────────────────────────────┐
│  ZONE B — Filtres de recherche                              │
│                                                             │
│  [Numéro appelant] [Numéro appelé]  [Nom]  [Prénom]        │
│  [N° Police]  [CIN]  [Passeport]  [Plaque immatriculation]  │
│                                                             │
│  [🔍 Rechercher]  [↺ Réinitialiser]                         │
└─────────────────────────────────────────────────────────────┘
┌─────────────────────────────────────────────────────────────┐
│  ZONE C — Résultats Sinistres                               │
│  "X sinistre(s) trouvé(s)"                                  │
│  ┌─────────────────────────────────────────────────────────┐│
│  │ Réf.   │ Statut │ Date    │ Assuré    │ Véhicule │ ... ││
│  │ SIN001 │ Ouvert │ 15/02   │ Doe John  │ AB-123   │     ││
│  │ SIN002 │ Ouvert │ 10/01   │ Doe John  │ CD-456   │     ││
│  └─────────────────────────────────────────────────────────┘│
└─────────────────────────────────────────────────────────────┘
┌─────────────────────────────────────────────────────────────┐
│  ZONE D — Résultats Souscriptions (Polices)                 │
│  "X souscription(s) trouvée(s)"                             │
│  ┌─────────────────────────────────────────────────────────┐│
│  │ N° Police │ Assuré    │ Produit  │ Statut │ Plaque     ││
│  │ POL-001   │ Doe John  │ Auto     │ Actif  │ AB-123-CD  ││
│  └─────────────────────────────────────────────────────────┘│
└─────────────────────────────────────────────────────────────┘
```

---

## 6. Spécification de l'URL et paramètres

### Format URL One-X

```
https://{salesforce-domain}/lightning/n/CTI_Landing?ani={ani}&ucid={ucid}&vdn={vdn}&uui={uui}&canal={canal}
```

### Configuration One-X Agent

Dans la configuration One-X Agent, l'URL d'action à configurer est :

```
https://{sf-domain}/lightning/n/CTI_Landing?ani=$ANI$&ucid=$UCID$&vdn=$VDN$&uui=$UUI$&canal=$CANAL$
```

Les variables `$ANI$`, `$UCID$`, `$VDN$`, `$UUI$` sont des macros One-X remplacées dynamiquement par les valeurs de l'appel en cours. Le `$CANAL$` est injecté par le T-Server dans les données UUI ou déduit du VDN côté T-Server (voir note ci-dessous).

> **Note sur le paramètre `canal`** : Le paramètre `canal` (valeurs : `pstn` ou `whatsapp`) peut être transmis de deux façons selon la configuration :
> - **Option A** : Déduit du VDN dans le T-Server qui encode le canal dans l'URL One-X
> - **Option B** : Inclus dans l'UUI par le T-Server (ex: `CANAL=whatsapp;CUSTOMERID=12345`)
> - **Option C** : Le LWC déduit le canal du VDN en utilisant un mapping stocké dans un Custom Metadata `CTI_VDN_Config__mdt`
>
> Le choix dépend de la configuration Avaya. Le LWC doit supporter les 3 options avec fallback : paramètre URL `canal` → parsing UUI → mapping VDN → défaut `pstn`.

### Tableau des paramètres

| Paramètre | Type | Obligatoire | Valeurs possibles | Exemple | Sanitisation |
|-----------|------|-------------|-------------------|---------|--------------|
| `ani` | String | Oui (mode appel) | Numéro E.164 ou format national | `+212600000000`, `0600000000` | Strip tout sauf `+0-9`. Max 30 chars. |
| `ucid` | String | Oui (mode appel) | 20 digits décimaux | `00001234561234567890` | Strip tout sauf `0-9`. Exactement 20 chars ou vide. |
| `vdn` | String | Non | Numéro VDN (4-10 digits) | `8001`, `8010` | Strip tout sauf `0-9`. Max 10 chars. |
| `uui` | String | Non | Données IVR encodées | `CUSTOMERID=12345` | Strip `<`, `>`, `"`, `'`. Max 96 chars. |
| `canal` | String | Non | `pstn`, `whatsapp` | `whatsapp` | Valeurs autorisées uniquement. Défaut: `pstn`. |

### Parsing des paramètres dans le LWC

```javascript
import { LightningElement, wire } from 'lwc';
import { CurrentPageReference } from 'lightning/navigation';

export default class CtiLanding extends LightningElement {
    // Propriétés appel
    ani = '';
    ucid = '';
    vdn = '';
    uui = '';
    canal = 'pstn';
    
    // Mode
    isCallMode = false; // true si paramètres URL présents

    @wire(CurrentPageReference)
    handlePageReference(pageRef) {
        if (pageRef && pageRef.state) {
            const s = pageRef.state;
            this.ani = this.sanitizePhone(s.ani || '');
            this.ucid = this.sanitizeUcid(s.ucid || '');
            this.vdn = this.sanitizeDigits(s.vdn || '', 10);
            this.uui = this.sanitizeText(s.uui || '', 96);
            this.canal = this.resolveCanal(s.canal, this.uui, this.vdn);

            this.isCallMode = this.ani.length > 0;

            if (this.isCallMode) {
                // Pré-remplir le filtre numéro appelant et lancer la recherche
                this.filterAni = this.ani;
                this.executeSearch();
            }
        }
    }
}
```

---

## 7. Comportement détaillé

### 7.1 Chargement initial — Mode appel (paramètres URL présents)

**Séquence :**

```
One-X décroche → ouvre URL → page Lightning charge → LWC connectedCallback →
@wire CurrentPageReference → parse params → sanitise → pré-remplit filtre ANI →
lance recherche auto → affiche spinner → reçoit résultats → affiche tableaux
```

**Détail pas à pas :**

1. Le `@wire(CurrentPageReference)` se déclenche avec les paramètres URL
2. Le composant détecte la présence de `ani` → bascule en `isCallMode = true`
3. La **Zone A** (bandeau contextuel) s'affiche avec les métadonnées de l'appel
4. Le champ "Numéro appelant" dans la Zone B est **pré-rempli** avec l'ANI
5. La recherche se lance **immédiatement** et automatiquement (pas besoin de cliquer sur Rechercher)
6. Un **spinner** s'affiche dans les Zones C et D pendant le chargement
7. Les résultats s'affichent dans les tableaux
8. Si aucun résultat : message explicite + les champs de recherche restent actifs pour une recherche manuelle

### 7.2 Chargement initial — Mode manuel (pas de paramètres URL)

**Séquence :**

```
Agent ouvre onglet CTI Landing → page charge → LWC connectedCallback →
@wire CurrentPageReference → pas de params → mode manuel →
Zone A masquée → filtres vides → pas de recherche auto → agent saisit critères
```

**Détail :**

1. Le `@wire` ne détecte pas de paramètre `ani` → `isCallMode = false`
2. La **Zone A** (bandeau appel) est **masquée** (`template:if`)
3. Tous les champs de la Zone B sont **vides**
4. Les Zones C et D affichent un message : *"Saisissez des critères de recherche pour commencer"*
5. L'agent saisit ses critères, clique sur Rechercher

### 7.3 Recherche manuelle (les deux modes)

**Séquence :**

```
Agent saisit/modifie critères → clique Rechercher (ou touche Entrée) →
validation côté LWC → appel Apex → spinner → résultats → affichage
```

**Règles :**

1. **Au moins un critère** doit être renseigné pour pouvoir lancer la recherche. Le bouton Rechercher est désactivé si tous les champs sont vides.
2. La recherche est déclenchée par :
   - Clic sur le bouton **Rechercher**
   - Touche **Entrée** dans n'importe quel champ de filtre
3. **Pas de recherche temps réel au fil de la frappe** (contrairement à ce qui avait été envisagé initialement). Raison : les requêtes multicritères sur plusieurs objets sont trop lourdes pour du live search. Le debounce 300ms s'applique uniquement au mode appel (recherche auto initiale sur ANI).
4. Le bouton **Réinitialiser** vide tous les filtres et les résultats. En mode appel, il conserve le bandeau contextuel (Zone A) mais vide les filtres et résultats.

### 7.4 Navigation vers une fiche

- **Clic sur une ligne sinistre** : Navigation vers la page du sinistre (`NavigationMixin.Navigate` avec `recordId`)
- **Clic sur une ligne souscription** : Navigation vers la page de la souscription
- **Clic sur le nom de l'assuré** (dans les résultats) : Navigation vers la fiche assuré
- La navigation ouvre dans le **même onglet de travail** (workspace tab) ou un nouvel onglet selon la config de l'App (Standard Navigation vs Console Navigation)

---

## 8. Spécification des filtres de recherche

### 8.1 Liste des filtres

| # | Label affiché | Propriété JS | Type HTML | Placeholder | Taille grille |
|---|---------------|-------------|-----------|-------------|---------------|
| 1 | Numéro appelant | `filterAni` | `lightning-input` type="tel" | `+212600000000` | `slds-col slds-size_1-of-4` |
| 2 | Numéro appelé | `filterDnis` | `lightning-input` type="tel" | `0522000000` | `slds-col slds-size_1-of-4` |
| 3 | Nom | `filterNom` | `lightning-input` type="text" | `Nom de famille` | `slds-col slds-size_1-of-4` |
| 4 | Prénom | `filterPrenom` | `lightning-input` type="text" | `Prénom` | `slds-col slds-size_1-of-4` |
| 5 | N° de police | `filterPolice` | `lightning-input` type="text" | `POL-XXXXXX` | `slds-col slds-size_1-of-4` |
| 6 | CIN | `filterCin` | `lightning-input` type="text" | `XX000000` | `slds-col slds-size_1-of-4` |
| 7 | Passeport | `filterPasseport` | `lightning-input` type="text" | `N° passeport` | `slds-col slds-size_1-of-4` |
| 8 | Plaque immatriculation | `filterPlaque` | `lightning-input` type="text" | `12345-A-6` | `slds-col slds-size_1-of-4` |

**Disposition** : 2 lignes de 4 colonnes (grille SLDS responsive). Sur mobile/tablette : empile en 1 colonne.

### 8.2 Logique de recherche par filtre

La recherche fonctionne en **ET logique** entre les filtres renseignés. Seuls les filtres non vides sont inclus dans la requête.

```
Résultats = (filtre ANI OU rien) 
        ET (filtre Nom OU rien) 
        ET (filtre Prénom OU rien) 
        ET (filtre CIN OU rien)
        ET (filtre Passeport OU rien)
        ET (filtre Police OU rien)
        ET (filtre Plaque OU rien)
```

### 8.3 Recherche par numéro de téléphone (ANI) — Recherche intelligente

La recherche par numéro est la plus critique (mode appel). Elle doit supporter les variations de format.

**Algorithme :**

```
1. Normaliser le numéro saisi :
   - Retirer tous les caractères non numériques sauf le '+'
   - Retirer les espaces, tirets, parenthèses, points
   - Exemples : "+212 600-00 00 00" → "+212600000000"
                "06.00.00.00.00"   → "0600000000"

2. Recherche exacte :
   - WHERE Phone = :normalized 
      OR MobilePhone = :normalized 
      OR OtherPhone = :normalized

3. Si aucun résultat ET numéro > 9 caractères :
   - Extraire les 9 derniers chiffres (pour ignorer l'indicatif pays)
   - WHERE Phone LIKE '%{last9}' 
      OR MobilePhone LIKE '%{last9}' 
      OR OtherPhone LIKE '%{last9}'

4. Retourner les résultats (max 50)
```

> **Pourquoi les 9 derniers chiffres ?** Le même client peut être enregistré avec `+212600000000` (international), `0600000000` (national), ou `00212600000000` (international avec 00). Les 9 derniers chiffres sont le dénominateur commun.

### 8.4 Recherche par plaque d'immatriculation — Recherche intelligente

Les plaques marocaines ont des formats variés et les agents les saisissent de manière inconsistante.

**Formats courants :**
- Nouveau format : `12345-A-6` ou `12345-أ-6`
- Ancien format : `12345-6` ou `A-12345`
- Saisie agent : `12345A6`, `12345 A 6`, `12345-a-6`, etc.

**Algorithme :**

```
1. Normaliser la plaque saisie :
   - Mettre en majuscule
   - Retirer tous les séparateurs (espaces, tirets, points, /)
   - Résultat : chaîne alphanumérique pure
   - Exemple : "12345-a-6" → "12345A6"

2. Rechercher avec LIKE sur la plaque normalisée :
   - Normaliser aussi la plaque en base (même algorithme côté SOQL via formula field 
     ou normalisation dans la clause WHERE)
   - OU : créer un champ formula Plaque_Normalized__c sur Souscription__c qui stocke 
     la version normalisée (RECOMMANDÉ pour performance)

3. Fallback : si pas de champ normalisé, rechercher avec LIKE sur 
   la chaîne de chiffres extraite de la plaque
```

> **Recommandation** : Créer un champ formula `Plaque_Normalized__c` sur `Souscription__c` = `UPPER(SUBSTITUTE(SUBSTITUTE(SUBSTITUTE(Plaque__c, "-", ""), " ", ""), "/", ""))`. Indexer ce champ. La recherche LWC normalise côté client et compare avec ce champ.

### 8.5 Recherche par CIN / Passeport — Recherche exacte

Ces identifiants sont des clés uniques. La recherche est **exacte** (pas de LIKE) pour des raisons de performance et de précision. Le CIN et le passeport sont traités en **majuscules** avant recherche (normalisation).

### 8.6 Recherche par Nom / Prénom — Recherche partielle

- Recherche `LIKE '%value%'` (contient)
- **Insensible à la casse** (SOQL est naturellement case-insensitive sur les clauses LIKE)
- Minimum 2 caractères requis pour déclencher la recherche sur nom/prénom (éviter les résultats trop larges)

### 8.7 Recherche par N° de police — Recherche exacte ou partielle

- Si la saisie contient un format complet (ex: `POL-2026-00123`) : recherche **exacte**
- Si la saisie est partielle (ex: `00123`) : recherche `LIKE '%value%'`
- Le N° de police est le champ `Name` de `Souscription__c`

---

## 9. Spécification de l'affichage des résultats

### 9.1 Tableau des sinistres (Zone C)

**Composant** : `lightning-datatable`

| # | Label colonne | Champ API | Type colonne | Sortable | Largeur |
|---|---------------|-----------|--------------|----------|---------|
| 1 | Réf. Sinistre | `Name` | `url` (lien vers fiche) | Oui | 120px |
| 2 | Statut | `Statut__c` | `text` avec badge CSS | Oui | 100px |
| 3 | Date sinistre | `Date_Sinistre__c` | `date` (format `dd/MM/yyyy`) | Oui (défaut desc) | 110px |
| 4 | Assuré | `Assure__r.Name` | `url` (lien vers fiche assuré) | Oui | 150px |
| 5 | Prénom | `Assure__r.Prenom__c` | `text` | Non | 100px |
| 6 | Téléphone | `Assure__r.Phone` | `phone` | Non | 120px |
| 7 | Véhicule / Plaque | `Vehicule__c` ou `Souscription__r.Plaque__c` | `text` | Non | 120px |
| 8 | Description | `Description__c` | `text` (troncature 80 chars) | Non | flex |

**Tri par défaut** : Date sinistre décroissante.

**Tri de pertinence** (en mode appel, quand la recherche est sur ANI) :
1. Sinistres avec statut **Ouvert** en premier
2. Puis sinistres **En cours de traitement**
3. Puis sinistres **Clos** en dernier
4. Au sein de chaque groupe : date sinistre décroissante

**Nombre max de lignes** : 50. Si plus de 50 résultats, afficher un message : *"50 premiers résultats affichés. Affinez vos critères de recherche."*

### 9.2 Tableau des souscriptions (Zone D)

**Composant** : `lightning-datatable`

| # | Label colonne | Champ API | Type colonne | Sortable | Largeur |
|---|---------------|-----------|--------------|----------|---------|
| 1 | N° Police | `Name` | `url` (lien vers fiche) | Oui | 130px |
| 2 | Assuré | `Assure__r.Name` | `url` (lien vers fiche assuré) | Oui | 150px |
| 3 | Produit | `Produit__c` | `text` | Oui | 120px |
| 4 | Statut | `Statut__c` | `text` avec badge CSS | Oui | 100px |
| 5 | Date effet | `Date_Effet__c` | `date` (`dd/MM/yyyy`) | Oui | 100px |
| 6 | Échéance | `Date_Echeance__c` | `date` | Non | 100px |
| 7 | Plaque | `Plaque__c` | `text` | Non | 120px |
| 8 | Tél. assuré | `Assure__r.Phone` | `phone` | Non | 120px |

**Tri par défaut** : Statut `Actif` en premier, puis date effet décroissante.

### 9.3 Badges de statut (CSS)

```css
/* Sinistres */
.status-ouvert     { background: #d4edda; color: #155724; }  /* vert */
.status-en-cours   { background: #fff3cd; color: #856404; }  /* jaune */
.status-clos       { background: #e2e3e5; color: #383d41; }  /* gris */

/* Souscriptions */
.status-actif      { background: #d4edda; color: #155724; }  /* vert */
.status-expire     { background: #f8d7da; color: #721c24; }  /* rouge */
.status-resilie    { background: #e2e3e5; color: #383d41; }  /* gris */

/* Canal appel (Zone A) */
.badge-pstn        { background: #0070d2; color: #fff; }     /* bleu SF */
.badge-whatsapp    { background: #25D366; color: #fff; }     /* vert WA */
```

---

## 10. Logique Apex Controller

### 10.1 Classe `CtiSearchController`

```java
public with sharing class CtiSearchController {

    /**
     * Recherche multicritère sinistres + souscriptions.
     * Appelé par le LWC ctiLanding.
     * 
     * @param filters Map<String, String> des filtres non vides
     *   Clés possibles : ani, nom, prenom, cin, passeport, police, plaque
     * @return SearchResult wrapper avec sinistres et souscriptions
     */
    @AuraEnabled
    public static SearchResult search(Map<String, String> filters) {
        // 1. Trouver les Assurés correspondants aux critères directs
        // 2. Trouver les Souscriptions correspondantes (police, plaque)
        // 3. Fusionner les IDs d'assurés
        // 4. Requêter les sinistres pour ces assurés
        // 5. Retourner le tout
    }
}
```

### 10.2 Algorithme détaillé de recherche

```
ENTRÉE : filters = { ani?, nom?, prenom?, cin?, passeport?, police?, plaque? }
SORTIE : { sinistres[], souscriptions[], assures[] }

ÉTAPE 1 — Identifier les Assurés

  assureIds = Set<Id>()

  SI filters.ani non vide :
    normalized = PhoneUtils.normalize(filters.ani)
    last9 = extraire derniers 9 chiffres
    
    // Recherche exacte
    assures = [SELECT Id FROM Assure__c 
               WHERE Phone = :normalized 
               OR MobilePhone = :normalized 
               OR OtherPhone = :normalized]
    
    SI assures vide ET normalized.length > 9 :
      // Recherche élargie
      assures = [SELECT Id FROM Assure__c 
                 WHERE Phone LIKE :'%' + last9
                 OR MobilePhone LIKE :'%' + last9 
                 OR OtherPhone LIKE :'%' + last9]
    
    assureIds.addAll(assures → Id)

  SI filters.nom non vide (>= 2 chars) :
    assures = [SELECT Id FROM Assure__c WHERE Nom__c LIKE :'%' + filters.nom + '%']
    SI assureIds non vide : assureIds = intersection(assureIds, assures→Id)
    SINON : assureIds.addAll(assures→Id)

  SI filters.prenom non vide (>= 2 chars) :
    (même logique intersection)

  SI filters.cin non vide :
    assures = [SELECT Id FROM Assure__c WHERE CIN__c = :filters.cin.toUpperCase()]
    SI assureIds non vide : assureIds = intersection(assureIds, assures→Id)
    SINON : assureIds.addAll(assures→Id)

  SI filters.passeport non vide :
    (même logique, recherche exacte sur Passeport__c)


ÉTAPE 2 — Identifier les Souscriptions

  souscriptionAssureIds = Set<Id>()

  SI filters.police non vide :
    sousc = [SELECT Id, Assure__c FROM Souscription__c 
             WHERE Name LIKE :'%' + filters.police + '%']
    souscriptionAssureIds.addAll(sousc → Assure__c)

  SI filters.plaque non vide :
    plaqNorm = normaliserPlaque(filters.plaque)
    sousc = [SELECT Id, Assure__c FROM Souscription__c 
             WHERE Plaque_Normalized__c LIKE :'%' + plaqNorm + '%']
    souscriptionAssureIds.addAll(sousc → Assure__c)

  SI souscriptionAssureIds non vide :
    SI assureIds non vide : assureIds = intersection(assureIds, souscriptionAssureIds)
    SINON : assureIds = souscriptionAssureIds


ÉTAPE 3 — Requêter les résultats finaux

  SI assureIds vide ET au moins un filtre était renseigné :
    RETOURNER résultats vides

  sinistres = [SELECT Id, Name, Statut__c, Date_Sinistre__c, Description__c,
                      Assure__r.Name, Assure__r.Prenom__c, Assure__r.Phone,
                      Souscription__r.Plaque__c
               FROM Sinistre__c
               WHERE Assure__c IN :assureIds
               ORDER BY 
                 CASE Statut__c WHEN 'Ouvert' THEN 1 WHEN 'En cours' THEN 2 ELSE 3 END,
                 Date_Sinistre__c DESC
               LIMIT 50]

  souscriptions = [SELECT Id, Name, Assure__r.Name, Assure__r.Prenom__c, 
                          Assure__r.Phone, Produit__c, Statut__c,
                          Date_Effet__c, Date_Echeance__c, Plaque__c
                   FROM Souscription__c
                   WHERE Assure__c IN :assureIds
                   ORDER BY 
                     CASE Statut__c WHEN 'Actif' THEN 1 ELSE 2 END,
                     Date_Effet__c DESC
                   LIMIT 50]

  RETOURNER { sinistres, souscriptions }
```

### 10.3 Classe wrapper `SearchResult`

```java
public class SearchResult {
    @AuraEnabled public List<Sinistre__c> sinistres;
    @AuraEnabled public List<Souscription__c> souscriptions;
    @AuraEnabled public Integer totalSinistres;
    @AuraEnabled public Integer totalSouscriptions;
    @AuraEnabled public Long searchDurationMs;
}
```

### 10.4 Classe `PhoneUtils`

```java
public class PhoneUtils {

    /**
     * Normalise un numéro de téléphone en retirant tout sauf + et chiffres.
     */
    public static String normalize(String phone) {
        if (String.isBlank(phone)) return '';
        return phone.replaceAll('[^+0-9]', '');
    }

    /**
     * Extrait les 9 derniers chiffres d'un numéro normalisé.
     */
    public static String last9Digits(String normalized) {
        String digits = normalized.replaceAll('[^0-9]', '');
        if (digits.length() <= 9) return digits;
        return digits.substring(digits.length() - 9);
    }

    /**
     * Normalise une plaque d'immatriculation (majuscule, sans séparateurs).
     */
    public static String normalizePlaque(String plaque) {
        if (String.isBlank(plaque)) return '';
        return plaque.toUpperCase().replaceAll('[^A-Z0-9\u0600-\u06FF]', '');
    }
}
```

### 10.5 Tests Apex — Cas à couvrir

| # | Scénario | Entrée | Résultat attendu |
|---|----------|--------|------------------|
| 1 | Recherche ANI exacte | `ani="+212600000000"` | Assuré trouvé, sinistres retournés |
| 2 | Recherche ANI élargie (format national) | `ani="0600000000"` (stocké en +212) | Trouvé via last9 |
| 3 | Recherche ANI aucun résultat | `ani="+33100000000"` | Résultats vides |
| 4 | Recherche par nom partiel | `nom="Dou"` | Tous les "Dou*" retournés |
| 5 | Recherche par CIN exacte | `cin="AB123456"` | 1 assuré trouvé |
| 6 | Recherche multicritère AND | `nom="Doe"` + `cin="AB123456"` | Intersection des résultats |
| 7 | Recherche par plaque normalisée | `plaque="12345-a-6"` | Trouvé même si stocké "12345-A-6" |
| 8 | Recherche par police partielle | `police="00123"` | Polices contenant "00123" |
| 9 | Aucun filtre | `{}` | Exception ou résultat vide |
| 10 | Tri pertinence sinistres | ANI avec sinistres Ouvert + Clos | Ouvert en premier |
| 11 | Limite 50 résultats | ANI avec 100+ sinistres | 50 retournés + flag "limité" |
| 12 | Caractères spéciaux dans nom | `nom="O'Brien"` | Pas d'injection SOQL, résultat correct |
| 13 | Numéro avec espaces/tirets | `ani="06 00 00-00-00"` | Normalisé et trouvé |
| 14 | Performance (bulk) | — | < 2s pour 50 résultats |

---

## 11. Gestion des états et erreurs

### 11.1 États du composant

```
┌─────────────┐    parse params    ┌──────────────┐
│   INITIAL   │───────────────────►│  CALL_MODE   │──── recherche auto
│ (page load) │                    │  ou MANUAL   │     sur ANI
└─────────────┘                    └──────┬───────┘
                                          │
                              ┌───────────┼───────────┐
                              ▼           ▼           ▼
                        ┌──────────┐ ┌─────────┐ ┌────────┐
                        │ LOADING  │ │ RESULTS │ │ EMPTY  │
                        │(spinner) │ │(données)│ │(aucun) │
                        └──────────┘ └─────────┘ └────────┘
                              │           │           │
                              └───────────┼───────────┘
                                          ▼
                                    ┌──────────┐
                                    │  ERROR   │
                                    │(toast)   │
                                    └──────────┘
```

### 11.2 Variables d'état

```javascript
// État de chargement
isLoading = false;       // spinner visible

// État des résultats
hasSearched = false;     // true après la 1ère recherche
sinistres = [];          // résultats sinistres
souscriptions = [];      // résultats souscriptions
totalSinistres = 0;
totalSouscriptions = 0;
isLimited = false;       // true si > 50 résultats

// État d'erreur
errorMessage = '';
```

### 11.3 Messages affichés selon l'état

| État | Condition | Message affiché |
|------|-----------|-----------------|
| Initial (manuel) | `!hasSearched && !isCallMode` | *"Saisissez des critères de recherche pour commencer."* |
| Initial (appel) | `!hasSearched && isCallMode` | *(ne devrait pas arriver — recherche auto)* |
| Chargement | `isLoading` | Spinner `lightning-spinner` alternative-text="Recherche en cours..." |
| Résultats trouvés | `hasSearched && sinistres.length > 0` | *"X sinistre(s) trouvé(s)"* |
| Aucun résultat | `hasSearched && sinistres.length === 0` | *"Aucun sinistre trouvé pour ces critères."* |
| Limite atteinte | `isLimited` | *"50 premiers résultats affichés. Affinez vos critères."* (badge warning) |
| Erreur | `errorMessage` | Toast erreur via `ShowToastEvent` |

### 11.4 Gestion des erreurs Apex

```javascript
async executeSearch() {
    this.isLoading = true;
    this.errorMessage = '';
    try {
        const result = await search({ filters: this.buildFilters() });
        this.sinistres = result.sinistres || [];
        this.souscriptions = result.souscriptions || [];
        this.totalSinistres = result.totalSinistres;
        this.totalSouscriptions = result.totalSouscriptions;
        this.isLimited = this.totalSinistres > 50 || this.totalSouscriptions > 50;
        this.hasSearched = true;
    } catch (error) {
        this.errorMessage = this.extractErrorMessage(error);
        this.dispatchEvent(new ShowToastEvent({
            title: 'Erreur de recherche',
            message: this.errorMessage,
            variant: 'error'
        }));
    } finally {
        this.isLoading = false;
    }
}
```

---

## 12. Cas limites (Edge Cases)

### 12.1 Session Salesforce expirée

**Scénario** : One-X ouvre l'URL mais la session SF a expiré (l'agent ne s'est pas connecté ou timeout).

**Comportement attendu** : Salesforce redirige automatiquement vers la page de login (SSO IdP ou login classique). Après authentification, SF doit revenir sur l'URL avec les paramètres préservés.

**Guideline** : Tester que les paramètres URL sont bien conservés après la redirection SSO. Si ce n'est pas le cas, envisager de stocker les paramètres côté T-Server et de les récupérer via un appel Apex au chargement.

### 12.2 Paramètres URL malformés

**Scénario** : L'URL contient des caractères invalides ou des valeurs inattendues.

**Comportement** : La sanitisation (§6) filtre les valeurs. Si après sanitisation un paramètre est vide alors qu'il ne devrait pas l'être, le composant bascule en mode manuel. Pas de crash.

### 12.3 Appel rapide successif (double appel)

**Scénario** : L'agent prend un appel, la page s'ouvre. Avant que la recherche ne finisse, un second appel arrive et One-X ouvre une nouvelle URL.

**Comportement** : One-X ouvre un **nouvel onglet** (ou rafraîchit le même selon la config). Le composant reparse les paramètres via `@wire(CurrentPageReference)` qui se redéclenche. La recherche en cours est **abandonnée** (le résultat de la première recherche est ignoré si une seconde est lancée).

**Implémentation** : Utiliser un **compteur de séquence** ou un flag `abortController` :

```javascript
_searchSequence = 0;

async executeSearch() {
    const seq = ++this._searchSequence;
    this.isLoading = true;
    try {
        const result = await search({ filters: this.buildFilters() });
        if (seq !== this._searchSequence) return; // recherche obsolète
        // ... traiter résultats
    } catch (error) {
        if (seq !== this._searchSequence) return;
        // ... traiter erreur
    } finally {
        if (seq === this._searchSequence) this.isLoading = false;
    }
}
```

### 12.4 Numéro masqué / inconnu

**Scénario** : L'appel arrive avec ANI = `anonymous`, `restricted`, ou vide.

**Comportement** : Le composant détecte que l'ANI n'est pas un numéro valide après sanitisation. Il bascule en mode hybride : le bandeau appel (Zone A) affiche "Numéro masqué" et le UCID/VDN, mais les filtres sont vides et l'agent doit chercher manuellement.

### 12.5 Très grand nombre de résultats

**Scénario** : La recherche par nom "Mohamed" retourne 5000 assurés.

**Comportement** : La requête SOQL est limitée à 50 résultats. Le flag `isLimited` est mis à true. Un message incite l'agent à affiner ses critères.

### 12.6 Caractères arabes dans les champs

**Scénario** : Le nom, prénom, ou plaque contient des caractères arabes (ex: plaque `12345-أ-6`).

**Comportement** : La normalisation de plaque doit préserver les caractères arabes (`\u0600-\u06FF`). La recherche SOQL LIKE fonctionne avec l'arabe nativement.

---

## 13. Critères d'acceptation

### 13.1 Fonctionnels

| # | Critère | Vérification |
|---|---------|--------------|
| CA-01 | En mode appel, les paramètres URL (ANI, UCID, VDN, canal) sont parsés et affichés dans le bandeau | Ouvrir l'URL avec params → bandeau visible |
| CA-02 | En mode appel, la recherche se lance automatiquement sur l'ANI | Ouvrir URL → résultats sans cliquer Rechercher |
| CA-03 | En mode manuel, le bandeau est masqué et aucune recherche auto | Ouvrir onglet sans params → filtres vides |
| CA-04 | La recherche par ANI trouve un assuré stocké en format différent | Chercher `0600000000` quand stocké `+212600000000` |
| CA-05 | La recherche multicritère fonctionne en ET logique | Nom="Doe" + CIN="AB123" → seulement les Doe avec ce CIN |
| CA-06 | La recherche par plaque est insensible au format | `12345-a-6` trouve `12345-A-6` |
| CA-07 | Les sinistres Ouverts apparaissent avant les Clos | Vérifier l'ordre dans le tableau |
| CA-08 | Cliquer sur une ligne sinistre navigue vers la fiche | Clic → page sinistre ouverte |
| CA-09 | Le bouton Réinitialiser vide les filtres et résultats | Clic → tout vidé |
| CA-10 | Au moins un filtre requis pour rechercher | Tous filtres vides → bouton désactivé |
| CA-11 | Le badge canal s'affiche correctement (vert WA / bleu Tél) | Tester avec canal=pstn et canal=whatsapp |
| CA-12 | La touche Entrée déclenche la recherche | Saisir dans un champ + Entrée → recherche |

### 13.2 Performance

| # | Critère | Seuil |
|---|---------|-------|
| CP-01 | Temps de recherche par ANI | < 2 secondes (P95) |
| CP-02 | Temps de recherche multicritère (3+ filtres) | < 3 secondes (P95) |
| CP-03 | Temps total entre ouverture URL et affichage résultats | < 4 secondes (P95) |

### 13.3 Sécurité

| # | Critère | Vérification |
|---|---------|--------------|
| CS-01 | XSS impossible via paramètres URL | Injecter `<script>alert(1)</script>` dans ani → pas d'exécution |
| CS-02 | Injection SOQL impossible via filtres | Injecter `' OR 1=1 --` dans nom → pas de fuite de données |
| CS-03 | FLS respecté | User sans accès à CIN__c → champ non requêté |

---

## 14. Structure des fichiers

### 14.1 `ctiLanding.js-meta.xml`

```xml
<?xml version="1.0" encoding="UTF-8"?>
<LightningComponentBundle xmlns="http://soap.sforce.com/2006/04/metadata">
    <apiVersion>59.0</apiVersion>
    <isExposed>true</isExposed>
    <targets>
        <target>lightning__AppPage</target>
    </targets>
    <targetConfigs>
        <targetConfig targets="lightning__AppPage">
            <property name="pageTitle" type="String" default="Recherche CTI" 
                      label="Titre de la page" />
        </targetConfig>
    </targetConfigs>
</LightningComponentBundle>
```

### 14.2 Page Lightning `CTI_Landing`

Créer une **App Page** (flexipage) de type "Single Region" contenant uniquement le composant `ctiLanding`. Exposer cette page via un **Custom Tab** nommé `CTI_Landing` accessible dans l'App Lightning des agents.

L'URL sera alors : `/lightning/n/CTI_Landing?ani=...&ucid=...`

### 14.3 Permissions requises

| Élément | Permission |
|---------|------------|
| Tab `CTI_Landing` | Visible pour le profil CDA |
| `CtiSearchController.cls` | Accès via profil (pas de public access) |
| `Assure__c` (Read) | Profil CDA |
| `Sinistre__c` (Read) | Profil CDA |
| `Souscription__c` (Read) | Profil CDA |
| Champs custom sur ces objets | FLS Read pour profil CDA |

---

## 15. Annexes — Maquettes textuelles

### 15.1 Mode Appel — Avec résultats

```
╔══════════════════════════════════════════════════════════════════════════╗
║  🟢 WhatsApp  │ ANI: +212600112233 │ UCID: 00001234561234567890       ║
║               │ VDN: 8010          │ UUI: CUSTOMERID=12345            ║
╚══════════════════════════════════════════════════════════════════════════╝

┌──────────────────────────────────────────────────────────────────────────┐
│  Recherche                                                              │
│                                                                         │
│  N° appelant      N° appelé         Nom              Prénom            │
│  [+212600112233]  [          ]      [          ]     [          ]      │
│                                                                         │
│  N° police        CIN               Passeport        Plaque            │
│  [          ]     [          ]      [          ]     [          ]      │
│                                                                         │
│  [ 🔍 Rechercher ]  [ ↺ Réinitialiser ]                                │
└──────────────────────────────────────────────────────────────────────────┘

  3 sinistre(s) trouvé(s)
┌──────────────────────────────────────────────────────────────────────────┐
│ Réf.       │ Statut       │ Date       │ Assuré      │ Plaque   │ Desc │
├────────────┼──────────────┼────────────┼─────────────┼──────────┼──────┤
│ SIN-2026-1 │ 🟢 Ouvert    │ 15/02/2026 │ Doe John    │ AB-123-C │ Acc… │
│ SIN-2026-2 │ 🟡 En cours  │ 10/02/2026 │ Doe John    │ AB-123-C │ Pan… │
│ SIN-2025-8 │ ⚪ Clos      │ 03/11/2025 │ Doe John    │ CD-456-E │ Sin… │
└──────────────────────────────────────────────────────────────────────────┘

  2 souscription(s) trouvée(s)
┌──────────────────────────────────────────────────────────────────────────┐
│ N° Police    │ Assuré    │ Produit  │ Statut   │ Effet      │ Plaque   │
├──────────────┼───────────┼──────────┼──────────┼────────────┼──────────┤
│ POL-2024-001 │ Doe John  │ Auto RC  │ 🟢 Actif │ 01/01/2024 │ AB-123-C │
│ POL-2023-045 │ Doe John  │ MRH      │ 🟢 Actif │ 15/06/2023 │ —        │
└──────────────────────────────────────────────────────────────────────────┘
```

### 15.2 Mode Appel — Aucun résultat

```
╔══════════════════════════════════════════════════════════════════════════╗
║  🔵 Téléphone │ ANI: +33612345678   │ UCID: 00009876541234567890      ║
║               │ VDN: 8001           │ UUI: —                          ║
╚══════════════════════════════════════════════════════════════════════════╝

┌──────────────────────────────────────────────────────────────────────────┐
│  Recherche                                                              │
│  N° appelant      N° appelé         Nom              Prénom            │
│  [+33612345678]   [          ]      [          ]     [          ]      │
│  ...                                                                    │
│  [ 🔍 Rechercher ]  [ ↺ Réinitialiser ]                                │
└──────────────────────────────────────────────────────────────────────────┘

  ┌────────────────────────────────────────────────────────────────────┐
  │                                                                    │
  │   ℹ️  Aucun sinistre trouvé pour le numéro +33612345678.           │
  │       Essayez d'affiner avec d'autres critères (nom, CIN, etc.)   │
  │                                                                    │
  └────────────────────────────────────────────────────────────────────┘

  ┌────────────────────────────────────────────────────────────────────┐
  │   ℹ️  Aucune souscription trouvée.                                 │
  └────────────────────────────────────────────────────────────────────┘
```

### 15.3 Mode Manuel — État initial

```
┌──────────────────────────────────────────────────────────────────────────┐
│  Recherche                                                              │
│                                                                         │
│  N° appelant      N° appelé         Nom              Prénom            │
│  [          ]     [          ]      [          ]     [          ]      │
│                                                                         │
│  N° police        CIN               Passeport        Plaque            │
│  [          ]     [          ]      [          ]     [          ]      │
│                                                                         │
│  [ 🔍 Rechercher (désactivé) ]  [ ↺ Réinitialiser ]                    │
└──────────────────────────────────────────────────────────────────────────┘

  ┌────────────────────────────────────────────────────────────────────┐
  │                                                                    │
  │       Saisissez des critères de recherche pour commencer.          │
  │                                                                    │
  └────────────────────────────────────────────────────────────────────┘
```

---

## Changelog

| Date | Modification |
|------|-------------|
| 19/02/2026 | Création initiale v1.0 |
