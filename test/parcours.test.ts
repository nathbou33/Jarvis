// Le vrai code contre une vraie base D1 locale, du premier clic à la réponse du client.
import { readFileSync } from 'node:fs'
import { afterAll, beforeAll, beforeEach, describe, expect, it, vi } from 'vitest'
import { getPlatformProxy } from 'wrangler'
import type { Env } from '../src/config'
import { ajouterJours, estOuvre, jourOuvre, paris } from '../src/dates'
import { app } from '../src/index'
import { passage } from '../src/relances'

let proxy: Awaited<ReturnType<typeof getPlatformProxy<Env>>>
let env: Env
const SITE = 'http://localhost:8787'

beforeAll(async () => {
  proxy = await getPlatformProxy<Env>({ persist: false })
  env = { ...proxy.env, ADRESSE_SITE: SITE, ADRESSE_ENVOI: 'relances@example.com', DEV: '1', ADMIN_EMAIL: 'admin@example.com' }
  const sql = readFileSync('migrations/0001_initial.sql', 'utf8').replace(/--.*$/gm, '')
  await env.DB.batch(sql.split(';').map((s) => s.trim()).filter(Boolean).map((s) => env.DB.prepare(s)))
}, 60_000)
afterAll(() => proxy.dispose())
beforeEach(async () => {
  await env.DB.batch(['comptes', 'liste_attente', 'courriels_dev'].map((t) => env.DB.prepare(`DELETE FROM ${t}`)))
})

const get = (chemin: string, cookie = '') => app.request(SITE + chemin, { headers: { cookie } }, env)
const post = (chemin: string, champs: Record<string, string>, cookie = '', origine: string | null = SITE) =>
  app.request(
    SITE + chemin,
    { method: 'POST', body: new URLSearchParams(champs), headers: { cookie, ...(origine ? { origin: origine } : {}) } },
    env,
  )
const courriels = async (a?: string) =>
  (await env.DB.prepare('SELECT * FROM courriels_dev WHERE ?1 IS NULL OR destinataire = ?1 ORDER BY id').bind(a ?? null)
    .all<{ destinataire: string; expediteur: string; sujet: string; texte: string; html: string }>()).results

async function connecter(email: string, installer = true): Promise<string> {
  if (email !== 'admin@example.com') {
    await env.DB.prepare('INSERT INTO comptes (email, cree_le) VALUES (?, ?) ON CONFLICT DO NOTHING').bind(email, '2026-01-01').run()
  }
  await post('/connexion', { email })
  const jeton = (await courriels(email)).at(-1)!.texte.match(/jeton=(\S+)/)![1]!
  const r = await post('/entrer', { jeton })
  const cookie = r.headers.get('set-cookie')!.split(';')[0]!
  if (installer) {
    await env.DB.prepare("UPDATE comptes SET nom = 'Julien Morel', entreprise = 'Morel Peinture' WHERE email = ?").bind(email).run()
  }
  return cookie
}

const auj = paris(new Date()).jour
const DEVIS = { client_nom: 'Mme Garnier', client_email: 'garnier@example.com', objet: 'la peinture du salon', montant: '2024', envoye_le: auj }
async function ajouter(cookie: string, plus = {}): Promise<{ chemin: string; jeton: string }> {
  const r = await post('/devis', { ...DEVIS, ...plus }, cookie)
  expect(r.status).toBe(303)
  const chemin = r.headers.get('location')!
  const jeton = await env.DB.prepare('SELECT jeton FROM devis WHERE id = ?').bind(Number(chemin.split('/')[2])).first<string>('jeton')
  return { chemin, jeton: jeton! }
}
// 12 h UTC tombe dans les heures d'envoi à Paris, 17 h UTC dans celles d'annonce.
const envoi = (jour: string) => passage(env, new Date(`${jour}T12:00:00Z`))
const soir = (jour: string) => passage(env, new Date(`${jour}T17:00:00Z`))
async function derouler(jours: number) {
  for (let i = 0, j = auj; i <= jours; i++, j = ajouterJours(j, 1)) {
    await envoi(j)
    await soir(j)
  }
}

