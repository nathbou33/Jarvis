# Prompt pour recréer l'app Titan

Copie tout ce qui est sous la ligne et colle-le dans une nouvelle conversation (Claude Code, Claude, ou une autre IA qui écrit du code).

---

Tu es un développeur iOS expert. Construis **Titan**, une app native de coach de musculation pour **iPhone, Apple Watch et widgets**, entièrement en **français**.

## Pour qui

Une personne qui fait de la prise de muscle, 3 séances haut du corps par semaine (+ jambes en option), dans une salle Fitness Park (ou Basic-Fit, maison, salle perso). Elle s'entraîne parfois avec des amis. Elle veut que l'app décide des charges à sa place et qu'elle puisse tout faire depuis l'écran verrouillé ou la montre, sans sortir le téléphone du sac.

## Technique

- **SwiftUI**, **SwiftData**, `@Observable`, iOS 17 minimum (fonctions iOS 26 activées seulement si disponibles), watchOS 10.
- 3 cibles : app iPhone, app Apple Watch, extension Widgets (widgets + Live Activity). Un dossier `Shared/` pour le code commun.
- Projet Xcode 16 avec dossiers synchronisés. Préfixe de bundle dans une variable de build (`com.example`) pour que chacun puisse le changer.
- App Group pour partager les données avec les widgets. HealthKit, notifications, ActivityKit, WatchConnectivity, MultipeerConnectivity, CoreLocation, Vision (lecture de texte), AppIntents.
- **Aucune clé API dans le code.** La clé Claude (optionnelle) est collée par l'utilisateur dans Réglages et stockée dans le **trousseau**. Tout doit marcher sans clé et sans internet.
- Code commenté en anglais, interface en français, virgule décimale française (42,5 kg).

## Premier lancement

Assistant : prénom, objectif, salle (Fitness Park pré-coché, on décoche les machines absentes), nombre de séances, jambes en option, muscles prioritaires, intensité par défaut (65 % du 1RM). Titan génère le programme. Tout reste modifiable.

## Programme et exercices

