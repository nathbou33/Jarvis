# Boucle 🏃🚴🚶

Application web (mobile d'abord) qui **trace automatiquement un parcours autour de chez toi** à partir de ce que tu veux faire :

- **Sport** : marche, course ou vélo (itinéraires piétons pour la marche/course, cyclables pour le vélo) ;
- **Objectif** : distance, durée et allure/vitesse. Tu en remplis deux, la troisième se calcule
  (ex. « 45 min à 5:30/km » → 8,2 km, ou « 10 km en 55 min » → 5:30/km) ;
- **Type** : boucle ou aller-retour.

Boucle propose **3 parcours** dans des directions différentes, avec distance réelle, temps estimé à ton allure,
dénivelé et profil altimétrique, bornes kilométriques et sens de parcours sur la carte.

## Fonctions

| | |
|---|---|
| 📍 Départ | ta position GPS, ton domicile enregistré, une adresse (recherche) ou un point touché sur la carte (appui long pour le déplacer, marqueur déplaçable) |
| 🗺️ Parcours | 3 propositions calées sur la distance visée (±4 % en général), culs-de-sac retirés, choix sur la carte ou dans les cartes |
| ⛰️ Profil | D+ / D−, altitude min/max, profil interactif (le point se déplace sur la carte) |
| ▶️ En direct | chrono, distance, allure moyenne, **avance/retard sur ton objectif**, distance restante, heure d'arrivée estimée, alerte si tu sors du parcours, pause, écran maintenu allumé |
| 🔊 Annonces vocales | à chaque km (tous les 5 km à vélo) : temps du kilomètre ou vitesse moyenne, avance/retard |
| 📊 Bilan | temps par kilomètre, export **GPX importable dans Strava** (avec horaires) |
| 💾 Mes parcours / Activités | parcours favoris et historique, stockés sur ton téléphone |
| 📲 Installable | application web progressive : « Ajouter à l'écran d'accueil » sur iPhone/Android |

## Lancer l'application

Aucune installation ni clé d'API : ce sont des fichiers statiques.

```bash
cd boucle
python3 -m http.server 8080
# puis ouvre http://localhost:8080
```

Pour l'utiliser sur ton téléphone, il faut la servir en **HTTPS** (obligatoire pour le GPS),
par exemple avec **GitHub Pages** : Settings → Pages → « Deploy from a branch » → dossier racine ;
l'app est alors disponible sur `https://<utilisateur>.github.io/<dépôt>/boucle/`.
Ouvre ce lien sur ton téléphone puis « Partager → Sur l'écran d'accueil ».

## Comment les parcours sont calculés

1. On place 3 à 4 points de passage sur un cercle qui passe par ton point de départ,
   orienté dans une direction différente pour chaque proposition.
2. Le moteur d'itinéraires OSRM relie départ → points → départ par des rues et chemins praticables
   (profil piéton ou vélo).
3. Les allers-retours inutiles (impasse pour atteindre un point) sont supprimés,
   puis le rayon du cercle est ajusté jusqu'à obtenir la distance voulue.
4. Les propositions sont classées : écart à la distance visée, puis part du trajet faite deux fois.

Pour un aller-retour, on suit un itinéraire dans une direction donnée et on fait demi-tour
exactement à mi-distance.

## Services utilisés (gratuits, sans clé)

- Fonds de carte : [OSM France](https://www.openstreetmap.fr) et [CyclOSM](https://www.cyclosm.org) — © contributeurs OpenStreetMap ;
- Itinéraires : serveurs OSRM de [FOSSGIS](https://routing.openstreetmap.de) (piéton et vélo) ;
- Recherche d'adresse : [Photon](https://photon.komoot.io) (Komoot) ;
- Altitude : [Open-Meteo](https://open-meteo.com) (modèle Copernicus 90 m) ;
- Carte : [Leaflet](https://leafletjs.com) (inclus dans `vendor/`).

Ce sont des services communautaires : parfait pour un usage personnel, pas pour des milliers d'utilisateurs.

## Limites à connaître

- Comme toute application web, le suivi GPS s'arrête si l'écran se verrouille ou si tu changes d'app
  (surtout sur iPhone). Boucle garde l'écran allumé pendant l'activité et sauvegarde ta progression :
  si la page se recharge, elle te propose de reprendre l'activité.
- Le dénivelé vient d'un modèle de terrain à 90 m : c'est une estimation.
- Tes données (domicile, parcours, activités) restent dans le navigateur de ton téléphone.

## Tests

```bash
cd boucle
npm test
```

Les tests couvrent les calculs d'allure, la géométrie, la génération de parcours (avec un faux serveur
d'itinéraires), le suivi en direct (pause, sauts GPS, sortie de parcours, reprise) et l'export GPX.