describe('accès', () => {
  it('inscrit une demande une seule fois et piège les robots', async () => {
    await post('/attente', { email: 'Paul@Example.com', metier: 'Plombier' })
    await post('/attente', { email: 'paul@example.com' })
    await post('/attente', { email: 'robot@example.com', site_web: 'http://spam' })
    const { results } = await env.DB.prepare('SELECT email, metier FROM liste_attente').all()
    expect(results).toEqual([{ email: 'paul@example.com', metier: 'Plombier' }])
  })
  it('ne dit pas si un compte existe', async () => {
    const r = await post('/connexion', { email: 'inconnu@example.com' })
    expect(r.status).toBe(200)
    expect(await courriels()).toHaveLength(0)
  })
  it('n’accepte un lien qu’une fois, et limite les demandes', async () => {
    await connecter('a@example.com')
    const jeton = (await courriels()).at(-1)!.texte.match(/jeton=(\S+)/)![1]!
    expect((await post('/entrer', { jeton })).status).toBe(400)
    for (let i = 0; i < 8; i++) await post('/connexion', { email: 'a@example.com' })
    expect((await courriels()).length).toBeLessThanOrEqual(6)
  })
  it('refuse les formulaires venus d’un autre site', async () => {
    const cookie = await connecter('a@example.com')
    expect((await post('/devis', DEVIS, cookie, 'https://ailleurs.example')).status).toBe(403)
  })
  it('réserve la liste des demandes au gérant', async () => {
    await post('/attente', { email: 'paul@example.com' })
    expect((await get('/admin', await connecter('a@example.com'))).status).toBe(404)
    const admin = await connecter('admin@example.com')
    expect(await (await get('/admin', admin)).text()).toContain('paul@example.com')
    const id = await env.DB.prepare('SELECT id FROM liste_attente').first<number>('id')
    await post('/admin/inviter', { id: String(id) }, admin)
    expect((await courriels('paul@example.com'))[0]!.sujet).toContain('ouvert')
    expect(await connecter('paul@example.com')).toContain('session=')
  })
  it('demande la signature avant le premier devis', async () => {
    const cookie = await connecter('a@example.com', false)
    expect((await get('/devis', cookie)).headers.get('location')).toBe('/reglages')
  })
})

describe('devis', () => {
  it('cloisonne les comptes', async () => {
    const { chemin } = await ajouter(await connecter('a@example.com'))
    const autre = await connecter('b@example.com')
    expect((await get(chemin, autre)).status).toBe(404)
    for (const action of ['statut', 'supprimer', 'modifier']) {
      expect((await post(`${chemin}/${action}`, { ...DEVIS, statut: 'refuse' }, autre)).status).toBe(404)
    }
    expect((await get(chemin)).headers.get('location')).toBe('/connexion')
  })
  it('explique ce qui manque sans perdre la saisie', async () => {
    const r = await post('/devis', { ...DEVIS, montant: 'beaucoup' }, await connecter('a@example.com'))
    expect(r.status).toBe(400)
    const html = await r.text()
    expect(html).toContain('Écrivez un montant')
    expect(html).toContain('value="Mme Garnier"')
  })
  it('échappe ce que les gens écrivent', async () => {
    const cookie = await connecter('a@example.com')
    const { chemin, jeton } = await ajouter(cookie, { client_nom: '<script>x</script>', objet: '<img src=x>' })
    for (const html of [await (await get(chemin, cookie)).text(), await (await get(`/r/${jeton}`)).text()]) {
      expect(html).not.toContain('<script>x')
      expect(html).not.toContain('<img src=x')
    }
    await derouler(6)
    expect((await courriels('garnier@example.com'))[0]!.html).not.toContain('<img')
  })
})

