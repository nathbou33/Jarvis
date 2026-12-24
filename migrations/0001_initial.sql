CREATE TABLE liste_attente (
  id INTEGER PRIMARY KEY,
  email TEXT NOT NULL UNIQUE,
  metier TEXT NOT NULL DEFAULT '',
  devis_par_mois TEXT NOT NULL DEFAULT '',
  cree_le TEXT NOT NULL,
  signale INTEGER NOT NULL DEFAULT 0,
  invite_le TEXT
);

CREATE TABLE comptes (
  id INTEGER PRIMARY KEY,
  email TEXT NOT NULL UNIQUE,
  nom TEXT NOT NULL DEFAULT '',
  entreprise TEXT NOT NULL DEFAULT '',
  telephone TEXT NOT NULL DEFAULT '',
  -- Les trois messages : [{ delai, objet, corps }]. NULL = textes par défaut.
  sequence TEXT,
  cree_le TEXT NOT NULL
);

-- Liens de connexion à usage unique. Seule l'empreinte du jeton est gardée.
CREATE TABLE liens_connexion (
  empreinte TEXT PRIMARY KEY,
  compte_id INTEGER NOT NULL REFERENCES comptes(id) ON DELETE CASCADE,
  cree_le TEXT NOT NULL,
  expire_le TEXT NOT NULL
);
CREATE INDEX liens_par_compte ON liens_connexion(compte_id, cree_le);

CREATE TABLE sessions (
  empreinte TEXT PRIMARY KEY,
  compte_id INTEGER NOT NULL REFERENCES comptes(id) ON DELETE CASCADE,
  expire_le TEXT NOT NULL
);

CREATE TABLE devis (
  id INTEGER PRIMARY KEY,
  compte_id INTEGER NOT NULL REFERENCES comptes(id) ON DELETE CASCADE,
  jeton TEXT NOT NULL UNIQUE,
  client_nom TEXT NOT NULL,
  client_email TEXT NOT NULL,
  objet TEXT NOT NULL,
  montant_centimes INTEGER NOT NULL,
  envoye_le TEXT NOT NULL,
  statut TEXT NOT NULL DEFAULT 'attente'
    CHECK (statut IN ('attente', 'a_rappeler', 'accepte', 'refuse', 'arrete')),
  reponse TEXT CHECK (reponse IN ('oui', 'question', 'non', 'stop')),
  reponse_texte TEXT NOT NULL DEFAULT '',
  repondu_le TEXT,
  nb_reponses INTEGER NOT NULL DEFAULT 0,
  cree_le TEXT NOT NULL
);
CREATE INDEX devis_par_compte ON devis(compte_id, statut);

CREATE TABLE relances (
  id INTEGER PRIMARY KEY,
  devis_id INTEGER NOT NULL REFERENCES devis(id) ON DELETE CASCADE,
  rang INTEGER NOT NULL,
  prevue_le TEXT NOT NULL,
  statut TEXT NOT NULL DEFAULT 'prevue'
    CHECK (statut IN ('prevue', 'envoi', 'envoyee', 'annulee', 'echec')),
  -- Jour où l'artisan a été prévenu. Sans lui, la relance ne part pas.
  annoncee_le TEXT,
  reservee_le TEXT,
  envoyee_le TEXT,
  essais INTEGER NOT NULL DEFAULT 0
);
CREATE INDEX relances_a_traiter ON relances(statut, prevue_le);
CREATE INDEX relances_par_devis ON relances(devis_id, rang);

-- Boîte d'envoi locale, remplie seulement quand DEV=1.
CREATE TABLE courriels_dev (
  id INTEGER PRIMARY KEY,
  destinataire TEXT NOT NULL,
  expediteur TEXT NOT NULL,
  sujet TEXT NOT NULL,
  texte TEXT NOT NULL,
  html TEXT NOT NULL,
  cree_le TEXT NOT NULL
);
