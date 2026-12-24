import type { Compte, Env } from './config'

const JOUR = 86_400_000

export function jetonAleatoire(octets = 24): string {
  const b = crypto.getRandomValues(new Uint8Array(octets))
  return btoa(String.fromCharCode(...b)).replace(/\+/g, '-').replace(/\//g, '_').replace(/=/g, '')
}

async function empreinte(jeton: string): Promise<string> {
  const h = await crypto.subtle.digest('SHA-256', new TextEncoder().encode(jeton))
  return [...new Uint8Array(h)].map((o) => o.toString(16).padStart(2, '0')).join('')
}

const dans = (ms: number) => new Date(Date.now() + ms).toISOString()

/** Rend un jeton de connexion, ou null au-delà de 5 demandes par heure. */
export async function creerLien(env: Env, compteId: number, dureeMs = 30 * 60_000): Promise<string | null> {
  const n = await env.DB.prepare('SELECT COUNT(*) AS n FROM liens_connexion WHERE compte_id = ? AND cree_le > ?')
    .bind(compteId, dans(-3_600_000))
    .first<number>('n')
  if ((n ?? 0) >= 5) return null
  const jeton = jetonAleatoire()
  await env.DB.prepare('INSERT INTO liens_connexion (empreinte, compte_id, cree_le, expire_le) VALUES (?, ?, ?, ?)')
    .bind(await empreinte(jeton), compteId, dans(0), dans(dureeMs))
    .run()
  return jeton
}

/** Consomme le lien et ouvre une session. Un lien ne sert qu'une fois. */
export async function ouvrirSession(env: Env, jetonLien: string): Promise<string | null> {
  const lien = await env.DB.prepare(
    'DELETE FROM liens_connexion WHERE empreinte = ? AND expire_le > ? RETURNING compte_id',
  )
    .bind(await empreinte(jetonLien), dans(0))
    .first<{ compte_id: number }>()
  if (!lien) return null
  const session = jetonAleatoire(32)
  await env.DB.prepare('INSERT INTO sessions (empreinte, compte_id, expire_le) VALUES (?, ?, ?)')
    .bind(await empreinte(session), lien.compte_id, dans(DUREE_SESSION * 1000))
    .run()
  return session
}

export const DUREE_SESSION = (60 * JOUR) / 1000

export async function compteDeSession(env: Env, session: string): Promise<Compte | null> {
  return env.DB.prepare(
    `SELECT c.id, c.email, c.nom, c.entreprise, c.telephone, c.sequence
       FROM sessions s JOIN comptes c ON c.id = s.compte_id
      WHERE s.empreinte = ? AND s.expire_le > ?`,
  )
    .bind(await empreinte(session), dans(0))
    .first<Compte>()
}

export async function fermerSession(env: Env, session: string): Promise<void> {
  await env.DB.prepare('DELETE FROM sessions WHERE empreinte = ?').bind(await empreinte(session)).run()
}
