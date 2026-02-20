/**
 * PhoneUtils — Utilitaires de normalisation téléphone et plaque
 *
 * Utilisé par CtiSearchController pour normaliser les critères de recherche
 * avant exécution SOQL. Garantit la cohérence des comparaisons quels que soient
 * les formats de saisie (international, national, avec/sans séparateurs).
 *
 * @security Pas de DML, pas de SOQL — fonctions pures sans effet de bord.
 * @author Agent Développeur Expert LWC/Apex
 */
public with sharing class PhoneUtils {

    /**
     * Normalise un numéro de téléphone en retirant tout sauf + et chiffres.
     *
     * Exemples :
     *   "+212 600-00 00 00"  → "+212600000000"
     *   "06.00.00.00.00"    → "0600000000"
     *   null / blank         → ""
     *
     * @param phone Numéro brut saisi par l'utilisateur ou reçu de One-X
     * @return Numéro normalisé (+ et chiffres uniquement)
     */
    public static String normalize(String phone) {
        if (String.isBlank(phone)) return '';
        return phone.replaceAll('[^+0-9]', '');
    }

    /**
     * Extrait les 9 derniers chiffres d'un numéro normalisé.
     * Permet de matcher un numéro indépendamment de l'indicatif pays.
     *
     * Rationale : +212600000000 / 0600000000 / 00212600000000
     * partagent tous les mêmes 9 derniers chiffres "600000000".
     *
     * @param normalized Numéro déjà normalisé (via normalize())
     * @return Les 9 derniers chiffres, ou la totalité si <= 9 chiffres
     */
    public static String last9Digits(String normalized) {
        if (String.isBlank(normalized)) return '';
        String digits = normalized.replaceAll('[^0-9]', '');
        if (digits.length() <= 9) return digits;
        return digits.substring(digits.length() - 9);
    }

    /**
     * Normalise une plaque d'immatriculation marocaine.
     * Retire tous les séparateurs, met en majuscule, préserve les caractères arabes.
     *
     * Exemples :
     *   "12345-a-6"   → "12345A6"
     *   "12345 A 6"   → "12345A6"
     *   "12345-أ-6"   → "12345أ6"
     *   null / blank   → ""
     *
     * @param plaque Plaque brute saisie par l'agent
     * @return Plaque normalisée (alphanumérique + arabe, majuscule)
     */
    public static String normalizePlaque(String plaque) {
        if (String.isBlank(plaque)) return '';
        // Majuscule puis suppression de tout sauf A-Z, 0-9, et arabe (U+0600-U+06FF)
        return plaque.toUpperCase().replaceAll('[^A-Z0-9\\u0600-\\u06FF]', '');
    }
}
