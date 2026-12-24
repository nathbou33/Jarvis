import { NOM, type Compte, type Devis, type Env } from './config'
import { envoyer } from './courriel'
import { ajouterJours, dateComplete, estOuvre, jourOuvre, paris, planifier } from './dates'
import { euros, rediger, sequenceDe } from './messages'

// L'offre gratuite de Cloudflare limite le nombre d'appels sortants par passage.
// Le passage a lieu tous les quarts d'heure, le reste part au suivant.
const ENVOIS_PAR_PASSAGE = 12
const ESSAIS_MAX = 3
const RESERVATION_MINUTES = 30

const HEURES_ENVOI = { debut: 9, fin: 17 }
const HEURES_ANNONCE = { debut: 17, fin: 22 }

export async function passage(env: Env, maintenant: Date): Promise<void> {
  const { jour, heure } = paris(maintenant)
  if (heure >= HEURES_ENVOI.debut && heure < HEURES_ENVOI.fin && estOuvre(jour)) {
    await envoyerRelances(env, jour, maintenant)
  }
  if (heure >= HEURES_ANNONCE.debut && heure < HEURES_ANNONCE.fin) {
    await annoncerRelances(env, jour)
  }
  if (heure === 8) {
    await signalerInscriptions(env)
    await nettoyer(env, maintenant)
  }
}

type LigneAEnvoyer = Devis & Compte & { relance_id: number; rang: number; essais: number; devis_id: number }

export async function envoyerRelances(env: Env, jour: string, maintenant: Date): Promise<number> {
  const perimee = new Date(maintenant.getTime() - RESERVATION_MINUTES * 60_000).toISOString()

  // Une relance ne part que si l'artisan en a été prévenu un jour précédent, si
  // toutes celles d'avant sont réglées, et si le client n'a rien reçu depuis la veille.
  const { results } = await env.DB.prepare(
    `SELECT r.id AS relance_id, r.rang, r.essais, d.id AS devis_id,
            d.jeton, d.client_nom, d.client_email, d.objet, d.montant_centimes, d.envoye_le,
            c.email, c.nom, c.entreprise, c.telephone, c.sequence
       FROM relances r
       JOIN devis d ON d.id = r.devis_id
       JOIN comptes c ON c.id = d.compte_id
      WHERE d.statut = 'attente'
        AND r.prevue_le <= ?1
        AND r.annoncee_le < ?1
        AND (r.statut = 'prevue' OR (r.statut = 'envoi' AND r.reservee_le < ?2))
        AND NOT EXISTS (
          SELECT 1 FROM relances a
           WHERE a.devis_id = r.devis_id AND a.rang < r.rang
             AND (a.statut IN ('prevue', 'envoi') OR a.envoyee_le >= ?3))
      ORDER BY r.prevue_le, r.id
      LIMIT ?4`,
  )
    .bind(jour, perimee, ajouterJours(jour, -1), ENVOIS_PAR_PASSAGE)
    .all<LigneAEnvoyer>()

  let envoyees = 0
  for (const l of results) {
    // Réservation : deux passages simultanés ne peuvent pas envoyer le même message.
    // Le statut du devis est relu ici, le client a pu répondre entre-temps.
    const { meta } = await env.DB.prepare(
      `UPDATE relances SET statut = 'envoi', reservee_le = ?1
        WHERE id = ?2 AND (statut = 'prevue' OR (statut = 'envoi' AND reservee_le < ?3))
          AND (SELECT statut FROM devis WHERE id = relances.devis_id) = 'attente'`,
    )
      .bind(maintenant.toISOString(), l.relance_id, perimee)
      .run()
    if (meta.changes !== 1) continue

    const etape = sequenceDe(l)[l.rang]
    if (!etape) {
      await env.DB.prepare("UPDATE relances SET statut = 'annulee' WHERE id = ?").bind(l.relance_id).run()
      continue
    }
    const { sujet, texte } = rediger(etape, l, l)
    const lien = `${env.ADRESSE_SITE}/r/${l.jeton}`
    try {
      await envoyer(env, {
        a: l.client_email,
        de: l.entreprise || l.nom,
        repondreA: l.email,
        sujet,
        texte,
        bouton: { libelle: 'Répondre en un clic à ce devis', lien },
        pied: {
          texte: `Message envoyé pour ${l.entreprise || l.nom} avec ${NOM}.`,
          libelle: 'Ne plus recevoir de rappel pour ce devis',
          lien: `${lien}/stop`,
        },
        entetes: {
          'List-Unsubscribe': `<${lien}/stop>`,
          'List-Unsubscribe-Post': 'List-Unsubscribe=One-Click',
        },
        cle: `relance-${l.relance_id}`,
      })
      await env.DB.prepare("UPDATE relances SET statut = 'envoyee', envoyee_le = ? WHERE id = ?")
        .bind(jour, l.relance_id)
        .run()
      envoyees++
    } catch (e) {
      console.error(`relance ${l.relance_id}`, e)
      await env.DB.prepare('UPDATE relances SET statut = ?, essais = essais + 1 WHERE id = ?')
        .bind(l.essais + 1 >= ESSAIS_MAX ? 'echec' : 'prevue', l.relance_id)
        .run()
    }
  }
  return envoyees
}

