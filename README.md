# Titan — coach de musculation pour iPhone & Apple Watch

<img src="Jarvis/Assets.xcassets/TitanLogo.imageset/TitanLogo.png" width="160" alt="Logo Titan">

> L'app s'appelle **Titan** sur l'iPhone et la Watch. Le projet Xcode et les dossiers gardent le nom technique `Jarvis` (rien à changer de ton côté).

App iOS native (SwiftUI) au style futuriste sombre « HUD » : panneaux en verre, réacteur arc cyan, or et rouge armure.
Pensée pour la prise de muscle en 3 séances haut du corps par semaine, jambes en option, sur un plateau Fitness Park.

## Version web (Safari, sans Xcode)

Le dossier `docs/` contient Titan en site web : rien à installer depuis un Mac et pas d'expiration au bout de 7 jours.

1. Ouvre https://nathbou33.github.io/Jarvis/ dans **Safari** sur l'iPhone.
2. Touche **Partager** › **Sur l'écran d'accueil**, puis ouvre Titan avec la nouvelle icône (fais-le avant d'enregistrer des séances).

Elle reprend le programme, la séance sur mesure (tu touches les muscles, elle choisit les exercices), les charges automatiques, les chronos de repos (un par personne), le rang de force, les records, les progrès et la Yanga, et marche sans réseau après la première ouverture. Les données restent dans le téléphone (Réglages › Sauvegarder mes données). Pour récupérer les séances de l'app iPhone : Réglages de l'app › Exporter mes séances (CSV), puis Réglages du site › Importer.

Ce qu'un site ne peut pas faire sur iPhone : Apple Watch, écran verrouillé, widgets, sonnerie quand le téléphone est verrouillé, deux iPhone reliés, détection d'arrivée à la salle.

## Séance sur mesure

Onglet **Séance** : touche les parties du corps (Pecs, Dos, Épaules, Biceps, Triceps, Jambes, Fessiers, Abdos), puis **Voir ma séance**. Titan choisit les exercices avec les machines de ta salle et les ajuste au temps dont tu disposes ; **Autre proposition** en choisit d'autres. **Nombre d'exercices** : « Auto » selon ta durée, ou le nombre que tu veux (les séries et les repos s'ajustent alors au temps). La même chose existe pour ajouter une séance au programme : Programme › **Nouvelle séance : je choisis les muscles**.

## Ce que fait l'app

### Nouveautés (dernière version)

- **Rang de force** : Bronze → Argent → Or → Platine → Diamant → Titan, calculé à partir de tes charges par rapport à ton poids de corps, muscle par muscle (pecs, dos, épaules, biceps, triceps, jambes) et au global. Carte sur l'accueil ; l'écran détaillé dit quoi soulever pour passer au rang suivant (« 8 reps à 70 kg »), et la fin de séance annonce les rangs gagnés. Les titres du niveau d'XP changent (Recrue, Adepte, Fidèle…) pour ne pas les confondre.

### Mise à jour du programme et du mode entre amis

- **Un chrono par personne entre amis** : à plusieurs sur un iPhone, chacun a son propre repos (son prénom, sa couleur, son compte à rebours, son exercice suivant), avec ses boutons +30 s et Passer. Valider une série ne relance plus le chrono de l'autre. Une notification par personne à la fin de son repos.
- **Supprimer un exercice de la séance** : menu ⋯ de l'exercice › **Supprimer l'exercice** (ou « Machine occupée » › « Ne pas faire cet exercice aujourd'hui »). Seulement pour la séance du jour : le programme ne change pas.
- **Programme rééquilibré** : autant de travail pour les bras que pour les gros muscles. Par semaine : biceps 12 séries, triceps 12, pecs 13, dos 10 (avant : dos 14, triceps 6). Au prochain lancement, Titan propose d'installer le nouveau programme ou de garder le tien.
- **Dips = la machine Seated Dip** : assis, tu pousses les poignées vers le bas. Les dips aux barres parallèles ne sont plus proposés dans le programme.

### Mise à jour précédente (écran verrouillé, widgets, montre)

- **L'exercice que tu fais reste affiché** : si tu commences un exercice hors de l'ordre (machine prise…), l'écran verrouillé, les widgets et la montre restent dessus jusqu'à ce qu'il soit fini, et « Valider » valide bien celui-là. Nouveau bouton ⇄ **Autre exercice** sur l'écran verrouillé, les widgets et la montre pour passer à un autre exercice sans ouvrir l'app.
- **Entre amis (2 iPhone) réparé** : reconnexion automatique quand un iPhone se verrouille, connexion plus fiable, noms qui correspondent même sans prénom, étapes et erreurs expliquées à l'écran.
- **Séance sur l'écran verrouillé, sans déverrouiller** : quand tu valides une série, l'écran verrouillé (et la Dynamic Island) affiche le compte à rebours du repos avec la série suivante déjà écrite. À la fin du repos, il passe en « C'est parti » : touche **Valider la série** et le repos suivant démarre, et ainsi de suite. Pendant le repos : **+30 s** et **Passer**.
- **Nouveaux widgets** : grand widget (jours de la semaine, tonnage, série de semaines, exercices de la prochaine séance avec bouton « Lancer », dernier record, dernière séance), widget « Prochaine séance », et pendant la séance les widgets de l'écran d'accueil deviennent une télécommande (repos, série à faire, bouton Valider).
- **Apple Watch réparée** : la montre redemande tout à l'iPhone à chaque ouverture, et l'iPhone renvoie tout dès que l'app est installée sur la montre. Nouveau : **Réglages › Apple Watch** montre où ça bloque (montre jumelée ? Titan installé sur la montre ?) avec un bouton « Envoyer mes données à la montre » et un guide « Ça ne marche pas sur ma montre ».
- **Arrivée à la salle détectée** (voir ci-dessous).

### Version d'avant

- **Repas en photo, sans clé API** : l'appareil photo s'ouvre directement, l'iPhone reconnaît le plat (pizza, poulet, pâtes, burger, kebab, sushis, salade… plus de 70 aliments) et calcule protéines et calories. Tu ajustes la quantité en un geste (½, 1, 1½, 2) et tu ajoutes. Si Titan ne reconnaît pas le plat, il propose les plats les plus courants. Avec une clé API, une estimation IA encore plus précise s'affiche en plus.
- **Démos plus claires** : l'animation zoome sur le corps, montre en pointillés la position de départ et d'arrivée, trace le chemin du geste avec une flèche, allume en orange le muscle qui travaille, et suit le vrai rythme (effort rapide, retour lent) avec la consigne en direct (« Effort · souffle », « Retour lent · inspire »).
- **Musique pilotée depuis Titan** : volume et sortie audio (AirPods, enceinte) directement dans la séance, pour toutes les apps. Pour Deezer, Spotify… les boutons ⏮ ⏯ ⏭ de Titan passent par l'app Raccourcis d'Apple (à régler une fois, 2 minutes, guide dans l'app). Apple Music se pilote sans réglage.
- **Apple Watch** : démo animée de l'exercice en cours au poignet, minuteur Yanga avec vibration, page Musique qui contrôle Deezer / Spotify / Apple Music de l'iPhone (volume avec la couronne).
- **Coach IA gratuit** : sans clé, le chat utilise l'IA d'Apple intégrée à l'iPhone (iPhone 15 Pro ou plus récent, iOS 26, Apple Intelligence activé : gratuit, même hors ligne). Sur les autres iPhone, ta question s'ouvre dans Claude (app ou claude.ai) avec tes données déjà écrites : un compte Claude gratuit suffit. La clé API reste une option payante.
- **Clé API expliquée** dans Réglages (et elle est facultative).
- **Détection d'arrivée à la salle** : une fois dans ta salle, Réglages › Arrivée à la salle › « Je suis à ma salle ». Ensuite, à chaque arrivée, l'iPhone te prévient (« Bienvenue à la salle 💪 ») et Titan remplit tout seul ton heure d'arrivée dans « Préparer la séance ». Fonctionne Titan fermé si la position est sur « Toujours » ; batterie quasi pas utilisée, rien n'est envoyé sur internet.

### Version précédente

- **Heure limite au lieu d'une durée** : tu indiques l'heure d'arrivée à la salle et l'heure à laquelle tu dois partir (raccourcis +45 min, +1 h, +1 h 30…, et du temps pour te changer). Titan remplit exactement le temps disponible, affiche « fini avant 19:25 » et, pendant la séance, l'heure limite et le temps restant (aussi sur la Watch, en rouge sous 10 min).
- **Démos animées de chaque exercice** : les 115 exercices ont une animation (position de départ → arrivée) visible directement sur la carte de l'exercice, plus une fiche « Démo & technique » : installation, exécution pas à pas, respiration, erreurs à éviter, poids à noter, **ta propre photo de la machine** et un lien vers des vidéos.
- **Titan retient tes anciennes perfs** : la séance repart de ta dernière fois **série par série** (affiché sous chaque série : « Dernière fois : 60 kg × 10 »), +1 rep là où c'est possible puis + la charge. **Pendant la séance**, une série ratée allège les suivantes et une série trop facile les alourdit (Titan le dit à voix haute). Historique complet par exercice avec courbe du 1RM.
- **Méthode 7-7-7-7** : 7 reps complètes, 7 demi-reps, 7 secondes bloqué, 7 reps complètes, à ~65 % de la charge habituelle. Écran guidé (compteur, chrono de 7 s, voix). À activer dans Réglages (dernière série des exos d'isolation ou de chaque exo) ou exercice par exercice (menu ⋯).
- **Poids par bras ou total, à chaque série** : « kg par haltère », « kg par bras », « kg total, barre comprise », « kg de la pile »… affiché sous chaque poids, sur la Watch et dans la voix. Modifiable par machine (⋯ › Nom & réglages de la machine).
- **Minuteur Yanga** : touche « Yanga » quand tu te sers ; 20 min plus tard (réglable) une notification te dit « Vous pouvez aller en rechercher ! ».
- **Musique** : Apple Music se pilote dans la séance (lecture, pause, suivant, playlist de séance lancée automatiquement si tu veux) ; Spotify, Deezer, YouTube Music et SoundCloud s'ouvrent en un geste depuis la séance (Apple ne permet pas aux autres apps de les contrôler directement : utilise ensuite l'écran verrouillé ou le Centre de contrôle).
- **Nouveau nom et nouveau logo** : Titan, le T en acier avec la barre et les reflets orange.

### Tout le reste

- **Durée de séance au choix (20 min à 2 h 30)** : Titan calcule le temps réel de chaque exercice (séries, repos, changements de machine, échauffement) et **ajoute des exercices** si tu as plus de temps ou **en retire** (puis réduit séries et repos) si tu en as moins. Pendant la séance : heure de fin estimée, avance ou retard.
- **Échauffement automatique** : séries de montée en charge (50 %, 70 %, 85 %) sur le premier gros exercice de chaque muscle.
- **Coach vocal** : annonce la série suivante, la charge, le tour de ton partenaire et la fin du repos dans tes écouteurs (la musique baisse pendant qu'il parle).
- **Entraînement entre amis** :
  - **sur un seul iPhone** : jusqu'à 4 personnes, chacun ses charges, ses records et sa progression, séries en alternance ;
  - **sur deux iPhone** : connexion directe sans internet (Bluetooth / Wi-Fi), même séance, progression de l'autre en direct.
  - Classement en fin de séance.
- **Niveaux, badges et défis** : XP à chaque séance, 8 titres (Recrue → Iron Legend), 26 badges, 4 défis par semaine.
- **Cartes à partager** (Instagram, WhatsApp…) : fin de séance, record, niveau.
- **Nutrition simple** : objectifs protéines / calories / eau selon ton poids et ton objectif, ajout rapide d'aliments, estimation d'un repas par l'IA (texte ou photo).
- **Séances guidées** : programme A / B / C (pecs-épaules-triceps, dos-biceps, épaules & bras), équilibré pour que les bras travaillent autant que le dos et les pecs, + séance jambes optionnelle, généré selon le matériel de **ta salle**.
- **Charges calculées automatiquement** : double progression (reps puis charge), conseils « monte / garde / redescends » à chaque exercice, poids de la dernière fois.
- **Séries à 65 %** (ou tout autre %) du 1RM : Titan calcule la charge, le nombre de reps et de séries, arrondit aux disques et montre le chargement de la barre.
- **Records (PR)** : **toutes les séries lues sont gardées** (option « seulement la meilleure »), les exercices inconnus sont enregistrés avec leur nom, et chaque ligne lue est listée avec ce que Titan en a fait (+ pour transformer une ligne ignorée en record). Saisie manuelle, **texte collé** ou **photo** (capture d'une autre app comme Strong ou Hevy, tableau ou écran de la salle, carnet). La lecture sur l'iPhone reconstruit les lignes et les colonnes des tableaux, comprend `100 kg × 5`, `3x8 @ 80`, `80kg 3x8`, `5 reps à 100`, `1RM 120`, les noms anglais et les livres ; si elle n'est pas sûre et qu'une clé est enregistrée, l'**IA Claude** prend le relais automatiquement. 1RM estimé, table des charges pour 1 à 15 reps, courbe d'évolution.
- **Minuteur de repos** sur l'écran verrouillé et dans la Dynamic Island (Live Activity) + notification à la fin du repos.
- **Apple Watch** (l'iPhone peut rester dans le sac) :
  - accueil : semaine en cours, série de semaines, prochaine séance, tout le programme, dernier record ;
  - **lancer une séance depuis la montre** (durée choisie avec la Digital Crown) ou une séance cardio ;
  - série en cours : touche le poids ou les reps puis **tourne la couronne pour corriger**, « Valider » ;
  - repos en anneau, +30 s / passer, vibration 10 s avant la fin et à la fin ;
  - **cardio par phases** (fractionné, HIIT…) : réglage machine à mettre, compte à rebours, vibration à chaque changement ;
  - plan complet de la séance, conseil de Titan, tes réglages de machine, dernière fois ;
  - fréquence cardiaque, calories, durée, volume, et **« Terminer » enregistre la séance** (records, Santé, widget).
- **Widgets** : écran d'accueil (petit / moyen) et écran verrouillé : séances de la semaine, prochaine séance, dernier record.
- **Progrès** : volume par semaine, courbe de force par exercice, séries par muscle (zone 10-20), historique détaillé, export CSV.
- **Corps & photos** : poids (synchronisé avec Santé), mensurations, photos avec comparateur avant / après.
- **Coach Titan (IA)** : chat qui connaît ton programme, ta salle, tes records et tes dernières séances.
- **Analyses de Titan sans clé ni internet** : bilan de la semaine, dernière séance comparée à la précédente, plateaux détectés, muscles oubliés ou trop chargés, protéines conseillées.
- **Carte de récupération musculaire** : pour chaque muscle, récupère / presque prêt / prêt / oublié, selon tes dernières séances.
- **Cardio** : dans chaque séance (échauffement ou finisher), en séance à part, ou désactivé. 9 machines (tapis, elliptique, vélos, rameur, stair climber, SkiErg, air bike), 7 programmes (zone 2, fractionné, HIIT, Tabata, pyramide, marche inclinée…), réglages à mettre sur la machine, voix à chaque phase, calories estimées.
- **Abdos automatiques** en fin de séance (réglable), avec les machines à abdos (Abdominal Crunch, Rotary Torso, chaise romaine…).
- **115 exercices aux noms des fabricants** (Chest Press, Lat Pulldown, Pec Fly / Rear Delt, Hack Squat, Hip Thrust…) avec le nom français en dessous. Tu peux **renommer chaque machine** comme dans ta salle, noter **tes réglages** (siège, dossier…) et **scanner les machines** de ta salle en photo.
- **« Machine occupée »** : une alternative pour le même muscle avec un autre matériel, en un geste.
- **Rappels d'entraînement** : jours et heure au choix, avec le nom de la prochaine séance (pas de rappel si tu t'es déjà entraîné).
- **Siri / Raccourcis** : « Lance ma séance Titan » démarre la prochaine séance.
- **Plusieurs salles** : Fitness Park, Basic-Fit, maison ou salle perso ; tu coches les machines, Titan ne propose que ce qui est faisable.

## Installer sur ton iPhone (et ta Watch)

Il faut un Mac avec **Xcode 16 ou plus récent** (le projet utilise les dossiers synchronisés d'Xcode 16).

1. Clone le dépôt puis ouvre `Jarvis.xcodeproj`.
2. Dans Xcode, sélectionne le projet **Jarvis** puis, pour **chacune des 3 cibles** (`Jarvis`, `JarvisWatch`, `JarvisWidgetsExtension`) : onglet **Signing & Capabilities**, choisis ton **Team** (ton identifiant Apple suffit).
3. Si Xcode dit que l'identifiant est déjà pris : onglet **Build Settings** du projet, cherche `JARVIS_BUNDLE_PREFIX` et remplace `com.nathbou33` par quelque chose d'unique (ex. `com.tonprenom.muscu`). Les 3 cibles suivent automatiquement.
4. Branche ton iPhone, choisis-le en haut d'Xcode, schéma **Jarvis**, puis ▶︎ (Cmd + R).
5. Sur l'iPhone : Réglages › Général › VPN et gestion de l'appareil › fais confiance à ton profil développeur (première fois seulement). Active aussi le **mode développeur** si iOS le demande.
6. L'app Watch s'installe avec l'app iPhone : voir ci-dessous.

### Installer sur l'Apple Watch

1. La montre doit être **jumelée à ton iPhone**, déverrouillée et sur ton poignet, Bluetooth et Wi-Fi de l'iPhone activés. Branche l'iPhone au Mac.
2. Sur la montre : **Réglages › Confidentialité et sécurité › Mode développeur** › active-le, la montre redémarre, confirme. (Si l'option n'apparaît pas : fais une fois l'étape 3, elle apparaît ensuite.) **Sans le mode développeur, l'app ne s'installe pas ou ne s'ouvre pas sur la montre.**
3. Dans Xcode, cible **JarvisWatch** › **Signing & Capabilities** : la **même Team** que l'app iPhone.
4. En haut d'Xcode, à gauche du ▶︎ : choisis le schéma **JarvisWatch**, puis à droite ta montre (« Apple Watch de … via iPhone »). Touche ▶︎. La première fois, Xcode prépare la montre : 5 à 10 minutes, laisse faire.
5. Autre méthode : sur l'iPhone, app **Watch › Ma montre**, descends jusqu'à **Titan** › **Installer**.
6. Sur la montre, ouvre Titan et accepte Santé et notifications. Puis sur l'iPhone : **Réglages › Apple Watch › Envoyer mes données à la montre**.

Toujours rien ? **Réglages › Apple Watch** dans Titan (iPhone) te dit où ça bloque. Envoie-moi aussi le texte exact de l'erreur Xcode s'il y en a une. Avec un compte Apple gratuit, l'app expire au bout de 7 jours sur l'iPhone et la montre : relance ▶︎ chaque semaine.

Pendant une séance, fais défiler les pages avec la couronne : série en cours → démo de l'exercice → Yanga → musique → plan → statistiques.

### Compte Apple gratuit ou payant ?

- **Compte gratuit** : l'app fonctionne, mais doit être réinstallée depuis Xcode tous les **7 jours**. Certaines capacités (App Groups pour les widgets, HealthKit) peuvent être refusées : dans ce cas, supprime la capacité concernée dans *Signing & Capabilities*. L'app reste utilisable sans (widgets non mis à jour / pas de Santé).
- **Apple Developer Program (99 €/an)** : tout fonctionne, installation valable 1 an.

## Activer l'IA (coach + lecture IA des photos)

**C'est quoi une clé API ?** Un mot de passe qui permet à Titan d'utiliser l'intelligence artificielle Claude sur internet. **Tu n'en as pas besoin** : sans clé, tout marche (séances, charges, démos, repas en photo, records en photo, analyses). La clé ajoute seulement le chat libre avec le coach et des estimations IA plus précises.

Le chat IA est **optionnel** : il n'est pas inclus dans un abonnement Claude (claude.ai), c'est un service séparé facturé à l'usage.

1. Crée un compte sur [console.anthropic.com](https://console.anthropic.com), ajoute un moyen de paiement et quelques euros de crédit (5 € suffisent pour des centaines de questions), puis *API Keys* › **Create Key**.
2. Dans Titan : ⚙︎ Réglages › *Titan IA (Claude)* › colle la clé › Enregistrer.

La clé est stockée **chiffrée dans le trousseau** de l'iPhone, jamais dans le code ni dans un fichier, et n'est envoyée qu'à Anthropic. L'usage est facturé à la requête (quelques centimes par question ou par photo). Sans clé, tout le reste de l'app fonctionne (lecture des photos sur l'iPhone comprise).

## Premier lancement

L'assistant te demande ton prénom, ton objectif, ta salle (Fitness Park pré-coché : décoche ce qui manque dans ton club), le nombre de séances, les jambes en option, tes muscles prioritaires et l'intensité par défaut (65 %). Titan génère ensuite le programme. Tout reste modifiable dans Réglages et Programme.

## Organisation du code

```
Jarvis/            App iPhone
  App/             Point d'entrée, onglets
  Model/           Données (SwiftData), bibliothèque d'exercices, calculs de force, programme
  Services/        Moteur de séance, Santé, Watch, Claude, lecture photo
  Design/          Thème (verre, néon, réacteur arc)
  Views/           Écrans : Accueil, Séance, Amis, Records, Progrès, Corps, Nutrition, Coach, Réglages, Programme, Partage
JarvisWatch/       App Apple Watch
JarvisWidgets/     Widgets + Live Activity (Dynamic Island)
Shared/            Code commun aux 3 cibles
Config/            Entitlements et Info.plist complémentaires
tools/gen_project.py  Régénère Jarvis.xcodeproj si besoin
```

## Séance à deux iPhone

Les deux téléphones doivent avoir Titan, le Bluetooth et le Wi-Fi activés (pas besoin de réseau). La première fois, iOS demande l'autorisation « réseau local » : accepte-la.

1. Ton ami : onglet Séance › **Rejoindre la séance d'un ami**.
2. Toi : choisis la séance › **Amis · 2 iPhone** › touche son iPhone.
3. Il accepte : la séance démarre sur les deux téléphones.

## Si la compilation affiche des erreurs

Le code a été écrit sans pouvoir être compilé sur un Mac. Si Xcode affiche des erreurs au premier build, copie-les (menu *Report navigator* ou clic droit › *Copy*) et envoie-les : elles seront corrigées.

## Idées de design (pour plus tard)

Les propositions de style sont gardées ici, rien n'est encore appliqué à l'app :
https://claude.ai/artifact/DAGt7ZN3ht3GcmFENVZo7D

12 styles, chacun avec l'écran d'accueil et l'écran de séance : A à H, puis I · Carbone, J · Glace, K · Tuiles et L · Noir & blanc.
Le jour où tu en choisis un (ou un mélange), il suffit de le dire pour l'appliquer à l'iPhone, aux widgets, à l'écran verrouillé et à la Watch.

## Avertissement

Les 1RM et pourcentages sont des estimations issues des tables d'entraînement classiques. En cas de douleur, arrête l'exercice et consulte un professionnel de santé.
