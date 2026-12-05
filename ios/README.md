# Loop pour iPhone

App iPhone native (SwiftUI, iOS 17 et plus) qui trace automatiquement un parcours de marche, de course ou de vélo
autour de chez toi selon ta distance, ta durée ou ton allure, puis te suit au GPS pendant la sortie.

| Écran | Ce qu'on y fait |
|---|---|
| Carte › Objectif | départ (position, domicile, adresse ou point sur la carte), **points de passage**, météo, musique (Spotify, Deezer, Apple Music, YouTube Music), option « nouvelles rues », sport, objectif **Distance**, **Durée** ou **Chrono** avec gros boutons − / + (maintenir pour aller vite) et raccourcis (5 km, 10 km, semi…), boucle ou aller-retour |
| Carte › Parcours | 3 propositions sur la carte Plans, temps estimé, dénivelé et profil interactif, enregistrer, partager en GPX |
| Carte › En direct | **vrai écran GPS** : carte 3D plein écran qui tourne dans le sens de la marche, gros bandeau du prochain virage avec le nom de la rue (et « Puis… »), flèche du virage sur la route, tracé à venir en couleur et tracé fait en gris, voix (« Dans 150 m, tourne à droite sur… », « Continue tout droit pendant 1 km »), vibration au moment de tourner, recalcul automatique, vue d'ensemble et « Recentrer », carte sombre la nuit, écran toujours allumé ; en bas : heure d'arrivée, temps et km restants, allure du moment ; **fantôme** à l'allure visée ; bouton « Rentrer », **SOS** ; **écran verrouillé et Dynamic Island** |
| Coach | **plan d'entraînement sur mesure** (5 km, 10 km, semi, marathon ; chrono visé proposé d'après tes records ; 2 à 5 séances par semaine) jusqu'au jour J ; allures personnalisées ; séances guidées à la voix (échauffement, fractionné, seuil, allure course, récup) avec conseils d'allure en direct ; séances à la carte |
| Carte › Bilan | **records battus** et **badges gagnés**, séance du plan validée, km de rues jamais empruntées, temps par kilomètre, image à partager en story |
| Activités | historique avec la forme de chaque tracé, fiche détaillée (carte, records de la sortie, allure au km, ressenti, notes, matériel), parcours enregistrés |
| Progrès | objectif de la semaine et série de semaines actives, distance par semaine, courbe d'allure, totaux, **records personnels** (400 m → marathon), 21 badges, usure des chaussures et du vélo, carte de toutes tes traces |

Les captures d'écran générées automatiquement sont dans [`screenshots/`](screenshots/).

## Organisation du code

```
ios/
├── Loop.xcodeproj          projet Xcode (ouvre ce fichier)
├── Loop/
│   ├── App/                point d'entrée
│   ├── Core/               moteur sans interface : géométrie, objectif, génération des parcours,
│   │                       guidage, dénivelé, suivi en direct, coach (plans et séances), records,
│   │                       statistiques, badges, matériel, soleil, GPX (testé, compile aussi sous Linux)
│   ├── Services/           GPS, voix, recherche d'adresse, sauvegarde
│   ├── Features/           écrans SwiftUI (onglets Carte, Coach, Activités, Progrès, écran GPS) et état de l'app (AppModel)
│   └── Resources/          icône, logo, couleur, manifeste de confidentialité
├── LoopWidgets/            écran verrouillé et Dynamic Island pendant la sortie
├── Shared/                 données partagées entre l'app et LoopWidgets
├── Config/Info.plist       modes d'arrière-plan (GPS, voix)
├── Package.swift           pour lancer les tests du moteur : `swift test`
└── Tests/                  tests du moteur (Swift Testing)
```

