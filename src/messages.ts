import type { Compte, Devis } from './config'
import { dateLongue } from './dates'

export interface Etape {
  delai: number
  objet: string
  corps: string
}

export const SEQUENCE_PAR_DEFAUT: Etape[] = [
  {
    delai: 3,
    objet: 'Votre devis pour {objet}',
    corps: `Bonjour {client},

Je vous ai envoyé le {date} un devis de {montant} pour {objet}. L'avez-vous bien reçu ?

Si un point n'est pas clair ou si vous voulez changer quelque chose, dites-le-moi, on regarde ça ensemble.

Bonne journée,`,
  },
  {
    delai: 8,
    objet: 'Où en êtes-vous pour {objet} ?',
    corps: `Bonjour {client},

Je reviens vers vous au sujet du devis pour {objet}.

Avez-vous pu y réfléchir ? Si c'est une question de budget ou de date, on peut en parler, il y a souvent moyen de s'arranger.

Bonne journée,`,
  },
  {
    delai: 15,
    objet: 'Je garde votre devis de côté ?',
    corps: `Bonjour {client},

Sans nouvelles de votre part, je pense que le projet pour {objet} est mis de côté pour l'instant. C'est mon dernier message à ce sujet.

Si vous voulez le reprendre plus tard, répondez simplement à ce mail et je mettrai le devis à jour.

Bonne continuation,`,
  },
]

export function sequenceDe(compte: Pick<Compte, 'sequence'>): Etape[] {
  return compte.sequence ? (JSON.parse(compte.sequence) as Etape[]) : SEQUENCE_PAR_DEFAUT
}

export function euros(centimes: number): string {
  const rond = centimes % 100 === 0
  return new Intl.NumberFormat('fr-FR', {
    style: 'currency',
    currency: 'EUR',
    minimumFractionDigits: rond ? 0 : 2,
  })
    .format(centimes / 100)
    .replace(/\u202f/g, '\u00a0') // l'espace fine se voit à peine dans nos polices
}

type Contenu = Pick<Devis, 'client_nom' | 'objet' | 'montant_centimes' | 'envoye_le'>
type Signataire = Pick<Compte, 'nom' | 'entreprise' | 'telephone'>

export const signature = (c: Signataire): string => [c.nom, c.entreprise, c.telephone].filter(Boolean).join('\n')

export function rediger(etape: Etape, devis: Contenu, compte: Signataire): { sujet: string; texte: string } {
  const valeurs: Record<string, string> = {
    client: devis.client_nom,
    objet: devis.objet,
    montant: euros(devis.montant_centimes),
    date: dateLongue(devis.envoye_le),
    entreprise: compte.entreprise,
  }
  const remplir = (s: string) => s.replace(/\{(\w+)\}/g, (tout, cle: string) => valeurs[cle] ?? tout)
  return {
    sujet: remplir(etape.objet).replace(/\s+/g, ' ').trim(),
    texte: `${remplir(etape.corps).trim()}\n${signature(compte)}`,
  }
}
