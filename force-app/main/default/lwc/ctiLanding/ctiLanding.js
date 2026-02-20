/**
 * ctiLanding — Composant LWC de page d'atterrissage CTI
 *
 * Reçoit les paramètres d'appel One-X Agent via l'URL, effectue une recherche
 * automatique sur l'ANI, et permet la recherche manuelle multicritère sur
 * sinistres et souscriptions.
 *
 * @design Stanford d.school — Empathize : le CDA a besoin de résultats < 3s
 *         après décrochage. Le composant priorise la vitesse (recherche auto),
 *         la tolérance aux erreurs (sanitisation), et la clarté (tri pertinence).
 */
import { LightningElement, wire } from 'lwc';
import { CurrentPageReference, NavigationMixin } from 'lightning/navigation';
import { ShowToastEvent } from 'lightning/platformShowToastEvent';
import search from '@salesforce/apex/CtiSearchController.search';

// Valeurs autorisées pour le canal (whitelist stricte — sécurité XSS)
const CANAL_WHITELIST = new Set(['pstn', 'whatsapp']);

// ─── Définitions des colonnes datatable ─────────────────────────────────────

const SINISTRES_COLUMNS = [
    {
        label: 'Réf. Sinistre',
        fieldName: 'sinistreUrl',
        type: 'url',
        typeAttributes: { label: { fieldName: 'Name' }, target: '_self' },
        sortable: true,
        initialWidth: 130
    },
    {
        label: 'Statut',
        fieldName: 'Statut__c',
        type: 'text',
        sortable: true,
        initialWidth: 110
    },
    {
        label: 'Date survenance',
        fieldName: 'Date_de_survenance__c',
        type: 'date',
        typeAttributes: { day: '2-digit', month: '2-digit', year: 'numeric' },
        sortable: true,
        initialWidth: 120
    },
    {
        label: 'Assuré',
        fieldName: 'assureUrl',
        type: 'url',
        typeAttributes: { label: { fieldName: 'assureName' }, target: '_self' },
        sortable: true,
        initialWidth: 150
    },
    {
        label: 'Prénom',
        fieldName: 'assurePrenom',
        type: 'text',
        initialWidth: 100
    },
    {
        label: 'Téléphone',
        fieldName: 'assurePhone',
        type: 'phone',
        initialWidth: 130
    },
    {
        label: 'Plaque',
        fieldName: 'plaque',
        type: 'text',
        initialWidth: 120
    },
    {
        label: 'N° Police',
        fieldName: 'numPolice',
        type: 'text',
        initialWidth: 120
    },
    {
        label: 'Cause',
        fieldName: 'cause',
        type: 'text',
        initialWidth: 120
    },
    {
        label: 'Description',
        fieldName: 'description',
        type: 'text',
        wrapText: false
    }
];

const SOUSCRIPTIONS_COLUMNS = [
    {
        label: 'N° Police',
        fieldName: 'souscriptionUrl',
        type: 'url',
        typeAttributes: { label: { fieldName: 'numPolice' }, target: '_self' },
        sortable: true,
        initialWidth: 140
    },
    {
        label: 'Assuré',
        fieldName: 'assureUrl',
        type: 'url',
        typeAttributes: { label: { fieldName: 'assureName' }, target: '_self' },
        sortable: true,
        initialWidth: 150
    },
    {
        label: 'Produit',
        fieldName: 'produit',
        type: 'text',
        sortable: true,
        initialWidth: 120
    },
    {
        label: 'Statut',
        fieldName: 'statut',
        type: 'text',
        sortable: true,
        initialWidth: 110
    },
    {
        label: 'Date effet',
        fieldName: 'dateDebut',
        type: 'date',
        typeAttributes: { day: '2-digit', month: '2-digit', year: 'numeric' },
        sortable: true,
        initialWidth: 110
    },
    {
        label: 'Échéance',
        fieldName: 'dateFin',
        type: 'date',
        typeAttributes: { day: '2-digit', month: '2-digit', year: 'numeric' },
        initialWidth: 110
    },
    {
        label: 'Plaque',
        fieldName: 'plaque',
        type: 'text',
        initialWidth: 120
    },
    {
        label: 'Tél. assuré',
        fieldName: 'assurePhone',
        type: 'phone',
        initialWidth: 130
    }
];

// ─── Composant principal ────────────────────────────────────────────────────

export default class CtiLanding extends NavigationMixin(LightningElement) {

    // ── Propriétés contexte d'appel (Zone A) ────────────────────────────────
    ani = '';
    ucid = '';
    vdn = '';
    uui = '';
    canal = 'pstn';
    isCallMode = false;

