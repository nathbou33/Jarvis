import { Hono, type Context } from 'hono'
import { deleteCookie, getCookie, setCookie } from 'hono/cookie'
import { csrf } from 'hono/csrf'
import { secureHeaders } from 'hono/secure-headers'
import type { Child } from 'hono/jsx'
import * as auth from './auth'
import { MAX_DEVIS_PAR_JOUR, NOM, type Compte, type Devis, type Env, type Relance, type Reponse, type Statut } from './config'
import { envoyer } from './courriel'
import { paris } from './dates'
import { euros, sequenceDe } from './messages'
import { creerDevis, passage, reprendre } from './relances'
import { champs, emailValide, lireDevis, lireReglages } from './saisie'
import { Accueil } from './vues/accueil'
import { FicheDevis, FormulaireDevis, ListeDevis, type DevisListe } from './vues/devis'
import * as V from './vues/divers'

type App = { Bindings: Env; Variables: { compte: Compte; admin: boolean } }
type Ctx = Context<App>

export const app = new Hono<App>()

const page = (c: Ctx, contenu: Child, statut: 200 | 400 | 403 | 404 | 429 | 500 = 200) =>
  c.html(`<!doctype html>${String(contenu)}`, statut)

const lire = async (c: Ctx) => champs(await c.req.parseBody())
const maintenant = () => new Date()
const aujourdhui = () => paris(maintenant()).jour

app.use(
  secureHeaders({
    contentSecurityPolicy: {
      defaultSrc: ["'self'"],
      imgSrc: ["'self'", 'data:'],
      objectSrc: ["'none'"],
      baseUri: ["'none'"],
      formAction: ["'self'"],
      frameAncestors: ["'none'"],
    },
    referrerPolicy: 'same-origin',
  }),
)

// Les pages /r/ s'ouvrent avec un jeton secret, sans cookie : rien à protéger
// contre le CSRF, et les messageries y envoient les désinscriptions sans Origin.
const verifierOrigine = csrf()
app.use((c, next) => (c.req.path.startsWith('/r/') ? next() : verifierOrigine(c, next)))

app.notFound((c) =>
  page(c, <V.Message titre="Page introuvable" texte="Le lien est incomplet, ou la page n’existe plus." lien={{ vers: '/', libelle: 'Aller à l’accueil' }} />, 404),
)
app.onError((e, c) => {
  if ('getResponse' in e) return (e as { getResponse(): Response }).getResponse()
  console.error(e)
  return page(c, <V.Message titre="Quelque chose a coincé" texte="Ce n’est pas de votre fait. Réessayez dans un instant." />, 500)
})

// --- Site public -----------------------------------------------------------

app.get('/', (c) => page(c, <Accueil site={c.env.ADRESSE_SITE} inscrit={c.req.query('inscrit') === '1'} />))

app.post('/attente', async (c) => {
  const v = await lire(c)
  if (v.site_web) return c.redirect('/?inscrit=1#acces', 303)
  const email = (v.email ?? '').toLowerCase()
  if (!emailValide(email)) {
    return page(c, <Accueil site={c.env.ADRESSE_SITE} valeurs={v} erreurs={{ email: 'Cette adresse mail ne semble pas complète.' }} />, 400)
  }
  await c.env.DB.prepare(
    'INSERT INTO liste_attente (email, metier, devis_par_mois, cree_le) VALUES (?, ?, ?, ?) ON CONFLICT (email) DO NOTHING',
  )
    .bind(email, (v.metier ?? '').slice(0, 60), (v.devis_par_mois ?? '').slice(0, 20), maintenant().toISOString())
    .run()
  return c.redirect('/?inscrit=1#acces', 303)
})

app.get('/mentions-legales', (c) => page(c, <V.MentionsLegales env={c.env} />))
app.get('/confidentialite', (c) => page(c, <V.Confidentialite env={c.env} />))

// --- Connexion -------------------------------------------------------------

app.get('/connexion', (c) => page(c, <V.Connexion />))

