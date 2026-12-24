export const NOM = 'Bonsuivi'
export const PRIX_MENSUEL = 19
export const MAX_DEVIS_PAR_JOUR = 40

export interface Env {
  DB: D1Database
  ADRESSE_SITE: string
  ADRESSE_ENVOI: string
  ADMIN_EMAIL?: string
  RESEND_API_KEY?: string
  DEV?: string
  EDITEUR_NOM: string
  EDITEUR_ADRESSE: string
  EDITEUR_SIREN: string
  CONTACT_EMAIL: string
}

export interface Compte {
  id: number
  email: string
  nom: string
  entreprise: string
  telephone: string
  sequence: string | null
}

export type Statut = 'attente' | 'a_rappeler' | 'accepte' | 'refuse' | 'arrete'
export type Reponse = 'oui' | 'question' | 'non' | 'stop'

export interface Devis {
  id: number
  compte_id: number
  jeton: string
  client_nom: string
  client_email: string
  objet: string
  montant_centimes: number
  envoye_le: string
  statut: Statut
  reponse: Reponse | null
  reponse_texte: string
  repondu_le: string | null
  nb_reponses: number
}

export interface Relance {
  id: number
  devis_id: number
  rang: number
  prevue_le: string
  statut: 'prevue' | 'envoi' | 'envoyee' | 'annulee' | 'echec'
  annoncee_le: string | null
  envoyee_le: string | null
}
