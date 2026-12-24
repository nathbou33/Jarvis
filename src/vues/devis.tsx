import type { Compte, Devis, Relance, Statut } from '../config'
import { dateComplete, dateLongue, ecartEnJours } from '../dates'
import { euros, rediger, sequenceDe, signature } from '../messages'
import type { Champs, Erreurs } from '../saisie'
import { Champ, PageAppli } from './gabarit'

export type DevisListe = Pick<
  Devis,
  'id' | 'client_nom' | 'objet' | 'montant_centimes' | 'envoye_le' | 'statut' | 'reponse'
> & { prochaine: string | null; envoyees: number }

export const LIBELLES: Record<Statut, string> = {
  attente: 'En attente',
  a_rappeler: 'À rappeler',
  accepte: 'Accepté',
  refuse: 'Perdu',
  arrete: 'Arrêté',
}

export const Pastille = ({ statut }: { statut: Statut }) => (
  <span class={`pastille ${statut}`}>{LIBELLES[statut]}</span>
)

function situation(d: DevisListe, aujourdhui: string): string {
  if (d.statut === 'a_rappeler') return d.reponse === 'oui' ? 'Donne suite, appelez pour signer' : 'Vous a posé une question'
  if (d.statut === 'attente') {
    if (d.prochaine) {
      const n = ecartEnJours(aujourdhui, d.prochaine)
      return `Message ${d.envoyees + 1} ${n <= 0 ? 'aujourd’hui' : n === 1 ? 'demain' : dateComplete(d.prochaine)}`
    }
    return 'Les trois messages sont partis'
  }
  return `Devis du ${dateLongue(d.envoye_le)}`
}

export const Lignes = (p: { devis: DevisListe[]; aujourdhui: string; inerte?: boolean }) => (
  <ul class="lignes">
    {p.devis.map((d) => {
      const contenu = (
        <>
          <span class="qui">
            <strong>{d.client_nom}</strong>
            <span>{d.objet}</span>
          </span>
          <span class="ou">
            <Pastille statut={d.statut} />
            <span>{situation(d, p.aujourdhui)}</span>
          </span>
          <span class="montant">{euros(d.montant_centimes)}</span>
        </>
      )
      return <li>{p.inerte ? <div class="ligne">{contenu}</div> : <a class="ligne" href={`/devis/${d.id}`}>{contenu}</a>}</li>
    })}
  </ul>
)

const Groupe = (p: { titre: string; devis: DevisListe[]; aujourdhui: string }) =>
  p.devis.length === 0 ? null : (
    <section class="groupe">
      <h2>
        {p.titre} <span class="compte">{p.devis.length}</span>
      </h2>
      <Lignes devis={p.devis} aujourdhui={p.aujourdhui} />
    </section>
  )

export const ListeDevis = (p: {
  compte: Compte
  admin: boolean
  devis: DevisListe[]
  recupere: number
  aujourdhui: string
}) => {
  const de = (...s: Statut[]) => p.devis.filter((d) => s.includes(d.statut))
  const ouverts = de('attente', 'a_rappeler')
  return (
    <PageAppli titre="Mes devis" compte={p.compte} admin={p.admin} actif="devis">
      <div class="entete">
        <h1>Mes devis</h1>
        <a class="bouton" href="/devis/nouveau">
          Ajouter un devis
        </a>
      </div>
      {p.devis.length === 0 ? (
        <section class="vide">
          <h2>Commencez par le dernier devis resté sans réponse</h2>
          <p>
            Il faut le nom du client, son mail, le montant et la date d’envoi. Le premier message part au plus tôt demain, et
            vous êtes prévenu la veille.
          </p>
          <a class="bouton" href="/devis/nouveau">
            Ajouter mon premier devis
          </a>
        </section>
      ) : (
        <>
          <dl class="totaux">
            <div>
              <dt>Devis en cours</dt>
              <dd>{euros(ouverts.reduce((s, d) => s + d.montant_centimes, 0))}</dd>
            </div>
            <div>
              <dt>Acceptés après une relance</dt>
              <dd>{euros(p.recupere)}</dd>
            </div>
          </dl>
          <Groupe titre="À rappeler" devis={de('a_rappeler')} aujourdhui={p.aujourdhui} />
          <Groupe titre="En attente" devis={de('attente')} aujourdhui={p.aujourdhui} />
          <Groupe titre="Terminés" devis={de('accepte', 'refuse', 'arrete')} aujourdhui={p.aujourdhui} />
        </>
      )}
    </PageAppli>
  )
}

