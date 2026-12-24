import { ajouterJours, estUneDate } from './dates'
import type { Etape } from './messages'

export type Champs = Record<string, string>
export type Erreurs = Record<string, string>

export function champs(corps: Record<string, unknown>): Champs {
  return Object.fromEntries(
    Object.entries(corps).map(([k, v]) => [k, typeof v === 'string' ? v.replace(/\r\n/g, '\n').trim() : '']),
  )
}

export const emailValide = (s: string) => s.length <= 254 && /^[^\s@<>"',;]+@[^\s@<>"',;]+\.[^\s@<>"',;.]{2,}$/.test(s)

/** « 1 840,50 € » → 184050. Null si ce n'est pas un montant. */
export function enCentimes(s: string): number | null {
  const net = s.replace(/[\s\u00a0\u202f€]/g, '').replace(',', '.')
  if (!/^\d{1,8}(\.\d{1,2})?$/.test(net)) return null
  const c = Math.round(Number(net) * 100)
  return c > 0 ? c : null
}

export function lireDevis(c: Champs, aujourdhui: string) {
  const erreurs: Erreurs = {}
  const uneLigne = (s = '') => s.replace(/\s+/g, ' ').trim()
  const client_nom = uneLigne(c.client_nom)
  const client_email = (c.client_email ?? '').toLowerCase()
  const objet = uneLigne(c.objet).replace(/[.\s]+$/, '')
  const montant = enCentimes(c.montant ?? '')
  const envoye_le = c.envoye_le ?? ''

  if (!client_nom) erreurs.client_nom = 'Indiquez le nom du client.'
  else if (client_nom.length > 80) erreurs.client_nom = 'Ce nom est trop long (80 caractères au plus).'
  if (!emailValide(client_email)) erreurs.client_email = 'Cette adresse mail ne semble pas complète.'
  if (!objet) erreurs.objet = 'Dites en quelques mots de quoi il s’agit.'
  else if (objet.length > 120) erreurs.objet = 'Faites plus court (120 caractères au plus).'
  if (montant === null) erreurs.montant = 'Écrivez un montant, par exemple 1840 ou 1840,50.'
  if (!estUneDate(envoye_le)) erreurs.envoye_le = 'Indiquez la date d’envoi du devis.'
  else if (envoye_le > aujourdhui) erreurs.envoye_le = 'Cette date est dans le futur.'
  else if (envoye_le < ajouterJours(aujourdhui, -365)) erreurs.envoye_le = 'Ce devis a plus d’un an.'

  return { erreurs, devis: { client_nom, client_email, objet, montant_centimes: montant ?? 0, envoye_le } }
}

export function lireReglages(c: Champs) {
  const erreurs: Erreurs = {}
  const nom = c.nom ?? ''
  const entreprise = c.entreprise ?? ''
  const telephone = c.telephone ?? ''
  if (!nom || nom.length > 80) erreurs.nom = 'Indiquez votre nom (80 caractères au plus).'
  if (!entreprise || entreprise.length > 80) erreurs.entreprise = 'Indiquez votre entreprise (80 caractères au plus).'
  if (telephone && !/^[+\d][\d .()-]{5,24}$/.test(telephone)) erreurs.telephone = 'Ce numéro ne semble pas complet.'

  const sequence: Etape[] = [0, 1, 2].map((i) => ({
    delai: Number(c[`delai${i}`]),
    objet: c[`objet${i}`] ?? '',
    corps: c[`corps${i}`] ?? '',
  }))
  sequence.forEach((e, i) => {
    const avant = sequence[i - 1]?.delai ?? 0
    if (!Number.isInteger(e.delai) || e.delai < 1 || e.delai > 90) erreurs[`delai${i}`] = 'Entre 1 et 90 jours.'
    else if (e.delai <= avant) erreurs[`delai${i}`] = 'Il faut plus de jours que pour le message d’avant.'
    if (!e.objet || e.objet.length > 150) erreurs[`objet${i}`] = 'Il faut un objet (150 caractères au plus).'
    if (!e.corps || e.corps.length > 2000) erreurs[`corps${i}`] = 'Il faut un message (2 000 caractères au plus).'
  })
  return { erreurs, reglages: { nom, entreprise, telephone, sequence } }
}