app.post('/connexion', async (c) => {
  const v = await lire(c)
  const email = (v.email ?? '').toLowerCase()
  if (!emailValide(email)) {
    return page(c, <V.Connexion email={v.email} erreur="Cette adresse mail ne semble pas complète." />, 400)
  }
  if (c.env.ADMIN_EMAIL && email === c.env.ADMIN_EMAIL.toLowerCase()) await creerCompte(c.env, email)
  const compte = await c.env.DB.prepare('SELECT id FROM comptes WHERE email = ?').bind(email).first<{ id: number }>()
  const jeton = compte && (await auth.creerLien(c.env, compte.id))
  if (jeton) {
    await envoyer(c.env, {
      a: email,
      sujet: `Votre lien pour ouvrir ${NOM}`,
      texte: 'Bonjour,\n\nVoici votre lien de connexion. Il marche une seule fois, pendant 30 minutes.',
      bouton: { libelle: 'Ouvrir mes devis', lien: `${c.env.ADRESSE_SITE}/entrer?jeton=${jeton}` },
    })
  }
  // Même réponse que le compte existe ou non.
  return page(
    c,
    <V.Message titre="Regardez vos mails" texte={`Si un compte existe pour ${email}, le lien vient de partir. Il est valable 30 minutes. Pensez aux indésirables.`} />,
  )
})

// Le lien ouvre une page avec un bouton : les antivirus de messagerie visitent
// les liens, ils ne doivent pas le consommer.
app.get('/entrer', (c) => page(c, <V.Entrer jeton={c.req.query('jeton') ?? ''} />))

app.post('/entrer', async (c) => {
  const session = await auth.ouvrirSession(c.env, (await lire(c)).jeton ?? '')
  if (!session) {
    return page(
      c,
      <V.Message titre="Ce lien ne marche plus" texte="Il a déjà servi ou il a expiré." lien={{ vers: '/connexion', libelle: 'En demander un autre' }} />,
      400,
    )
  }
  setCookie(c, 'session', session, {
    httpOnly: true,
    sameSite: 'Lax',
    secure: new URL(c.req.url).protocol === 'https:',
    path: '/',
    maxAge: auth.DUREE_SESSION,
  })
  return c.redirect('/devis', 303)
})

async function creerCompte(env: Env, email: string): Promise<void> {
  await env.DB.prepare('INSERT INTO comptes (email, cree_le) VALUES (?, ?) ON CONFLICT (email) DO NOTHING')
    .bind(email, maintenant().toISOString())
    .run()
}

// --- Espace artisan --------------------------------------------------------

const connecte = async (c: Ctx, next: () => Promise<void>) => {
  const session = getCookie(c, 'session')
  const compte = session ? await auth.compteDeSession(c.env, session) : null
  if (!compte) return c.redirect('/connexion', 303)
  c.set('compte', compte)
  c.set('admin', !!c.env.ADMIN_EMAIL && compte.email === c.env.ADMIN_EMAIL.toLowerCase())
  c.header('Cache-Control', 'private, no-store')
  // Sans signature, aucun message ne peut partir correctement.
  if (!compte.entreprise && c.req.path.startsWith('/devis')) return c.redirect('/reglages', 303)
  await next()
}
for (const chemin of ['/devis', '/devis/*', '/reglages', '/reglages/*', '/sortir', '/admin', '/admin/*']) {
  app.use(chemin, connecte)
}

const devisDuCompte = (c: Ctx) =>
  c.env.DB.prepare('SELECT * FROM devis WHERE id = ? AND compte_id = ?')
    .bind(Number(c.req.param('id')) || 0, c.get('compte').id)
    .first<Devis>()

app.get('/devis', async (c) => {
  const compte = c.get('compte')
  const [liste, recupere] = await Promise.all([
    c.env.DB.prepare(
      `SELECT d.id, d.client_nom, d.objet, d.montant_centimes, d.envoye_le, d.statut, d.reponse,
              (SELECT MIN(prevue_le) FROM relances WHERE devis_id = d.id AND statut IN ('prevue', 'envoi')) AS prochaine,
              (SELECT COUNT(*) FROM relances WHERE devis_id = d.id AND statut = 'envoyee') AS envoyees
         FROM devis d WHERE d.compte_id = ?
        ORDER BY prochaine IS NULL, prochaine, d.envoye_le DESC, d.id DESC
        LIMIT 500`,
    )
      .bind(compte.id)
      .all<DevisListe>(),
    c.env.DB.prepare(
      `SELECT COALESCE(SUM(montant_centimes), 0) AS total FROM devis d
        WHERE compte_id = ? AND statut = 'accepte'
          AND EXISTS (SELECT 1 FROM relances WHERE devis_id = d.id AND statut = 'envoyee')`,
    )
      .bind(compte.id)
      .first<number>('total'),
  ])
  return page(
    c,
    <ListeDevis compte={compte} admin={c.get('admin')} devis={liste.results} recupere={recupere ?? 0} aujourdhui={aujourdhui()} />,
  )
})

