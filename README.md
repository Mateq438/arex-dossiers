# Dossiers transit AREX

Site interne d'AREX Réunion pour préparer les dossiers d'export aérien :
page de garde (PG), bon de livraison (BL), facture proforma, fiche SIMAR et rappel du bon de sûreté.

- **Connexion** : comptes e-mail (Supabase Auth). Les adresses `@arex.re` sont validées d'office ; les autres attendent qu'un administrateur les valide dans **Paramètres**. Le premier compte créé devient administrateur.
- **Base de données** : table `dossiers` dans Supabase, protégée par des règles RLS (`supabase/schema.sql`).
- **Documents** : les fonds de page `assets/*.jpg` viennent des modèles AREX ; les infos du dossier sont posées dessus, puis exportées en PDF (jsPDF).
- **Hébergement** : GitHub Pages, branche `main`, dossier racine.

## Lire un mail ou une LTA

Dans un dossier, « Lire et remplir » repère dans le texte collé (ou dans un PDF/.txt ajouté) : n° de dossier, date du vol, vol et heure, LTA, RCA, colis, poids, dry ice et n° de sachets. Tout se fait dans le navigateur, sans service extérieur. Les champs remplis passent en vert.

## Configuration

`config.js` contient l'URL du projet Supabase et sa clé publique `anon`.
Cette clé peut être publique : sans compte `@arex.re` connecté, la base ne renvoie rien.

## Ajouter un flux

Les flux habituels (Necker, BIOMNIS Mayotte…) sont dans la constante `FLUX` de `index.html`,
leurs positions de texte dans `POS`.