- Programme A / B / C (pecs-épaules-triceps, dos-biceps, épaules & bras) + jambes optionnelle, généré selon le matériel de la salle. **Équilibré** : par semaine environ biceps 12 séries, triceps 12, pecs 13, dos 10 (les bras ne doivent pas être moins travaillés que le dos).
- Pour les triceps, « dips » = la **machine Seated Dip** (assis, on pousse les poignées vers le bas), jamais des dips lestés aux barres.
- **115 exercices aux noms des fabricants** (Chest Press, Lat Pulldown, Pec Fly / Rear Delt, Hack Squat, Hip Thrust…) avec le nom français dessous. Chaque machine se renomme, garde ses réglages (siège, dossier…) et une photo.
- Pour chaque exercice : **animation de démo** (zoom sur le corps, positions de départ et d'arrivée en pointillés, trajet du geste avec une flèche, muscle travaillé en orange, vrai rythme : effort rapide, retour lent, consigne en direct) + fiche technique (installation, exécution, respiration, erreurs, lien vidéo).
- Unité de poids par exercice : « kg par haltère », « kg par bras », « kg total, barre comprise », « kg de la pile ».
- « Machine occupée » : alternative pour le même muscle en un geste.
- Abdos automatiques en fin de séance (réglable).

## Préparer la séance

- On indique **l'heure d'arrivée** et **l'heure à laquelle il faut partir** (raccourcis +45 min, +1 h, +1 h 30, temps pour se changer). Titan calcule le temps réel de chaque exercice (séries, repos, changements de machine, échauffement) et **ajoute ou retire des exercices** pour remplir exactement le temps. Affiche « fini avant 19:25 ».
- **Arrivée à la salle détectée** : l'utilisateur enregistre une fois la position de sa salle ; ensuite une zone de 120 m déclenche la notification « Bienvenue à la salle 💪 » et remplit l'heure d'arrivée. Marche app fermée, rien n'est envoyé sur internet.
- Cardio : dans la séance (échauffement ou finisher), en séance à part, ou désactivé. 9 machines, 7 programmes (zone 2, fractionné, HIIT, Tabata, pyramide, marche inclinée…), réglages à mettre sur la machine, voix à chaque phase.

## Charges automatiques

- **Double progression** : on repart de la dernière fois **série par série** (« Dernière fois : 60 kg × 10 »), +1 rep si possible, puis + la charge.
- Séries à un % du 1RM (65 % par défaut) : charge arrondie aux disques, schéma de chargement de la barre.
- **Pendant la séance** : une série ratée allège les suivantes, une série trop facile les alourdit (et le coach vocal le dit).
- Échauffement automatique (50 %, 70 %, 85 %) sur le premier gros exercice de chaque muscle.
- Méthode **7-7-7-7** en option (7 reps, 7 demi-reps, 7 s bloqué, 7 reps à ~65 %), écran guidé avec compteur, chrono et voix.

## Pendant la séance

- Liste des exercices, séries à cocher, poids et reps modifiables. Bouton **Supprimer l'exercice** (pour la séance du jour seulement) si une machine est prise ou qu'on ne veut pas le faire. Changer un poids reporte la valeur sur les séries suivantes qui avaient l'ancienne.
- **L'exercice en cours est celui que l'utilisateur a touché en dernier**, même hors de l'ordre du programme (machine prise). L'écran verrouillé, les widgets et la montre restent dessus jusqu'à ce qu'il soit fini. Bouton **⇄ Autre exercice** pour passer au prochain exercice non fini.
- Minuteur de repos, +30 s, Passer, notification de fin de repos. Heure de fin estimée, avance / retard, temps restant avant l'heure limite (rouge sous 10 min).
- **Coach vocal** dans les écouteurs (la musique baisse pendant qu'il parle) : série suivante, charge, tour du partenaire, fin du repos.
- **Musique** : volume et sortie audio (AirPods…) dans la séance ; Apple Music pilotée directement ; Spotify / Deezer pilotés via l'app Raccourcis (guide dans l'app).
- **Minuteur Yanga** : 20 min après s'être servi, notification « Vous pouvez aller en rechercher ! ».
- Fin de séance : résumé, records battus, XP, carte à partager.

## Écran verrouillé et Dynamic Island (Live Activity)

- Quand une série est validée : compte à rebours du repos avec la série suivante déjà écrite, boutons **+30 s** et **Passer**.
- À la fin du repos (via `staleDate`), l'écran passe en « C'est parti » avec le bouton **Valider la série** : on valide sans déverrouiller, le repos suivant démarre, et ainsi de suite.
- Boutons faits avec `LiveActivityIntent` (exécutés dans le processus de l'app).

## Widgets

- Petit / moyen / grand + écran verrouillé : jours de la semaine, tonnage, série de semaines, prochaine séance avec ses exercices et un bouton « Lancer », dernier record, dernière séance.
- Widget « Prochaine séance ».
- Pendant une séance, les widgets deviennent une télécommande (repos, série à faire, Valider, Autre exercice).

## Apple Watch

- Accueil : semaine, série de semaines, prochaine séance, programme, dernier record.
- Lancer une séance depuis la montre (durée à la Digital Crown) ou une séance cardio.
- Série en cours : toucher le poids ou les reps puis tourner la couronne, « Valider », « Autre exercice ».
- Repos en anneau, +30 s / Passer, vibration 10 s avant la fin et à la fin.
- Pages : série → démo animée → Yanga → musique (volume à la couronne) → plan → statistiques (fréquence cardiaque, calories, durée, volume).
- « Terminer » enregistre la séance (records, Santé, widget).
- La montre redemande tout à l'iPhone à chaque ouverture ; l'iPhone renvoie tout dès que l'app est installée. Dans Réglages iPhone, un écran **Apple Watch** montre où ça bloque (jumelée ? installée ? joignable ?) avec « Envoyer mes données à la montre » et un guide d'installation.

## Entre amis

- **Sur un seul iPhone** : jusqu'à 4 personnes, chacun ses charges, records et progression, séries en alternance (« au tour de … »). **Un chrono de repos par personne** (prénom, couleur, compte à rebours, +30 s / Passer chacun) : valider une série ne relance pas le chrono de l'autre.
- **Sur deux iPhone** : connexion directe sans internet (MultipeerConnectivity), même séance, progression de l'autre en direct. Doit **se reconnecter tout seul** quand un iPhone se verrouille ou revient au premier plan. Afficher l'état de chaque téléphone (invitation, connexion, connecté, refusé, perdu) et expliquer l'autorisation « réseau local ».
- Classement en fin de séance.

## Records (PR)

- Saisie manuelle, texte collé ou **photo** (capture de Strong / Hevy, tableau de la salle, carnet). Lecture sur l'iPhone avec Vision : reconstruit lignes et colonnes, comprend `100 kg × 5`, `3x8 @ 80`, `80kg 3x8`, `5 reps à 100`, `1RM 120`, noms anglais, livres.
- Toutes les séries lues sont gardées (option « seulement la meilleure »), chaque ligne lue est listée avec ce que Titan en a fait.
- Si une clé est enregistrée et que la lecture n'est pas sûre, Claude prend le relais.
- 1RM estimé, table des charges de 1 à 15 reps, courbe d'évolution.

## Progrès, corps, nutrition

- Volume par semaine, courbe de force par exercice, séries par muscle (zone 10-20), historique, export CSV.
- **Carte de récupération** par muscle (récupère / presque prêt / prêt / oublié).
- Analyses sans IA : bilan de la semaine, comparaison avec la séance précédente, plateaux, muscles oubliés.
- Poids (synchronisé avec Santé), mensurations, photos avant / après.
- Nutrition : objectifs protéines / calories / eau. **Repas en photo sans clé** : l'iPhone reconnaît le plat (70+ aliments), calcule protéines et calories, quantité ½ / 1 / 1½ / 2. Avec une clé, estimation IA en plus.

## Coach IA

- Chat qui connaît le programme, la salle, les records et les dernières séances.
- Sans clé : IA d'Apple sur l'iPhone (FoundationModels, si disponible) ; sinon la question s'ouvre dans l'app Claude / claude.ai avec les données déjà écrites.
- Avec clé (optionnelle, payante, expliquée simplement dans Réglages) : appel direct à l'API Claude.

## Motivation et divers

- XP, 8 titres (Recrue → Iron Legend), 26 badges, 4 défis par semaine.
- **Rang de force** (séparé de l'XP) : Bronze, Argent, Or, Platine, Diamant, Titan. 1RM estimé des 6 derniers mois (reps plafonnées à 12) divisé par le poids de corps, avec des seuils par muscle (pecs, dos, épaules, biceps, triceps, jambes) et un coefficient par exercice ; barème hommes / femmes au choix. Rang général = moyenne. Pour chaque muscle, dire quoi soulever pour le rang suivant, et annoncer les rangs gagnés en fin de séance.
- Cartes à partager (fin de séance, record, niveau).
- Rappels d'entraînement (jours et heure, pas de rappel si déjà entraîné).
- Siri / Raccourcis : « Lance ma séance Titan ».
- Plusieurs salles avec leurs machines.

## Style

Sombre, sobre et lisible en salle : gros chiffres, gros boutons (44 pt minimum), une seule couleur d'accent pour l'action principale. Logo : un T en acier avec une barre et des reflets orange.

## À livrer

1. Le projet Xcode complet (3 cibles) qui compile sans erreur.
2. Un README en français : ce que fait l'app, installation sur iPhone et Apple Watch pas à pas (Team, mode développeur, compte gratuit = réinstaller tous les 7 jours), activer la clé IA, séance à deux iPhone.
3. Avance par étapes : d'abord la séance et les charges, puis l'écran verrouillé et la montre, puis le reste. Après chaque étape, dis ce qui marche et ce qui reste.
