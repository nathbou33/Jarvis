import { NOM, type Env } from './config'

export interface Courriel {
  a: string
  /** Nom affiché de l'expéditeur. L'adresse est toujours celle du service. */
  de?: string
  repondreA?: string
  sujet: string
  texte: string
  bouton?: { libelle: string; lien: string }
  pied?: { texte: string; libelle: string; lien: string }
  entetes?: Record<string, string>
  /** Évite un doublon si le même envoi est tenté deux fois. */
  cle?: string
}

const echapper = (s: string) =>
  s.replace(/[&<>"']/g, (c) => `&#${c.charCodeAt(0)};`)

function enHtml(c: Courriel): string {
  const paragraphes = c.texte
    .split(/\n{2,}/)
    .map((p) => `<p style="margin:0 0 16px">${echapper(p).replace(/\n/g, '<br>')}</p>`)
    .join('')
  const bouton = c.bouton
    ? `<p style="margin:24px 0"><a href="${echapper(c.bouton.lien)}" style="color:#1f3fa6;font-weight:600">${echapper(c.bouton.libelle)}</a></p>`
    : ''
  const pied = c.pied
    ? `<p style="margin:32px 0 0;color:#666;font-size:13px">${echapper(c.pied.texte)} <a href="${echapper(c.pied.lien)}" style="color:#666">${echapper(c.pied.libelle)}</a></p>`
    : ''
  return `<!doctype html><html lang="fr"><body style="margin:0;padding:16px;font:16px/1.5 Arial,sans-serif;color:#1b1b1b"><div style="max-width:560px">${paragraphes}${bouton}${pied}</div></body></html>`
}

function enTexte(c: Courriel): string {
  let t = c.texte
  if (c.bouton) t += `\n\n${c.bouton.libelle} :\n${c.bouton.lien}`
  if (c.pied) t += `\n\n--\n${c.pied.texte}\n${c.pied.libelle} : ${c.pied.lien}`
  return t
}

export async function envoyer(env: Env, c: Courriel): Promise<void> {
  const nom = (c.de ?? NOM).replace(/["\\<>\r\n]/g, ' ').trim()
  const from = `"${nom}" <${env.ADRESSE_ENVOI}>`
  const texte = enTexte(c)
  const html = enHtml(c)

  if (env.DEV === '1') {
    await env.DB.prepare(
      'INSERT INTO courriels_dev (destinataire, expediteur, sujet, texte, html, cree_le) VALUES (?, ?, ?, ?, ?, ?)',
    )
      .bind(c.a, from, c.sujet, texte, html, new Date().toISOString())
      .run()
    return
  }
  if (!env.RESEND_API_KEY) throw new Error('RESEND_API_KEY manquante : aucun mail ne peut partir')

  const r = await fetch('https://api.resend.com/emails', {
    method: 'POST',
    headers: {
      authorization: `Bearer ${env.RESEND_API_KEY}`,
      'content-type': 'application/json',
      ...(c.cle ? { 'idempotency-key': c.cle } : {}),
    },
    body: JSON.stringify({
      from,
      to: [c.a],
      reply_to: c.repondreA,
      subject: c.sujet,
      text: texte,
      html,
      headers: c.entetes,
    }),
  })
  if (!r.ok) throw new Error(`Resend a répondu ${r.status} : ${(await r.text()).slice(0, 300)}`)
}