export const FormulaireDevis = (p: {
  compte: Compte
  admin: boolean
  valeurs: Champs
  erreurs: Erreurs
  aujourdhui: string
  id?: number
  alerte?: string
}) => {
  const titre = p.id ? 'Corriger le devis' : 'Ajouter un devis'
  const premier = sequenceDe(p.compte)[0]!
  const v = p.valeurs
  const e = p.erreurs
  return (
    <PageAppli titre={titre} compte={p.compte} admin={p.admin} actif="devis">
      <a class="retour" href={p.id ? `/devis/${p.id}` : '/devis'}>
        Retour
      </a>
      <h1>{titre}</h1>
      {p.alerte && <p class="alerte" role="alert">{p.alerte}</p>}
      <div class="saisie">
      <form method="post" action={p.id ? `/devis/${p.id}/modifier` : '/devis'} class="formulaire" novalidate>
        <Champ nom="client_nom" libelle="Client" aide="Comme vous l’écririez après « Bonjour »." placeholder="Mme Garnier" valeur={v.client_nom} erreur={e.client_nom} maxlength={80} autocomplete="off" required />
        <Champ nom="client_email" libelle="Son adresse mail" type="email" inputmode="email" valeur={v.client_email} erreur={e.client_email} autocomplete="off" autocapitalize="none" required />
        <Champ nom="objet" libelle="Un devis pour…" aide="Ces mots sont repris tels quels dans les messages." placeholder="la peinture du salon" valeur={v.objet} erreur={e.objet} maxlength={120} autocapitalize="none" autocomplete="off" required />
        <div class="deux">
          <Champ nom="montant" libelle="Montant TTC, en euros" inputmode="decimal" placeholder="1840" valeur={v.montant} erreur={e.montant} autocomplete="off" required />
          {p.id ? (
            <input type="hidden" name="envoye_le" value={v.envoye_le} />
          ) : (
            <Champ nom="envoye_le" libelle="Envoyé le" type="date" max={p.aujourdhui} valeur={v.envoye_le} erreur={e.envoye_le} required />
          )}
        </div>
        <button class="bouton">{p.id ? 'Enregistrer' : 'Suivre ce devis'}</button>
      </form>
      {!p.id && (
        <aside class="direct" id="direct" data-objet={premier.objet} data-corps={premier.corps} hidden>
          <h2>Le premier message</h2>
          <div class="apercu">
            <p class="sujet"></p>
            <p class="texte"></p>
          </div>
          <p class="aide">Il s’écrit pendant que vous remplissez.</p>
          <span hidden>{signature(p.compte)}</span>
        </aside>
      )}
      </div>
    </PageAppli>
  )
}

const REPONSES = {
  oui: 'veut donner suite',
  question: 'a une question',
  non: 'ne donne pas suite',
  stop: 'ne veut plus recevoir de rappel',
} as const

