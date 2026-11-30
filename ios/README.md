# Boucle pour iPhone

App iPhone native (SwiftUI, iOS 17 et plus) qui trace automatiquement un parcours de marche, de course ou de vélo
autour de chez toi selon ta distance, ta durée ou ton allure, puis te suit au GPS pendant la sortie.

| Écran | Ce qu'on y fait |
|---|---|
| Objectif | départ (position, domicile, adresse ou point sur la carte), sport, distance / durée / allure (deux valeurs suffisent), boucle ou aller-retour |
| Parcours | 3 propositions sur la carte Plans, temps estimé, dénivelé et profil interactif, enregistrer, partager en GPX |
| En direct | chrono, distance, allure, **avance ou retard sur l'objectif**, distance restante, heure d'arrivée, alerte hors parcours, annonces vocales, fonctionne **écran verrouillé** |
| Bilan | temps par kilomètre, export GPX pour Strava, historique |

Les captures d'écran générées automatiquement sont dans [`screenshots/`](screenshots/).

## Organisation du code

```
ios/
├── Boucle.xcodeproj        projet Xcode (ouvre ce fichier)
├── Boucle/
│   ├── App/                point d'entrée
│   ├── Core/               moteur sans interface : géométrie, objectif, génération des parcours,
│   │                       dénivelé, suivi en direct, GPX (testé, compile aussi sous Linux)
│   ├── Services/           GPS, voix, recherche d'adresse, sauvegarde
│   ├── Features/           écrans SwiftUI et état de l'app (AppModel)
│   └── Resources/          icône, couleur, manifeste de confidentialité
├── Config/Info.plist       modes d'arrière-plan (GPS, voix)
├── Package.swift           pour lancer les tests du moteur : `swift test`
└── Tests/                  tests du moteur (Swift Testing)
```

Chaque envoi sur GitHub déclenche [`.github/workflows/ios.yml`](../.github/workflows/ios.yml) : tests du moteur,
compilation de l'app sur un Mac de GitHub, et captures d'écran dans le simulateur (format 6,9" exigé par l'App Store).
Le résultat est écrit dans [`ci/report.md`](ci/report.md).

## L'essayer sur ton iPhone (gratuit)

1. Sur un Mac, installe **Xcode** (App Store, gratuit) puis ouvre `ios/Boucle.xcodeproj`.
2. Sélectionne la cible **Boucle** › onglet **Signing & Capabilities** › **Team** : choisis ton identifiant Apple
   (« Add an Account… » si besoin). Si Xcode dit que l'identifiant `com.nathbou33.boucle` est pris, remplace-le
   par un autre, par exemple `com.tonnom.boucle`.
3. Branche ton iPhone, choisis-le en haut de la fenêtre et appuie sur ▶︎.
4. Sur l'iPhone : Réglages › Général › VPN et gestion de l'appareil › fais confiance à ton compte développeur.

Avec un compte Apple gratuit, l'app reste installée 7 jours ; il suffit de la relancer depuis Xcode ensuite.

## La publier sur l'App Store

Il faut un **compte Apple Developer** (99 €/an) : <https://developer.apple.com/programs/>.

1. **Créer la fiche** sur <https://appstoreconnect.apple.com> › Apps › « + » › Nouvelle app :
   plateforme iOS, nom (par ex. « Boucle – Parcours running », le nom doit être unique sur l'App Store),
   langue française, l'identifiant de bundle choisi dans Xcode, une référence (SKU) au choix.
2. **Envoyer l'app** : dans Xcode, choisis « Any iOS Device (arm64) » puis **Product › Archive**.
   Dans la fenêtre qui s'ouvre : **Distribute App › App Store Connect › Upload**.
3. **Tester avec TestFlight** (recommandé) : une fois le build traité (10–30 min), installe l'app TestFlight
   sur ton iPhone et ajoute-toi comme testeur interne.
4. **Remplir la fiche** :
   - Captures d'écran 6,9" : celles de [`screenshots/`](screenshots/) ont déjà le bon format (1320 × 2868).
   - Catégorie : Santé et forme. Âge : 4+.
   - Description, mots-clés et texte promotionnel : voir plus bas.
   - **URL de politique de confidentialité** (obligatoire) : la page `boucle/confidentialite.html` de ce dépôt,
     une fois GitHub Pages activé (`https://nathbou33.github.io/Jarvis/boucle/confidentialite.html`).
   - **Confidentialité de l'app** : « Aucune donnée collectée ». Les activités restent sur le téléphone ; la position
     n'est envoyée qu'aux services de calcul d'itinéraire et d'altitude, le temps de la requête, sans compte ni suivi.
5. **Soumettre pour vérification.** Dans les notes pour l'équipe de vérification, explique l'usage du GPS
   en arrière-plan (texte prêt à copier plus bas). La réponse arrive en général sous 24–48 h.

### Texte de la fiche (à adapter)

**Sous-titre** : Tes parcours de course autour de chez toi

**Description** :
> Dis à Boucle ce que tu veux faire : une sortie de 10 km, 45 minutes de course à 5:30/km, une heure de marche
> ou 40 km de vélo. Boucle trace aussitôt trois parcours en boucle (ou en aller-retour) qui partent de chez toi,
> avec la distance réelle, le temps estimé à ton allure et le dénivelé.
>
> Pendant la sortie, Boucle te guide sur la carte, même écran verrouillé : chrono, distance, allure moyenne,
> avance ou retard sur ton objectif, et annonces vocales à chaque kilomètre. Si tu t'éloignes du parcours,
> l'app te prévient.
>
> À l'arrivée, retrouve ton temps au kilomètre et exporte ta sortie en GPX pour Strava ou ta montre.
> Tes parcours favoris et ton historique restent sur ton iPhone, sans compte ni publicité.

**Mots-clés** : course,running,parcours,boucle,footing,vélo,marche,itinéraire,allure,gpx

**Notes pour la vérification** :
> Boucle est une app de course, marche et vélo. Le mode d'arrière-plan « location » sert à enregistrer la sortie
> (distance, allure, tracé) lorsque l'utilisateur verrouille son iPhone pendant l'effort, comme une montre de sport.
> Le suivi ne démarre que lorsque l'utilisateur appuie sur « Démarrer » et s'arrête avec « Terminer ».
> Le mode « audio » sert aux annonces vocales à chaque kilomètre pendant la sortie.
> Pour tester sans vous déplacer : choisissez un départ, « Tracer mes parcours », puis « Démarrer »
> et simulez une position dans Xcode (Debug › Simulate Location).

## Avant une diffusion à grande échelle

Les itinéraires sont calculés par les serveurs OSRM communautaires de FOSSGIS (ceux d'openstreetmap.org),
gratuits et sans clé, mais prévus pour un usage modéré. Si l'app attire beaucoup d'utilisateurs, passe à un
service avec clé (GraphHopper, OpenRouteService, Stadia Maps) ou à ton propre serveur OSRM : il suffit de changer
les adresses dans `Boucle/Core/Routing.swift` (`RouteGenerator.routers`).

## Mode démo

Lancée avec l'argument `-BoucleDemo plan|results|live|summary` (Xcode › Product › Scheme › Edit Scheme › Arguments),
l'app affiche un exemple autour du canal Saint-Martin à Paris. C'est ce qui sert à produire les captures d'écran.
