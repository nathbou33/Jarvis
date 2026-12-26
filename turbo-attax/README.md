# Scanner Turbo Attax F1

Reconnaît une carte Topps Turbo Attax F1 à partir d'une photo, donne son niveau de rareté et une fourchette de revente avec les sources.

## Utiliser

Deux façons d'ouvrir la même page :

- **Site hébergé (GitHub Pages, Safari)** : sans compte. La photo est lue sur le téléphone par Tesseract (`ocr/`), puis croisée avec le petit numéro tapé à la main. Mesuré sur 19 vraies photos de cartes : avec le numéro, 17 bonnes en premier et 2 dans la liste proposée ; avec la photo seule, 4 bonnes en premier et 3 dans la liste.
- **Artefact claude.ai** : Claude lit la photo et peut chercher les prix du jour. La collection est gardée dans le compte.

Sur le site hébergé, la collection est gardée dans le navigateur de l'appareil.

Mise en ligne : Settings, Pages, « Deploy from a branch », choisir la branche et `/ (root)`. Adresse : `https://nathbou33.github.io/Jarvis/turbo-attax/`.

`ocr/` contient Tesseract.js 5.1.1 et son cœur (Apache 2.0) et les données anglaises (MIT), copiés sans modification.

## Données (`data/`)

| Fichier | Contenu |
|---|---|
| `cards.json` | `[année, numéro, nom, catégorie]`, 2 379 cartes, 2021 à 2026 |
| `categories.json` | `[année, catégorie, niveau 1-6, critère, documenté 1/0, source]` |
| `prices.json` | prix relevés : `k` = `cote` (calculée sur les ventes), `vente` ou `demande` ; `p` = tirage ou `rose` ; `out` = prix isolé, exclu des comparaisons |

Ajouter un prix : une ligne dans `prices.json` avec sa source, puis `python3 tools/check_data.py`.

## Règles

- **Rareté** : le tirage imprimé passe d'abord (1/1, ≤ 25, ≤ 99, ≤ 500), puis la chance par paquet. Sans chiffre publié, le classement est affiché « estimé ».
- **Prix** : prix de la carte exacte, sinon même catégorie et même année (ou tirage proche), sinon cartes communes ou peu communes de l'année. Sans donnée, aucun prix n'est affiché. Les ventes passent avant les annonces.

## Limites connues

- 2020 et les éditions indiennes ne sont pas intégrées ; les éditions limitées 2024 sont incomplètes.
- Les cotes SportsCardsPro ont été lues via un moteur de recherche le 25/12/2026, car le site refuse la lecture automatique : à revérifier de temps en temps.
- Taux de change fixe (BCE, 24/12/2026), constante `EUR` dans `index.html`.

## Tests

`python3 tools/check_data.py` puis `node tools/test_app.js mobile` et `node tools/test_app.js bureau` (Playwright, Claude simulé), et `node tools/test_site.js` (version hébergée, sans Claude).