    // ── Propriétés filtres de recherche (Zone B) ────────────────────────────
    filterAni = '';
    filterDnis = '';
    filterNom = '';
    filterPrenom = '';
    filterPolice = '';
    filterCin = '';
    filterPasseport = '';
    filterPlaque = '';

    // ── État du composant ───────────────────────────────────────────────────
    isLoading = false;
    hasSearched = false;
    sinistres = [];
    souscriptions = [];
    totalSinistres = 0;
    totalSouscriptions = 0;

    // ── Tri datatable ───────────────────────────────────────────────────────
    sortedBySinistres;
    sortDirectionSinistres;
    sortedBySouscriptions;
    sortDirectionSouscriptions;

    // ── Compteur de séquence : protection contre les race conditions ────────
    // (Edge case §12.3 : double appel rapide)
    _searchSequence = 0;

    // ── Colonnes datatable (constantes) ─────────────────────────────────────
    sinistresColumns = SINISTRES_COLUMNS;
    souscriptionsColumns = SOUSCRIPTIONS_COLUMNS;

    // ═══════════════════════════════════════════════════════════════════════
    // WIRE : Parse des paramètres URL injectés par One-X Agent
    // ═══════════════════════════════════════════════════════════════════════

    @wire(CurrentPageReference)
    handlePageReference(pageRef) {
        if (pageRef && pageRef.state) {
            const s = pageRef.state;

            // Sanitisation stricte de chaque paramètre (sécurité XSS — §3)
            this.ani = this._sanitizePhone(s.ani || '');
            this.ucid = this._sanitizeUcid(s.ucid || '');
            this.vdn = this._sanitizeDigits(s.vdn || '', 10);
            this.uui = this._sanitizeText(s.uui || '', 96);

            // Résolution du canal avec fallback chain (§6 : URL → UUI → VDN → défaut)
            this.canal = this._resolveCanal(s.canal, this.uui, this.vdn);

            // Détection du mode appel
            this.isCallMode = this.ani.length > 0;

            if (this.isCallMode) {
                this.filterAni = this.ani;
                this.executeSearch();
            }
        }
    }

    // ═══════════════════════════════════════════════════════════════════════
    // COMPUTED PROPERTIES — Getters pour le template
    // ═══════════════════════════════════════════════════════════════════════

    get displayAni() {
        return this.ani || 'Numéro masqué';
    }

    get canalLabel() {
        return this.canal === 'whatsapp' ? 'WhatsApp' : 'Téléphone';
    }

    get canalBadgeClass() {
        return this.canal === 'whatsapp'
            ? 'canal-badge badge-whatsapp'
            : 'canal-badge badge-pstn';
    }

    /** Bouton Rechercher désactivé si aucun filtre renseigné (CA-10) */
    get isSearchDisabled() {
        return !(
            this.filterAni || this.filterNom || this.filterPrenom ||
            this.filterPolice || this.filterCin || this.filterPasseport ||
            this.filterPlaque
        );
    }

    get showResults() {
        return this.hasSearched && !this.isLoading;
    }

    get showInitialMessage() {
        return !this.hasSearched && !this.isLoading;
    }

    get hasSinistres() {
        return this.sinistres && this.sinistres.length > 0;
    }

    get hasSouscriptions() {
        return this.souscriptions && this.souscriptions.length > 0;
    }

    get showNoSinistres() {
        return this.hasSearched && !this.isLoading && !this.hasSinistres;
    }

    get showNoSouscriptions() {
        return this.hasSearched && !this.isLoading && !this.hasSouscriptions;
    }

    get sinistresTitle() {
        if (!this.hasSearched) return 'Sinistres';
        return `${this.totalSinistres} sinistre(s) trouvé(s)`;
    }

    get souscriptionsTitle() {
        if (!this.hasSearched) return 'Souscriptions';
        return `${this.totalSouscriptions} souscription(s) trouvée(s)`;
    }

    get isSinistresLimited() {
        return this.totalSinistres > 50;
    }

    get isSouscriptionsLimited() {
        return this.totalSouscriptions > 50;
    }