type LigneAAnnoncer = {
  relance_id: number
  rang: number
  devis_id: number
  client_nom: string
  objet: string
  montant_centimes: number
  compte_id: number
  email: string
}

/** Le soir, un seul mail par artisan avec ce qui part au prochain jour ouvré. */
export async function annoncerRelances(env: Env, jour: string): Promise<number> {
  const prochain = jourOuvre(ajouterJours(jour, 1))
  const { results } = await env.DB.prepare(
    `SELECT r.id AS relance_id, r.rang, d.id AS devis_id, d.client_nom, d.objet, d.montant_centimes,
            c.id AS compte_id, c.email
       FROM relances r
       JOIN devis d ON d.id = r.devis_id
       JOIN comptes c ON c.id = d.compte_id
      WHERE d.statut = 'attente' AND r.statut = 'prevue' AND r.annoncee_le IS NULL AND r.prevue_le <= ?
      ORDER BY c.id, r.prevue_le
      LIMIT 200`,
  )
    .bind(prochain)
    .all<LigneAAnnoncer>()

  const parCompte = Map.groupBy(results, (l) => l.compte_id)
  let annonces = 0
  for (const lignes of [...parCompte.values()].slice(0, ENVOIS_PAR_PASSAGE)) {
    const liste = lignes
      .map((l) => `${l.client_nom}, ${l.objet}, ${euros(l.montant_centimes)} (message ${l.rang + 1})`)
      .join('\n')
    const un = lignes.length === 1
    try {
      await envoyer(env, {
        a: lignes[0]!.email,
        sujet: un ? `On relance ${lignes[0]!.client_nom} ${dateComplete(prochain)}` : `${lignes.length} clients relancés ${dateComplete(prochain)}`,
        texte: `Bonjour,

${un ? 'Ce message part' : 'Ces messages partent'} ${dateComplete(prochain)} à partir de 9 h :

${liste}

Si un client vous a déjà répondu par téléphone, indiquez-le ce soir et rien ne partira. Sinon, vous n'avez rien à faire.`,
        bouton: {
          libelle: un ? 'Voir ce devis' : 'Voir mes devis',
          lien: `${env.ADRESSE_SITE}/devis${un ? `/${lignes[0]!.devis_id}` : ''}`,
        },
        cle: `annonce-${lignes.map((l) => l.relance_id).join('-')}`.slice(0, 250),
      })
      const ids = lignes.map((l) => l.relance_id)
      await env.DB.prepare(
        'UPDATE relances SET annoncee_le = ? WHERE id IN (SELECT value FROM json_each(?))',
      )
        .bind(jour, JSON.stringify(ids))
        .run()
      annonces++
    } catch (e) {
      console.error('annonce', e)
    }
  }
  return annonces
}

