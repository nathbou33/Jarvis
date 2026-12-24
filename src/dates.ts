// Les dates sont des chaînes « AAAA-MM-JJ » au calendrier de Paris : une relance
// tombe un jour donné, pas à un instant donné.

const PARIS = new Intl.DateTimeFormat('en-CA', {
  timeZone: 'Europe/Paris',
  year: 'numeric',
  month: '2-digit',
  day: '2-digit',
  hour: '2-digit',
  hourCycle: 'h23',
})

export function paris(instant: Date): { jour: string; heure: number } {
  const p = Object.fromEntries(PARIS.formatToParts(instant).map((x) => [x.type, x.value]))
  return { jour: `${p.year}-${p.month}-${p.day}`, heure: Number(p.hour) }
}

export function ajouterJours(jour: string, n: number): string {
  const d = new Date(`${jour}T00:00:00Z`)
  d.setUTCDate(d.getUTCDate() + n)
  return d.toISOString().slice(0, 10)
}

export function estUneDate(s: string): boolean {
  return /^\d{4}-\d{2}-\d{2}$/.test(s) && !Number.isNaN(Date.parse(s)) && ajouterJours(s, 0) === s
}

function paques(annee: number): string {
  const a = annee % 19
  const b = Math.floor(annee / 100)
  const c = annee % 100
  const h = (19 * a + b - Math.floor(b / 4) - Math.floor((b - Math.floor((b + 8) / 25) + 1) / 3) + 15) % 30
  const l = (32 + 2 * (b % 4) + 2 * Math.floor(c / 4) - h - (c % 4)) % 7
  const m = Math.floor((a + 11 * h + 22 * l) / 451)
  const mois = Math.floor((h + l - 7 * m + 114) / 31)
  const jour = ((h + l - 7 * m + 114) % 31) + 1
  return `${annee}-${String(mois).padStart(2, '0')}-${String(jour).padStart(2, '0')}`
}

const FERIES_FIXES = new Set(['01-01', '05-01', '05-08', '07-14', '08-15', '11-01', '11-11', '12-25'])

export function estOuvre(jour: string): boolean {
  const js = new Date(`${jour}T00:00:00Z`).getUTCDay()
  if (js === 0 || js === 6 || FERIES_FIXES.has(jour.slice(5))) return false
  const p = paques(Number(jour.slice(0, 4)))
  // Lundi de Pâques, Ascension, lundi de Pentecôte
  return ![1, 39, 50].some((n) => ajouterJours(p, n) === jour)
}

/** Le jour donné s'il est ouvré, sinon le suivant qui l'est. */
export function jourOuvre(jour: string): string {
  while (!estOuvre(jour)) jour = ajouterJours(jour, 1)
  return jour
}

const max = (a: string, b: string) => (a > b ? a : b)

/**
 * Dates des relances d'un devis. La première part au plus tôt demain, pour que
 * l'artisan soit toujours prévenu la veille. Un devis ancien garde le même
 * écart entre les messages au lieu de tout envoyer d'un coup.
 */
export function planifier(envoyeLe: string, delais: number[], aujourdhui: string): string[] {
  const dates: string[] = []
  delais.forEach((delai, i) => {
    const precedente = dates[i - 1]
    const plancher =
      precedente === undefined
        ? ajouterJours(aujourdhui, 1)
        : ajouterJours(precedente, Math.max(1, delai - (delais[i - 1] ?? 0)))
    dates.push(jourOuvre(max(ajouterJours(envoyeLe, delai), plancher)))
  })
  return dates
}

const LONGUE = new Intl.DateTimeFormat('fr-FR', { timeZone: 'UTC', day: 'numeric', month: 'long' })
const COMPLETE = new Intl.DateTimeFormat('fr-FR', { timeZone: 'UTC', weekday: 'long', day: 'numeric', month: 'long' })

/** « 3 mars », ou « 1er mars » */
export function dateLongue(jour: string): string {
  return LONGUE.format(new Date(`${jour}T00:00:00Z`)).replace(/^1 /, '1er ')
}

/** « mardi 3 mars » */
export function dateComplete(jour: string): string {
  return COMPLETE.format(new Date(`${jour}T00:00:00Z`)).replace(/ 1 /, ' 1er ')
}

export function ecartEnJours(de: string, a: string): number {
  return Math.round((Date.parse(a) - Date.parse(de)) / 86_400_000)
}
