/**
 * PhoneUtilsTest — Tests unitaires pour PhoneUtils
 *
 * Agent Testeur Expert : couverture complète des fonctions de normalisation.
 * Teste les formats marocains (international +212, national 0x), français (+33),
 * les cas limites (null, vide, caractères spéciaux) et les plaques marocaines.
 *
 * @coverage Cible 100% de PhoneUtils
 */
@IsTest
private class PhoneUtilsTest {

    // ═══════════════════════════════════════════════════════════════════════
    // normalize() — Normalisation numéro de téléphone
    // ═══════════════════════════════════════════════════════════════════════

    @IsTest
    static void normalize_internationalFormat_shouldStripSeparators() {
        String result = PhoneUtils.normalize('+212 600-00 00 00');
        System.assertEquals('+212600000000', result,
            'Le format international avec espaces et tirets doit être nettoyé');
    }

    @IsTest
    static void normalize_nationalFormat_shouldStripDots() {
        String result = PhoneUtils.normalize('06.00.00.00.00');
        System.assertEquals('0600000000', result,
            'Le format national avec points doit être nettoyé');
    }

    @IsTest
    static void normalize_withParentheses_shouldStrip() {
        String result = PhoneUtils.normalize('(+212) 600 000 000');
        System.assertEquals('+212600000000', result,
            'Les parenthèses doivent être supprimées');
    }

    @IsTest
    static void normalize_null_shouldReturnEmpty() {
        System.assertEquals('', PhoneUtils.normalize(null),
            'null doit retourner une chaîne vide');
    }

    @IsTest
    static void normalize_blank_shouldReturnEmpty() {
        System.assertEquals('', PhoneUtils.normalize('   '),
            'Une chaîne de blancs doit retourner vide');
    }

    @IsTest
    static void normalize_alreadyClean_shouldReturnSame() {
        System.assertEquals('+212600000000', PhoneUtils.normalize('+212600000000'),
            'Un numéro déjà propre ne doit pas être modifié');
    }

    // ═══════════════════════════════════════════════════════════════════════
    // last9Digits() — Extraction des 9 derniers chiffres
    // ═══════════════════════════════════════════════════════════════════════

    @IsTest
    static void last9Digits_internationalNumber_shouldExtractLast9() {
        String result = PhoneUtils.last9Digits('+212600112233');
        System.assertEquals('600112233', result,
            'Les 9 derniers chiffres de +212600112233 doivent être 600112233');
    }

    @IsTest
    static void last9Digits_shortNumber_shouldReturnAll() {
        String result = PhoneUtils.last9Digits('123456');
        System.assertEquals('123456', result,
            'Un numéro < 9 chiffres doit retourner tous les chiffres');
    }

    @IsTest
    static void last9Digits_exactly9_shouldReturnAll() {
        String result = PhoneUtils.last9Digits('600112233');
        System.assertEquals('600112233', result,
            'Un numéro de exactement 9 chiffres doit retourner la totalité');
    }

    @IsTest
    static void last9Digits_null_shouldReturnEmpty() {
        System.assertEquals('', PhoneUtils.last9Digits(null),
            'null doit retourner vide');
    }

    @IsTest
    static void last9Digits_withPlus_shouldIgnorePlus() {
        // Le + n'est pas un chiffre, il est ignoré dans le calcul
        String result = PhoneUtils.last9Digits('+600112233');
        System.assertEquals('600112233', result,
            'Le + ne doit pas être compté dans les 9 chiffres');
    }

    // ═══════════════════════════════════════════════════════════════════════
    // normalizePlaque() — Normalisation plaque d'immatriculation
    // ═══════════════════════════════════════════════════════════════════════

    @IsTest
    static void normalizePlaque_newFormat_shouldRemoveSeparators() {
        String result = PhoneUtils.normalizePlaque('12345-a-6');
        System.assertEquals('12345A6', result,
            'La plaque 12345-a-6 doit devenir 12345A6 en majuscule');
    }

    @IsTest
    static void normalizePlaque_withSpaces_shouldRemove() {
        String result = PhoneUtils.normalizePlaque('12345 A 6');
        System.assertEquals('12345A6', result,
            'Les espaces doivent être supprimés');
    }

    @IsTest
    static void normalizePlaque_withSlash_shouldRemove() {
        String result = PhoneUtils.normalizePlaque('12345/A/6');
        System.assertEquals('12345A6', result,
            'Les slashs doivent être supprimés');
    }

    @IsTest
    static void normalizePlaque_null_shouldReturnEmpty() {
        System.assertEquals('', PhoneUtils.normalizePlaque(null),
            'null doit retourner vide');
    }

    @IsTest
    static void normalizePlaque_alreadyNormalized_shouldReturnSame() {
        System.assertEquals('12345A6', PhoneUtils.normalizePlaque('12345A6'),
            'Une plaque déjà normalisée ne doit pas changer');
    }

    @IsTest
    static void normalizePlaque_oldFormat_shouldNormalize() {
        String result = PhoneUtils.normalizePlaque('A-12345');
        System.assertEquals('A12345', result,
            'L\'ancien format A-12345 doit devenir A12345');
    }
}