describe('relances', () => {
  it('prévient la veille puis envoie les trois messages, jamais le week-end', async () => {
    await ajouter(await connecter('a@example.com'))
    await derouler(35)
    const client = await courriels('garnier@example.com')
    expect(client.map((m) => m.sujet)).toEqual([
      'Votre devis pour la peinture du salon',
      'Où en êtes-vous pour la peinture du salon ?',
      'Je garde votre devis de côté ?',
    ])
    expect(client[0]!.expediteur).toContain('Morel Peinture')
    const annonces = (await courriels('a@example.com')).filter((m) => m.sujet.startsWith('On relance'))
    expect(annonces).toHaveLength(3)
    const { results } = await env.DB.prepare('SELECT annoncee_le, envoyee_le FROM relances ORDER BY rang').all<Record<string, string>>()
    for (const r of results) {
      expect(r.annoncee_le! < r.envoyee_le!).toBe(true)
      expect(estOuvre(r.envoyee_le!)).toBe(true)
    }
  })
  it('n’envoie rien qui n’a pas été annoncé', async () => {
    await ajouter(await connecter('a@example.com'))
    await envoi(jourOuvre(ajouterJours(auj, 40)))
    expect(await courriels('garnier@example.com')).toHaveLength(0)
  })
  it('n’envoie pas deux fois si deux passages se croisent', async () => {
    await ajouter(await connecter('a@example.com'))
    const j = await env.DB.prepare('SELECT MIN(prevue_le) AS j FROM relances').first<string>('j')
    await env.DB.prepare('UPDATE relances SET annoncee_le = ?').bind(auj).run()
    await Promise.all([envoi(j!), envoi(j!), envoi(j!)])
    expect(await courriels('garnier@example.com')).toHaveLength(1)
  })
  it('ne rattrape pas deux messages d’un coup après une panne', async () => {
    await ajouter(await connecter('a@example.com'))
    await env.DB.prepare('UPDATE relances SET annoncee_le = ?').bind(auj).run()
    const tard = jourOuvre(ajouterJours(auj, 40))
    await envoi(tard)
    await envoi(tard)
    expect(await courriels('garnier@example.com')).toHaveLength(1)
  })
  it('abandonne après trois échecs et le montre', async () => {
    const cookie = await connecter('a@example.com')
    const { chemin } = await ajouter(cookie)
    await env.DB.prepare('UPDATE relances SET annoncee_le = ?').bind(auj).run()
    const j = await env.DB.prepare('SELECT MIN(prevue_le) AS j FROM relances').first<string>('j')
    const muet = vi.spyOn(console, 'error').mockImplementation(() => {})
    const panne = { ...env, DEV: '0' } // ni boîte locale, ni clé Resend
    for (let i = 0; i < 4; i++) await passage(panne, new Date(`${j}T12:00:00Z`))
    expect(muet).toHaveBeenCalledTimes(3)
    muet.mockRestore()
    expect(await (await get(chemin, cookie)).text()).toContain('N’a pas pu partir')
  })
  it('respecte « ne pas envoyer » pour un seul message', async () => {
    const cookie = await connecter('a@example.com')
    const { chemin } = await ajouter(cookie)
    const id = await env.DB.prepare('SELECT id FROM relances WHERE rang = 0').first<number>('id')
    await post(`${chemin}/relances/${id}/annuler`, {}, cookie)
    await derouler(35)
    expect((await courriels('garnier@example.com')).map((m) => m.sujet)[0]).toContain('Où en êtes-vous')
  })
})