app.get('/devis/nouveau', (c) =>
  page(
    c,
    <FormulaireDevis compte={c.get('compte')} admin={c.get('admin')} valeurs={{ envoye_le: aujourdhui() }} erreurs={{}} aujourdhui={aujourdhui()} />,
  ),
)

app.post('/devis', async (c) => {
  const compte = c.get('compte')
  const v = await lire(c)
  const { erreurs, devis } = lireDevis(v, aujourdhui())
  const refuser = (statut: 400 | 429, alerte?: string) =>
    page(
      c,
      <FormulaireDevis compte={compte} admin={c.get('admin')} valeurs={v} erreurs={erreurs} aujourdhui={aujourdhui()} alerte={alerte} />,
      statut,
    )
  if (Object.keys(erreurs).length > 0) return refuser(400)
  const recents = await c.env.DB.prepare('SELECT COUNT(*) AS n FROM devis WHERE compte_id = ? AND cree_le > ?')
    .bind(compte.id, new Date(Date.now() - 86_400_000).toISOString())
    .first<number>('n')
  if ((recents ?? 0) >= MAX_DEVIS_PAR_JOUR) {
    return refuser(429, `Vous avez ajouté ${MAX_DEVIS_PAR_JOUR} devis en 24 heures, c’est la limite. Reprenez demain.`)
  }
  const id = await creerDevis(c.env, compte, devis, auth.jetonAleatoire(18), maintenant())
  return c.redirect(`/devis/${id}`, 303)
})

app.get('/devis/:id{[0-9]+}', async (c) => {
  const devis = await devisDuCompte(c)
  if (!devis) return c.notFound()
  const { results } = await c.env.DB.prepare('SELECT * FROM relances WHERE devis_id = ? ORDER BY rang')
    .bind(devis.id)
    .all<Relance>()
  return page(c, <FicheDevis compte={c.get('compte')} admin={c.get('admin')} devis={devis} relances={results} aujourdhui={aujourdhui()} />)
})

app.get('/devis/:id{[0-9]+}/modifier', async (c) => {
  const d = await devisDuCompte(c)
  if (!d) return c.notFound()
  const valeurs = {
    client_nom: d.client_nom,
    client_email: d.client_email,
    objet: d.objet,
    montant: String(d.montant_centimes / 100).replace('.', ','),
    envoye_le: d.envoye_le,
  }
  return page(c, <FormulaireDevis id={d.id} compte={c.get('compte')} admin={c.get('admin')} valeurs={valeurs} erreurs={{}} aujourdhui={aujourdhui()} />)
})

app.post('/devis/:id{[0-9]+}/modifier', async (c) => {
  const d = await devisDuCompte(c)
  if (!d) return c.notFound()
  const v = { ...(await lire(c)), envoye_le: d.envoye_le }
  const { erreurs, devis } = lireDevis(v, aujourdhui())
  delete erreurs.envoye_le // La date ne se change pas ici.
  if (Object.keys(erreurs).length > 0) {
    return page(c, <FormulaireDevis id={d.id} compte={c.get('compte')} admin={c.get('admin')} valeurs={v} erreurs={erreurs} aujourdhui={aujourdhui()} />, 400)
  }
  await c.env.DB.prepare('UPDATE devis SET client_nom = ?, client_email = ?, objet = ?, montant_centimes = ? WHERE id = ?')
    .bind(devis.client_nom, devis.client_email, devis.objet, devis.montant_centimes, d.id)
    .run()
  return c.redirect(`/devis/${d.id}`, 303)
})

app.post('/devis/:id{[0-9]+}/statut', async (c) => {
  const d = await devisDuCompte(c)
  if (!d) return c.notFound()
  const vers = (await lire(c)).statut as Statut
  if (vers === 'attente') {
    // On a promis au client qui a dit non, ou stop, de ne plus lui écrire.
    if (d.statut !== 'attente' && d.reponse !== 'stop' && d.reponse !== 'non') await reprendre(c.env, c.get('compte'), d, maintenant())
  } else if (vers === 'accepte' || vers === 'refuse' || vers === 'arrete') {
    await c.env.DB.prepare('UPDATE devis SET statut = ? WHERE id = ?').bind(vers, d.id).run()
  }
  return c.redirect(`/devis/${d.id}`, 303)
})

app.post('/devis/:id{[0-9]+}/relances/:rid{[0-9]+}/annuler', async (c) => {
  const d = await devisDuCompte(c)
  if (!d) return c.notFound()
  await c.env.DB.prepare("UPDATE relances SET statut = 'annulee' WHERE id = ? AND devis_id = ? AND statut = 'prevue'")
    .bind(Number(c.req.param('rid')), d.id)
    .run()
  return c.redirect(`/devis/${d.id}`, 303)
})