    /**
     * Aplatit les données sinistres pour lightning-datatable.
     * Les champs relationnels (Assure__r.Nom__c) deviennent des propriétés plates.
     * Les URLs de navigation sont pré-calculées.
     */
    get sinistresData() {
        return this.sinistres.map(record => ({
            Id: record.Id,
            Name: record.Name,
            Statut__c: record.Statut__c,
            Date_de_survenance__c: record.Date_de_survenance__c,
            sinistreUrl: `/lightning/r/Sinistre__c/${record.Id}/view`,
            assureUrl: record.Assure__c
                ? `/lightning/r/Assure__c/${record.Assure__c}/view`
                : '',
            assureName: record.Assure__r ? record.Assure__r.Nom__c : '',
            assurePrenom: record.Assure__r ? record.Assure__r.Prenom__c : '',
            assurePhone: record.Assure__r ? record.Assure__r.Telephone__c : '',
            plaque: record.Immatriculation__c || '',
            numPolice: record.Num_police__c || '',
            cause: record.Cause_text__c || '',
            description: record.Description__c
                ? record.Description__c.substring(0, 80)
                : ''
        }));
    }

    /**
     * Aplatit les données souscriptions pour lightning-datatable.
     * Les données viennent d'objets Assure__c avec champs de souscription
     * dénormalisés (Num_de_police__c, Produit__c, dates, etc.)
     * et le parent Souscription__r pour le lien de navigation.
     */
    get souscriptionsData() {
        return this.souscriptions.map(record => ({
            Id: record.Souscription__c || record.Id,
            souscriptionUrl: record.Souscription__c
                ? `/lightning/r/Souscription__c/${record.Souscription__c}/view`
                : '',
            numPolice: record.Num_de_police__c || '',
            produit: record.Produit__c || '',
            statut: record.Statut__c || '',
            dateDebut: record.Date_debut_d_effet__c,
            dateFin: record.Date_de_fin_d_effet__c,
            plaque: record.Immatriculation_Vehicule_1__c || '',
            assureUrl: `/lightning/r/Assure__c/${record.Id}/view`,
            assureName: record.Nom__c || '',
            assurePhone: record.Telephone__c || ''
        }));
    }

    // ═══════════════════════════════════════════════════════════════════════
    // EVENT HANDLERS
    // ═══════════════════════════════════════════════════════════════════════

    handleFilterChange(event) {
        const field = event.target.dataset.field;
        if (field) {
            this[field] = event.target.value;
        }
    }

    /** Touche Entrée déclenche la recherche (CA-12) */
    handleKeyUp(event) {
        if (event.key === 'Enter' && !this.isSearchDisabled) {
            this.handleSearch();
        }
    }

    handleSearch() {
        if (this.isSearchDisabled) return;
        this.executeSearch();
    }

    /** Réinitialise filtres et résultats. Conserve le bandeau en mode appel (§7.3). */
    handleReset() {
        this.filterAni = '';
        this.filterDnis = '';
        this.filterNom = '';
        this.filterPrenom = '';
        this.filterPolice = '';
        this.filterCin = '';
        this.filterPasseport = '';
        this.filterPlaque = '';
        this.sinistres = [];
        this.souscriptions = [];
        this.totalSinistres = 0;
        this.totalSouscriptions = 0;
        this.hasSearched = false;
    }

    handleSortSinistres(event) {
        this.sortedBySinistres = event.detail.fieldName;
        this.sortDirectionSinistres = event.detail.sortDirection;
        this.sinistres = this._sortData(
            [...this.sinistres],
            event.detail.fieldName,
            event.detail.sortDirection
        );
    }

    handleSortSouscriptions(event) {
        this.sortedBySouscriptions = event.detail.fieldName;
        this.sortDirectionSouscriptions = event.detail.sortDirection;
        this.souscriptions = this._sortData(
            [...this.souscriptions],
            event.detail.fieldName,
            event.detail.sortDirection
        );
    }

    // ═══════════════════════════════════════════════════════════════════════
    // SEARCH LOGIC — Appel impératif Apex
    // ═══════════════════════════════════════════════════════════════════════

    /**
     * Lance la recherche Apex avec protection contre les race conditions.
     * Le compteur _searchSequence garantit que seul le dernier appel
     * en vol met à jour l'UI (Edge case §12.3 : double appel).
     */
    async executeSearch() {
        const seq = ++this._searchSequence;
        this.isLoading = true;

        try {
            const filters = this._buildFilters();
            const result = await search({ filters });

            // Ignorer si une recherche plus récente a été lancée
            if (seq !== this._searchSequence) return;

            this.sinistres = result.sinistres || [];
            this.souscriptions = result.souscriptions || [];
            this.totalSinistres = result.totalSinistres || 0;
            this.totalSouscriptions = result.totalSouscriptions || 0;
            this.hasSearched = true;
        } catch (error) {
            if (seq !== this._searchSequence) return;

            const message = this._extractErrorMessage(error);
            this.dispatchEvent(new ShowToastEvent({
                title: 'Erreur de recherche',
                message,
                variant: 'error'
            }));
        } finally {
            if (seq === this._searchSequence) {
                this.isLoading = false;
            }
        }
    }