export const FicheDevis = (p: { compte: Compte; admin: boolean; devis: Devis; relances: Relance[]; aujourdhui: string }) => {
  const { devis: d } = p
  const sequence = sequenceDe(p.compte)
  const suivante = d.statut === 'attente' ? p.relances.find((r) => r.statut === 'prevue') : undefined
  const etat = (r: Relance) => {
    if (r.statut === 'envoyee') return `Parti ${dateComplete(r.envoyee_le!)}`
    if (r.statut === 'annulee') return 'Annulé'
    if (r.statut === 'echec') return 'N’a pas pu partir, vérifiez l’adresse mail'
    if (r.statut === 'envoi') return 'En cours d’envoi'
    return d.statut === 'attente' ? `Prévu ${dateComplete(r.prevue_le)}` : 'Ne partira pas'
  }
  const Changer = (q: { vers: Statut; children: string; principal?: boolean }) => (
    <form method="post" action={`/devis/${d.id}/statut`}>
      <input type="hidden" name="statut" value={q.vers} />
      <button class={q.principal ? 'bouton' : 'bouton clair'}>{q.children}</button>
    </form>
  )
  return (
    <PageAppli titre={d.client_nom} compte={p.compte} admin={p.admin} actif="devis">
      <a class="retour" href="/devis">
        Mes devis
      </a>
      <div class="entete">
        <div>
          <h1>{d.client_nom}</h1>
          <p class="sous">
            {d.objet}, envoyé le {dateLongue(d.envoye_le)}
          </p>
          <p class="etat">
            <Pastille statut={d.statut} />
          </p>
        </div>
        <p class="gros">{euros(d.montant_centimes)}</p>
      </div>

      {d.reponse && (
        <section class={`reponse ${d.reponse}`}>
          <h2>
            {d.client_nom} {REPONSES[d.reponse]}
          </h2>
          {d.reponse_texte && <blockquote>{d.reponse_texte}</blockquote>}
          <p>
            <a href={`mailto:${d.client_email}`}>{d.client_email}</a>
          </p>
        </section>
      )}

      <div class="actions">
        {(d.statut === 'attente' || d.statut === 'a_rappeler') && (
          <>
            <Changer vers="accepte" principal>
              Devis accepté
            </Changer>
            <Changer vers="refuse">Devis perdu</Changer>
          </>
        )}
        {d.statut === 'attente' ? (
          <Changer vers="arrete">Arrêter les messages</Changer>
        ) : (
          d.reponse !== 'stop' &&
          d.reponse !== 'non' && <Changer vers="attente">Reprendre les messages</Changer>
        )}
      </div>

      <div class="fiche">
        <section>
          <h2>Les messages</h2>
          <ol class="etapes">
            {p.relances.map((r) => (
              <li class={d.statut !== 'attente' && r.statut === 'prevue' ? 'annulee' : r.statut}>
                <div>
                  <strong>Message {r.rang + 1}</strong>
                  <span>{etat(r)}</span>
                </div>
                {r.statut === 'prevue' && d.statut === 'attente' && (
                  <form method="post" action={`/devis/${d.id}/relances/${r.id}/annuler`}>
                    <button class="lien">Ne pas envoyer</button>
                  </form>
                )}
              </li>
            ))}
          </ol>
        </section>
        {suivante && sequence[suivante.rang] && (
          <section>
            <h2>Le prochain, tel qu’il partira</h2>
            <Apercu {...rediger(sequence[suivante.rang]!, d, p.compte)} a={d.client_email} />
            <p class="aide">
              Le texte se change dans les <a href="/reglages#messages">réglages</a>.
            </p>
          </section>
        )}
      </div>

      <div class="bas">
        <a href={`/devis/${d.id}/modifier`}>Corriger le devis</a>
        <form method="post" action={`/devis/${d.id}/supprimer`} data-confirmer="Supprimer ce devis et les coordonnées du client ? C’est définitif.">
          <button class="lien danger">Supprimer</button>
        </form>
      </div>
    </PageAppli>
  )
}

export const Apercu = (p: { sujet: string; texte: string; a?: string }) => (
  <div class="apercu">
    {p.a && <p class="a">À {p.a}</p>}
    <p class="sujet">{p.sujet}</p>
    <p class="texte">{p.texte}</p>
  </div>
)