app.post('/devis/:id{[0-9]+}/supprimer', async (c) => {
  const d = await devisDuCompte(c)
  if (!d) return c.notFound()
  await c.env.DB.prepare('DELETE FROM devis WHERE id = ?').bind(d.id).run()
  return c.redirect('/devis', 303)
})

app.get('/reglages', (c) =>
  page(c, <V.Reglages compte={c.get('compte')} admin={c.get('admin')} enregistre={c.req.query('ok') === '1'} />),
)

app.post('/reglages', async (c) => {
  const compte = c.get('compte')
  const v = await lire(c)
  const { erreurs, reglages: r } = lireReglages(v)
  if (Object.keys(erreurs).length > 0) {
    return page(c, <V.Reglages compte={compte} admin={c.get('admin')} valeurs={v} erreurs={erreurs} />, 400)
  }
  const inchangee = JSON.stringify(r.sequence) === JSON.stringify(sequenceDe({ sequence: null }))
  await c.env.DB.prepare('UPDATE comptes SET nom = ?, entreprise = ?, telephone = ?, sequence = ? WHERE id = ?')
    .bind(r.nom, r.entreprise, r.telephone, inchangee ? null : JSON.stringify(r.sequence), compte.id)
    .run()
  return c.redirect(compte.entreprise ? '/reglages?ok=1' : '/devis', 303)
})

app.post('/reglages/supprimer', async (c) => {
  const compte = c.get('compte')
  await c.env.DB.batch([
    c.env.DB.prepare('DELETE FROM comptes WHERE id = ?').bind(compte.id),
    c.env.DB.prepare('DELETE FROM liste_attente WHERE email = ?').bind(compte.email),
  ])
  deleteCookie(c, 'session', { path: '/' })
  return page(c, <V.Message titre="Votre compte est supprimé" texte="Vos devis et les coordonnées de vos clients sont effacés. Plus aucun message ne partira." />)
})

app.post('/sortir', async (c) => {
  await auth.fermerSession(c.env, getCookie(c, 'session') ?? '')
  deleteCookie(c, 'session', { path: '/' })
  return c.redirect('/', 303)
})

// --- Gestion des accès -----------------------------------------------------

app.get('/admin', async (c) => {
  if (!c.get('admin')) return c.notFound()
  const [demandes, comptes, devis] = await Promise.all([
    c.env.DB.prepare('SELECT * FROM liste_attente ORDER BY invite_le IS NOT NULL, id DESC LIMIT 500').all<V.Demande>(),
    c.env.DB.prepare('SELECT COUNT(*) AS n FROM comptes').first<number>('n'),
    c.env.DB.prepare('SELECT COUNT(*) AS n FROM devis').first<number>('n'),
  ])
  return page(c, <V.Admin compte={c.get('compte')} demandes={demandes.results} comptes={comptes ?? 0} devis={devis ?? 0} />)
})

app.post('/admin/inviter', async (c) => {
  if (!c.get('admin')) return c.notFound()
  const id = Number((await lire(c)).id)
  const demande = await c.env.DB.prepare('SELECT email FROM liste_attente WHERE id = ? AND invite_le IS NULL')
    .bind(id)
    .first<{ email: string }>()
  if (demande) {
    await creerCompte(c.env, demande.email)
    await envoyer(c.env, {
      a: demande.email,
      sujet: `Votre accès à ${NOM} est ouvert`,
      texte: `Bonjour,\n\nVotre accès est ouvert. Pour commencer, entrez votre adresse mail sur la page de connexion, vous recevrez un lien. Pas de mot de passe à retenir.\n\nAjoutez un ou deux devis restés sans réponse, vous verrez tout de suite comment ça marche.`,
      bouton: { libelle: 'Commencer', lien: `${c.env.ADRESSE_SITE}/connexion` },
      cle: `invitation-${id}`,
    })
    await c.env.DB.prepare('UPDATE liste_attente SET invite_le = ? WHERE id = ?').bind(maintenant().toISOString(), id).run()
  }
  return c.redirect('/admin', 303)
})

// --- Côté client de l'artisan ----------------------------------------------