export async function signalerInscriptions(env: Env): Promise<void> {
  if (!env.ADMIN_EMAIL) return
  const { results } = await env.DB.prepare(
    'SELECT id, email, metier FROM liste_attente WHERE signale = 0 ORDER BY id LIMIT 100',
  ).all<{ id: number; email: string; metier: string }>()
  if (results.length === 0) return
  await envoyer(env, {
    a: env.ADMIN_EMAIL,
    sujet: `${results.length} nouvelle${results.length > 1 ? 's' : ''} demande${results.length > 1 ? 's' : ''} d'accès`,
    texte: results.map((r) => `${r.email} (${r.metier || 'métier non précisé'})`).join('\n'),
    bouton: { libelle: 'Ouvrir la liste', lien: `${env.ADRESSE_SITE}/admin` },
  })
  await env.DB.prepare('UPDATE liste_attente SET signale = 1 WHERE id <= ?')
    .bind(results.at(-1)!.id)
    .run()
}

async function nettoyer(env: Env, maintenant: Date): Promise<void> {
  const t = maintenant.toISOString()
  await env.DB.batch([
    env.DB.prepare('DELETE FROM liens_connexion WHERE expire_le < ?').bind(t),
    env.DB.prepare('DELETE FROM sessions WHERE expire_le < ?').bind(t),
  ])
}

export async function creerDevis(
  env: Env,
  compte: Compte,
  d: Pick<Devis, 'client_nom' | 'client_email' | 'objet' | 'montant_centimes' | 'envoye_le'>,
  jeton: string,
  maintenant: Date,
): Promise<number> {
  const dates = planifier(d.envoye_le, sequenceDe(compte).map((e) => e.delai), paris(maintenant).jour)
  const res = await env.DB.batch<{ id: number }>([
    env.DB.prepare(
      `INSERT INTO devis (compte_id, jeton, client_nom, client_email, objet, montant_centimes, envoye_le, cree_le)
       VALUES (?, ?, ?, ?, ?, ?, ?, ?) RETURNING id`,
    ).bind(compte.id, jeton, d.client_nom, d.client_email, d.objet, d.montant_centimes, d.envoye_le, maintenant.toISOString()),
    ...dates.map((date, rang) =>
      env.DB.prepare(
        'INSERT INTO relances (devis_id, rang, prevue_le) SELECT id, ?, ? FROM devis WHERE jeton = ?',
      ).bind(rang, date, jeton),
    ),
  ])
  return res[0]!.results[0]!.id
}

/** Remet un devis en attente et recale les messages qui ne sont pas encore partis. */
export async function reprendre(env: Env, compte: Compte, devis: Devis, maintenant: Date): Promise<void> {
  const sequence = sequenceDe(compte)
  const { results } = await env.DB.prepare(
    "SELECT rang FROM relances WHERE devis_id = ? AND statut IN ('envoyee', 'envoi')",
  )
    .bind(devis.id)
    .all<{ rang: number }>()
  const dernier = Math.max(-1, ...results.map((r) => r.rang))
  const restantes = sequence.map((e, rang) => ({ rang, delai: e.delai })).filter((e) => e.rang > dernier)
  const dates = planifier(devis.envoye_le, restantes.map((e) => e.delai), paris(maintenant).jour)
  await env.DB.batch([
    env.DB.prepare("UPDATE devis SET statut = 'attente' WHERE id = ?").bind(devis.id),
    env.DB.prepare("DELETE FROM relances WHERE devis_id = ? AND statut NOT IN ('envoyee', 'envoi')").bind(devis.id),
    ...restantes.map((e, i) =>
      env.DB.prepare('INSERT INTO relances (devis_id, rang, prevue_le) VALUES (?, ?, ?)').bind(devis.id, e.rang, dates[i]),
    ),
  ])
}