    /**
     * Construit la map de filtres à envoyer à Apex.
     * Seuls les filtres non vides sont inclus.
     * Le DNIS n'est pas envoyé (non utilisé pour la recherche — §8.1).
     * Nom/Prénom requièrent min 2 caractères (§8.6).
     */
    _buildFilters() {
        const filters = {};
        const trimOrNull = (val) => val ? val.trim() : '';

        if (trimOrNull(this.filterAni)) {
            filters.ani = trimOrNull(this.filterAni);
        }
        if (trimOrNull(this.filterNom).length >= 2) {
            filters.nom = trimOrNull(this.filterNom);
        }
        if (trimOrNull(this.filterPrenom).length >= 2) {
            filters.prenom = trimOrNull(this.filterPrenom);
        }
        if (trimOrNull(this.filterCin)) {
            filters.cin = trimOrNull(this.filterCin);
        }
        if (trimOrNull(this.filterPasseport)) {
            filters.passeport = trimOrNull(this.filterPasseport);
        }
        if (trimOrNull(this.filterPolice)) {
            filters.police = trimOrNull(this.filterPolice);
        }
        if (trimOrNull(this.filterPlaque)) {
            filters.plaque = trimOrNull(this.filterPlaque);
        }

        return filters;
    }

    // ═══════════════════════════════════════════════════════════════════════
    // SANITISATION — Prévention XSS (§3 Sécurité)
    // ═══════════════════════════════════════════════════════════════════════

    /** Numéro téléphone : garde uniquement + et chiffres. Max 30 chars. */
    _sanitizePhone(value) {
        if (!value) return '';
        return value.replace(/[^+0-9]/g, '').substring(0, 30);
    }

    /** UCID : exactement 20 chiffres ou vide. */
    _sanitizeUcid(value) {
        if (!value) return '';
        const digits = value.replace(/[^0-9]/g, '');
        return digits.length === 20 ? digits : '';
    }

    /** Chiffres uniquement avec longueur max. */
    _sanitizeDigits(value, maxLength) {
        if (!value) return '';
        return value.replace(/[^0-9]/g, '').substring(0, maxLength);
    }

    /** Texte général : supprime < > " ' pour prévenir XSS. */
    _sanitizeText(value, maxLength) {
        if (!value) return '';
        return value.replace(/[<>"']/g, '').substring(0, maxLength);
    }

    /**
     * Résolution du canal avec chaîne de fallback (§6) :
     * 1. Paramètre URL direct `canal`
     * 2. Parsing UUI pour `CANAL=xxx`
     * 3. (Extensible) Mapping VDN via Custom Metadata
     * 4. Défaut : pstn
     */
    _resolveCanal(urlCanal, uui, vdn) {
        // Option A : paramètre URL
        if (urlCanal && CANAL_WHITELIST.has(urlCanal.toLowerCase())) {
            return urlCanal.toLowerCase();
        }

        // Option B : parsing UUI
        if (uui) {
            const match = uui.match(/CANAL=(\w+)/i);
            if (match && CANAL_WHITELIST.has(match[1].toLowerCase())) {
                return match[1].toLowerCase();
            }
        }

        // Option C : mapping VDN (extensible — pourrait appeler un Custom Metadata)
        // Pour l'instant, fallback direct.

        // Défaut
        return 'pstn';
    }

    // ═══════════════════════════════════════════════════════════════════════
    // UTILITAIRES
    // ═══════════════════════════════════════════════════════════════════════

    /** Tri client-side pour le datatable. */
    _sortData(data, fieldName, sortDirection) {
        const reverse = sortDirection === 'desc' ? -1 : 1;
        return data.sort((a, b) => {
            const aVal = a[fieldName] == null ? '' : a[fieldName];
            const bVal = b[fieldName] == null ? '' : b[fieldName];
            if (aVal < bVal) return -1 * reverse;
            if (aVal > bVal) return 1 * reverse;
            return 0;
        });
    }

    /** Extraction robuste du message d'erreur Apex / réseau. */
    _extractErrorMessage(error) {
        if (error && error.body && error.body.message) {
            return error.body.message;
        }
        if (error && error.message) {
            return error.message;
        }
        return 'Une erreur inattendue est survenue.';
    }
}