const devisDuJeton = async (c: Ctx) => {
  const devis = await c.env.DB.prepare('SELECT * FROM devis WHERE jeton = ?').bind(c.req.param('jeton')).first<Devis>()
  if (!devis) return null
  const compte = await c.env.DB.prepare('SELECT id, email, nom, entreprise, telephone, sequence FROM comptes WHERE id = ?')
    .bind(devis.compte_id)
    .first<Compte>()
  return compte && { devis, compte, qui: compte.entreprise || compte.nom }
}

app.get('/r/:jeton', async (c) => {
  const t = await devisDuJeton(c)
  if (!t) return c.notFound()
  return page(c, <V.PageClient devis={t.devis} compte={t.compte} />)
})

const SUITES: Record<'oui' | 'question' | 'non', { statut: Statut; sujet: string; titre: string; texte: (qui: string) => string }> = {
  oui: { statut: 'a_rappeler', sujet: 'veut donner suite', titre: 'C’est transmis', texte: (q) => `${q} vous recontacte pour la suite.` },
  question: { statut: 'a_rappeler', sujet: 'a une question', titre: 'C’est transmis', texte: (q) => `${q} vous répond directement.` },
  non: { statut: 'refuse', sujet: 'ne donne pas suite', titre: 'Merci de l’avoir dit', texte: (q) => `${q} est prévenu, vous ne recevrez plus de message pour ce devis.` },
}
const REPONSES_MAX = 5

app.post('/r/:jeton', async (c) => {
  const t = await devisDuJeton(c)
  if (!t) return c.notFound()
  const { devis, compte, qui } = t
  const v = await lire(c)
  const reponse = v.reponse as Reponse
  if (reponse !== 'oui' && reponse !== 'question' && reponse !== 'non') {
    return page(c, <V.PageClient devis={devis} compte={compte} erreur="Choisissez une des trois réponses." />, 400)
  }
  const suite = SUITES[reponse]
  const texte = (v.texte ?? '').slice(0, 1000)
  // Un devis déjà signé le reste, quoi que le client envoie ensuite.
  const { meta } = await c.env.DB.prepare(
    `UPDATE devis SET statut = CASE statut WHEN 'accepte' THEN 'accepte' ELSE ? END,
            reponse = ?, reponse_texte = ?, repondu_le = ?, nb_reponses = nb_reponses + 1
      WHERE id = ? AND nb_reponses < ?`,
  )
    .bind(suite.statut, reponse, texte, aujourdhui(), devis.id, REPONSES_MAX)
    .run()
  if (meta.changes === 1) {
    await envoyer(c.env, {
      a: compte.email,
      repondreA: devis.client_email,
      sujet: `${devis.client_nom} ${suite.sujet}`,
      texte: `${devis.client_nom} ${suite.sujet} : ${devis.objet}, ${euros(devis.montant_centimes)}.${texte ? `\n\n« ${texte} »` : ''}\n\nLes messages automatiques sont arrêtés pour ce devis. Vous pouvez répondre à ce mail pour écrire au client (${devis.client_email}).`,
      bouton: { libelle: 'Voir le devis', lien: `${c.env.ADRESSE_SITE}/devis/${devis.id}` },
    })
  }
  return page(c, <V.MerciClient qui={qui} titre={suite.titre} texte={suite.texte(qui)} />)
})

app.get('/r/:jeton/stop', async (c) => {
  const t = await devisDuJeton(c)
  if (!t) return c.notFound()
  return page(c, <V.StopClient jeton={t.devis.jeton} qui={t.qui} />)
})

app.post('/r/:jeton/stop', async (c) => {
  const t = await devisDuJeton(c)
  if (!t) return c.notFound()
  await c.env.DB.prepare(
    `UPDATE devis SET statut = CASE statut WHEN 'attente' THEN 'arrete' ELSE statut END, reponse = 'stop', repondu_le = ?
      WHERE id = ?`,
  )
    .bind(aujourdhui(), t.devis.id)
    .run()
  return page(c, <V.MerciClient qui={t.qui} titre="Les rappels sont arrêtés" texte="Vous ne recevrez plus de message pour ce devis." />)
})

// --- Outils locaux ---------------------------------------------------------

app.get('/dev/courriels', async (c) => {
  if (c.env.DEV !== '1') return c.notFound()
  const { results } = await c.env.DB.prepare('SELECT * FROM courriels_dev ORDER BY id DESC LIMIT 50').all()
  return page(c, <V.BoiteDev courriels={results as never} />)
})

export default {
  fetch: app.fetch,
  scheduled: (ctrl, env, ctx) => ctx.waitUntil(passage(env, new Date(ctrl.scheduledTime))),
} satisfies ExportedHandler<Env>
