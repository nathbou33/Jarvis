# Jarvis — coach de musculation pour iPhone & Apple Watch

App iOS native (SwiftUI) au style futuriste sombre « HUD » : panneaux en verre, réacteur arc cyan, or et rouge armure.
Pensée pour la prise de muscle en 3 séances haut du corps par semaine, jambes en option, sur un plateau Fitness Park.

## Ce que fait l'app

- **Durée de séance au choix (20 min à 2 h 30)** : Jarvis calcule le temps réel de chaque exercice (séries, repos, changements de machine, échauffement) et **ajoute des exercices** si tu as plus de temps ou **en retire** (puis réduit séries et repos) si tu en as moins. Pendant la séance : heure de fin estimée, avance ou retard.
- **Échauffement automatique** : séries de montée en charge (50 %, 70 %, 85 %) sur le premier gros exercice de chaque muscle.
- **Coach vocal** : annonce la série suivante, la charge, le tour de ton partenaire et la fin du repos dans tes écouteurs (la musique baisse pendant qu'il parle).
- **Entraînement entre amis** :
  - **sur un seul iPhone** : jusqu'à 4 personnes, chacun ses charges, ses records et sa progression, séries en alternance ;
  - **sur deux iPhone** : connexion directe sans internet (Bluetooth / Wi-Fi), même séance, progression de l'autre en direct.
  - Classement en fin de séance.
- **Niveaux, badges et défis** : XP à chaque séance, 8 rangs (Recrue → Iron Legend), 26 badges, 4 défis par semaine.
- **Cartes à partager** (Instagram, WhatsApp…) : fin de séance, record, niveau.
- **Nutrition simple** : objectifs protéines / calories / eau selon ton poids et ton objectif, ajout rapide d'aliments, estimation d'un repas par l'IA (texte ou photo).
- **Séances guidées** : programme A / B / C (pecs-épaules-triceps, dos-biceps, focus épaules & bras) + séance jambes optionnelle, généré selon le matériel de **ta salle**.
- **Charges calculées automatiquement** : double progression (reps puis charge), conseils « monte / garde / redescends » à chaque exercice, poids de la dernière fois.
- **Séries à 65 %** (ou tout autre %) du 1RM : Jarvis calcule la charge, le nombre de reps et de séries, arrondit aux disques et montre le chargement de la barre.
- **Records (PR)** : saisie manuelle, **texte collé** ou **photo** (capture d'une autre app comme Strong ou Hevy, tableau ou écran de la salle, carnet). La lecture sur l'iPhone reconstruit les lignes et les colonnes des tableaux, comprend `100 kg × 5`, `3x8 @ 80`, `80kg 3x8`, `5 reps à 100`, `1RM 120`, les noms anglais et les livres ; si elle n'est pas sûre et qu'une clé est enregistrée, l'**IA Claude** prend le relais automatiquement. 1RM estimé, table des charges pour 1 à 15 reps, courbe d'évolution.
- **Minuteur de repos** sur l'écran verrouillé et dans la Dynamic Island (Live Activity) + notification à la fin du repos.
- **Apple Watch** : série en cours, bouton « Série faite », repos avec vibration, fréquence cardiaque et calories enregistrées dans Santé.
- **Widgets** : écran d'accueil (petit / moyen) et écran verrouillé : séances de la semaine, prochaine séance, dernier record.
- **Progrès** : volume par semaine, courbe de force par exercice, séries par muscle (zone 10-20), historique détaillé, export CSV.
- **Corps & photos** : poids (synchronisé avec Santé), mensurations, photos avec comparateur avant / après.
- **Coach Jarvis (IA)** : chat qui connaît ton programme, ta salle, tes records et tes dernières séances.
- **Plusieurs salles** : Fitness Park, Basic-Fit, maison ou salle perso ; tu coches les machines, Jarvis ne propose que ce qui est faisable.

## Installer sur ton iPhone (et ta Watch)

Il faut un Mac avec **Xcode 16 ou plus récent** (le projet utilise les dossiers synchronisés d'Xcode 16).

1. Clone le dépôt puis ouvre `Jarvis.xcodeproj`.
2. Dans Xcode, sélectionne le projet **Jarvis** puis, pour **chacune des 3 cibles** (`Jarvis`, `JarvisWatch`, `JarvisWidgetsExtension`) : onglet **Signing & Capabilities**, choisis ton **Team** (ton identifiant Apple suffit).
3. Si Xcode dit que l'identifiant est déjà pris : onglet **Build Settings** du projet, cherche `JARVIS_BUNDLE_PREFIX` et remplace `com.nathbou33` par quelque chose d'unique (ex. `com.tonprenom.muscu`). Les 3 cibles suivent automatiquement.
4. Branche ton iPhone, choisis-le en haut d'Xcode, schéma **Jarvis**, puis ▶︎ (Cmd + R).
5. Sur l'iPhone : Réglages › Général › VPN et gestion de l'appareil › fais confiance à ton profil développeur (première fois seulement). Active aussi le **mode développeur** si iOS le demande.
6. L'app Watch s'installe avec l'app iPhone (app Watch sur l'iPhone › Jarvis › Installer si besoin).

### Compte Apple gratuit ou payant ?

- **Compte gratuit** : l'app fonctionne, mais doit être réinstallée depuis Xcode tous les **7 jours**. Certaines capacités (App Groups pour les widgets, HealthKit) peuvent être refusées : dans ce cas, supprime la capacité concernée dans *Signing & Capabilities*. L'app reste utilisable sans (widgets non mis à jour / pas de Santé).
- **Apple Developer Program (99 €/an)** : tout fonctionne, installation valable 1 an.

## Activer l'IA (coach + lecture IA des photos)

1. Crée un compte sur [console.anthropic.com](https://console.anthropic.com), ajoute un moyen de paiement et crée une **clé API**.
2. Dans Jarvis : ⚙︎ Réglages › *Jarvis IA (Claude)* › colle la clé › Enregistrer.

La clé est stockée **chiffrée dans le trousseau** de l'iPhone, jamais dans le code ni dans un fichier, et n'est envoyée qu'à Anthropic. L'usage est facturé à la requête (quelques centimes par question ou par photo). Sans clé, tout le reste de l'app fonctionne (lecture des photos sur l'iPhone comprise).

## Premier lancement

L'assistant te demande ton prénom, ton objectif, ta salle (Fitness Park pré-coché : décoche ce qui manque dans ton club), le nombre de séances, les jambes en option, tes muscles prioritaires et l'intensité par défaut (65 %). Jarvis génère ensuite le programme. Tout reste modifiable dans Réglages et Programme.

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

Les deux téléphones doivent avoir Jarvis, le Bluetooth et le Wi-Fi activés (pas besoin de réseau). La première fois, iOS demande l'autorisation « réseau local » : accepte-la.

1. Ton ami : onglet Séance › **Rejoindre la séance d'un ami**.
2. Toi : choisis la séance › **Amis · 2 iPhone** › touche son iPhone.
3. Il accepte : la séance démarre sur les deux téléphones.

## Si la compilation affiche des erreurs

Le code a été écrit sans pouvoir être compilé sur un Mac. Si Xcode affiche des erreurs au premier build, copie-les (menu *Report navigator* ou clic droit › *Copy*) et envoie-les : elles seront corrigées.

## Avertissement

Les 1RM et pourcentages sont des estimations issues des tables d'entraînement classiques. En cas de douleur, arrête l'exercice et consulte un professionnel de santé.