describe('réponse du client', () => {
  it('arrête tout et prévient l’artisan', async () => {
    const cookie = await connecter('a@example.com')
    const { chemin, jeton } = await ajouter(cookie)
    const r = await post(`/r/${jeton}`, { reponse: 'oui', texte: 'Début avril ?' }, '', null)
    expect(await r.text()).toContain('C’est transmis')
    const avis = (await courriels('a@example.com')).at(-1)!
    expect(avis.sujet).toBe('Mme Garnier veut donner suite')
    expect(avis.texte).toContain('Début avril ?')
    await derouler(35)
    expect(await courriels('garnier@example.com')).toHaveLength(0)
    expect(await (await get(chemin, cookie)).text()).toContain('À rappeler')
  })
  it('limite les avis envoyés à l’artisan', async () => {
    const { jeton } = await ajouter(await connecter('a@example.com'))
    const avant = (await courriels('a@example.com')).length
    for (let i = 0; i < 9; i++) await post(`/r/${jeton}`, { reponse: 'question' }, '', null)
    expect((await courriels('a@example.com')).length - avant).toBe(5)
  })
  it.each([
    ['stop', '/stop', {}],
    ['non', '', { reponse: 'non' }],
  ])('après « %s », l’artisan ne peut plus relancer', async (_, suite, corps) => {
    const cookie = await connecter('a@example.com')
    const { chemin, jeton } = await ajouter(cookie)
    expect((await get(`/r/${jeton}/stop`)).status).toBe(200) // une simple visite n'arrête rien
    expect(await env.DB.prepare('SELECT statut FROM devis').first('statut')).toBe('attente')
    await post(`/r/${jeton}${suite}`, corps as Record<string, string>, '', null)
    await post(`${chemin}/statut`, { statut: 'attente' }, cookie)
    await derouler(35)
    expect(await courriels('garnier@example.com')).toHaveLength(0)
  })
  it('garde un devis signé même si le client reclique', async () => {
    const cookie = await connecter('a@example.com')
    const { chemin, jeton } = await ajouter(cookie)
    await post(`${chemin}/statut`, { statut: 'accepte' }, cookie)
    await post(`/r/${jeton}`, { reponse: 'non' }, '', null)
    expect(await env.DB.prepare('SELECT statut FROM devis').first('statut')).toBe('accepte')
  })
})

describe('compte', () => {
  it('reprend un devis arrêté sans renvoyer ce qui est parti', async () => {
    const cookie = await connecter('a@example.com')
    const { chemin } = await ajouter(cookie)
    await derouler(7)
    expect(await courriels('garnier@example.com')).toHaveLength(1)
    await post(`${chemin}/statut`, { statut: 'arrete' }, cookie)
    await post(`${chemin}/statut`, { statut: 'attente' }, cookie)
    await derouler(35)
    expect(await courriels('garnier@example.com')).toHaveLength(3)
  })
  it('enregistre des messages personnalisés', async () => {
    const cookie = await connecter('a@example.com')
    const champs: Record<string, string> = { nom: 'Julien', entreprise: 'Morel', telephone: '06 00 00 00 00' }
    for (const i of [0, 1, 2]) Object.assign(champs, { [`delai${i}`]: String(2 + i * 4), [`objet${i}`]: `Objet ${i}`, [`corps${i}`]: 'Bonjour {client}' })
    expect((await post('/reglages', champs, cookie)).status).toBe(303)
    expect((await post('/reglages', { ...champs, delai1: '1' }, cookie)).status).toBe(400)
    await ajouter(cookie)
    await derouler(30)
    expect((await courriels('garnier@example.com')).map((m) => m.sujet)).toEqual(['Objet 0', 'Objet 1', 'Objet 2'])
  })
  it('efface tout à la suppression', async () => {
    const cookie = await connecter('a@example.com')
    await ajouter(cookie)
    await post('/reglages/supprimer', {}, cookie)
    for (const t of ['comptes', 'devis', 'relances', 'sessions']) {
      expect(await env.DB.prepare(`SELECT COUNT(*) AS n FROM ${t}`).first('n')).toBe(0)
    }
    expect((await get('/devis', cookie)).headers.get('location')).toBe('/connexion')
  })
})