Chaque envoi sur GitHub déclenche [`.github/workflows/ios.yml`](../.github/workflows/ios.yml) : tests du moteur,
compilation de l'app sur un Mac de GitHub, et captures d'écran dans le simulateur (format 6,9" exigé par l'App Store).
Le résultat est écrit dans [`ci/report.md`](ci/report.md).

## L'essayer sur ton iPhone (gratuit)

1. Sur un Mac, installe **Xcode** (App Store, gratuit) puis ouvre `ios/Loop.xcodeproj`.
2. Sélectionne la cible **Loop** › onglet **Signing & Capabilities** › **Team** : choisis ton identifiant Apple
   (« Add an Account… » si besoin). Fais pareil pour la cible **LoopWidgets** (l'écran verrouillé). Si Xcode dit que l'identifiant `com.nathbou33.lacet` est pris, change le réglage **APP_BUNDLE_ID**
   du projet (icône bleue Loop › PROJECT › Build Settings), par exemple `com.tonnom.loop` : l'app et LoopWidgets suivent.
3. Branche ton iPhone, choisis-le en haut de la fenêtre et appuie sur ▶︎.
4. Sur l'iPhone : Réglages › Général › VPN et gestion de l'appareil › fais confiance à ton compte développeur.

Avec un compte Apple gratuit, l'app reste installée 7 jours ; il suffit de la relancer depuis Xcode ensuite.

## La publier sur l'App Store

Il faut un **compte Apple Developer** (99 €/an) : <https://developer.apple.com/programs/>.

1. **Créer la fiche** sur <https://appstoreconnect.apple.com> › Apps › « + » › Nouvelle app :
   plateforme iOS, nom (par ex. « Loop – Parcours running », le nom doit être unique sur l'App Store),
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
> Dis à Loop ce que tu veux faire : une sortie de 10 km, 45 minutes de course à 5:30/km, une heure de marche
> ou 40 km de vélo. Loop trace aussitôt trois parcours en boucle (ou en aller-retour) qui partent de chez toi,
> avec la distance réelle, le temps estimé à ton allure et le dénivelé.
>
> Pendant la sortie, Loop te guide comme un GPS : carte 3D qui tourne avec toi, prochain virage en grand avec
> le nom de la rue, voix dans tes écouteurs, recalcul si tu te trompes, heure d'arrivée et kilomètres restants,
> même écran verrouillé. Un fantôme court à ton allure visée pour te motiver.
>
> Tu prépares une course ? Le Coach crée ton plan jusqu'au jour J (5 km, 10 km, semi, marathon) et te guide
> à la voix pendant chaque séance : échauffement, fractionné, récupération, avec tes allures personnalisées.
>
> À l'arrivée, découvre tes records battus et tes badges, ton temps au kilomètre, et partage ta sortie
> en image ou en GPX. L'onglet Progrès suit ton objectif de la semaine, l'évolution de ton allure, tes records
> du 400 m au marathon et l'usure de tes chaussures. Tout reste sur ton iPhone, sans compte ni publicité.

**Mots-clés** : course,running,parcours,boucle,gps,plan,entraînement,fractionné,semi,marathon

**Notes pour la vérification** :
> Loop est une app de course, marche et vélo. Le mode d'arrière-plan « location » sert à enregistrer la sortie
> (distance, allure, tracé) lorsque l'utilisateur verrouille son iPhone pendant l'effort, comme une montre de sport.
> Le suivi ne démarre que lorsque l'utilisateur appuie sur « Démarrer » et s'arrête avec « Terminer ».
> Le mode « audio » sert aux annonces vocales pendant la sortie (virages, kilomètres, étapes de séance).
> Pour tester sans vous déplacer : choisissez un départ, « Tracer mes parcours », puis « Démarrer »
> et simulez une position dans Xcode (Debug › Simulate Location).

## Avant une diffusion à grande échelle

Les itinéraires sont calculés par les serveurs OSRM communautaires de FOSSGIS (ceux d'openstreetmap.org),
gratuits et sans clé, mais prévus pour un usage modéré. Si l'app attire beaucoup d'utilisateurs, passe à un
service avec clé (GraphHopper, OpenRouteService, Stadia Maps) ou à ton propre serveur OSRM : il suffit de changer
les adresses dans `Loop/Core/Routing.swift` (`RouteGenerator.routers`).

## Mode démo

Lancée avec l'argument `-LoopDemo plan|results|live|seance|coach|nuit|summary|activites|detail|progres` (Xcode › Product › Scheme › Edit Scheme › Arguments),
l'app affiche un exemple autour du canal Saint-Martin à Paris, avec un historique fictif de 10 semaines (rien n'est enregistré). C'est ce qui sert à produire les captures d'écran.
