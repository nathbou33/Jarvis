import { NOM, type Compte, type Devis, type Env } from '../config'
import { dateLongue } from '../dates'
import { euros, sequenceDe, type Etape } from '../messages'
import type { Champs, Erreurs } from '../saisie'
import { Champ, PageAppli, PageSimple, PiedPublic, Page, Logo } from './gabarit'

export const Connexion = (p: { erreur?: string; email?: string }) => (
  <PageSimple titre="Se connecter">
    <h1>Se connecter</h1>
    <p>Pas de mot de passe : on vous envoie un lien par mail.</p>
    <form method="post" action="/connexion" class="formulaire" novalidate>
      <Champ nom="email" libelle="Votre adresse mail" type="email" inputmode="email" autocomplete="email" autocapitalize="none" valeur={p.email} erreur={p.erreur} required />
      <button class="bouton">Recevoir le lien</button>
    </form>
    <p class="aide">
      Pas encore de compte ? <a href="/#acces">Demandez un accès</a>.
    </p>
  </PageSimple>
)

export const Message = (p: { titre: string; texte: string; lien?: { vers: string; libelle: string } }) => (
  <PageSimple titre={p.titre}>
    <h1>{p.titre}</h1>
    <p>{p.texte}</p>
    {p.lien && (
      <a class="bouton" href={p.lien.vers}>
        {p.lien.libelle}
      </a>
    )}
  </PageSimple>
)

export const Entrer = (p: { jeton: string }) => (
  <PageSimple titre="Bienvenue">
    <h1>Content de vous voir</h1>
    <form method="post" action="/entrer">
      <input type="hidden" name="jeton" value={p.jeton} />
      <button class="bouton">Ouvrir mes devis</button>
    </form>
  </PageSimple>
)

export const PageClient = (p: { devis: Devis; compte: Pick<Compte, 'nom' | 'entreprise' | 'telephone'>; erreur?: string }) => {
  const d = p.devis
  const qui = p.compte.entreprise || p.compte.nom
  return (
    <Page titre={`Votre devis · ${qui}`} classe="simple client">
      <main class="etroit">
        <p class="expediteur">{qui}</p>
        <h1>Votre devis pour {d.objet}</h1>
        <p class="gros">{euros(d.montant_centimes)}</p>
        <p class="sous">Envoyé le {dateLongue(d.envoye_le)}</p>
        <form method="post" action={`/r/${d.jeton}`} class="formulaire">
          <fieldset class="choix">
            <legend>Que souhaitez-vous faire ?</legend>
            <label>
              <input type="radio" name="reponse" value="oui" required />
              <span>
                <strong>Je donne suite</strong> {qui} vous recontacte pour la signature. Ceci ne vous engage pas encore.
              </span>
            </label>
            <label>
              <input type="radio" name="reponse" value="question" />
              <span>
                <strong>J’ai une question</strong> Un prix, une date, un détail à changer.
              </span>
            </label>
            <label>
              <input type="radio" name="reponse" value="non" />
              <span>
                <strong>Je ne donne pas suite</strong> Vous ne recevrez plus de message pour ce devis.
              </span>
            </label>
          </fieldset>
          {p.erreur && <p class="erreur" role="alert">{p.erreur}</p>}
          <Champ nom="texte" libelle="Un mot à ajouter ? (facultatif)" type="textarea" rows={3} maxlength={1000} />
          <button class="bouton">Envoyer ma réponse</button>
        </form>
        {p.compte.telephone && (
          <p class="aide">
            Ou appelez directement : <a href={`tel:${p.compte.telephone.replace(/[^+\d]/g, '')}`}>{p.compte.telephone}</a>
          </p>
        )}
      </main>
    </Page>
  )
}

export const StopClient = (p: { jeton: string; qui: string }) => (
  <Page titre={`Arrêter les rappels · ${p.qui}`} classe="simple client">
    <main class="etroit">
      <p class="expediteur">{p.qui}</p>
      <h1>Ne plus recevoir de rappel pour ce devis ?</h1>
      <form method="post" action={`/r/${p.jeton}/stop`}>
        <button class="bouton">Arrêter les rappels</button>
      </form>
      <p class="aide">
        Vous préférez répondre ? <a href={`/r/${p.jeton}`}>Voir le devis</a>
      </p>
    </main>
  </Page>
)

export const MerciClient = (p: { qui: string; titre: string; texte: string }) => (
  <Page titre={`${p.titre} · ${p.qui}`} classe="simple client">
    <main class="etroit">
      <p class="expediteur">{p.qui}</p>
      <h1>{p.titre}</h1>
      <p>{p.texte}</p>
    </main>
  </Page>
)

export const Reglages = (p: {
  compte: Compte
  admin: boolean
  valeurs?: Champs
  erreurs?: Erreurs
  enregistre?: boolean
}) => {
  const e = p.erreurs ?? {}
  const c = p.compte
  const nouveau = !c.entreprise
  const val = (cle: string, sinon: string | number) => p.valeurs?.[cle] ?? sinon
  return (
    <PageAppli titre="Réglages" compte={c} admin={p.admin} actif="reglages">
      <h1>{nouveau ? 'Deux minutes pour vous installer' : 'Réglages'}</h1>
      {nouveau && <p class="sous">Vos messages partent signés de ces informations.</p>}
      {p.enregistre && <p class="succes" role="status">C’est enregistré.</p>}
      {Object.keys(e).length > 0 && <p class="alerte" role="alert">Rien n’est enregistré : il reste des champs à corriger.</p>}
      <form method="post" action="/reglages" class="formulaire large-form" novalidate>
        <section>
          <h2>Votre signature</h2>
          <div class="deux">
            <Champ nom="nom" libelle="Prénom et nom" valeur={val('nom', c.nom)} erreur={e.nom} autocomplete="name" maxlength={80} required />
            <Champ nom="entreprise" libelle="Entreprise" valeur={val('entreprise', c.entreprise)} erreur={e.entreprise} autocomplete="organization" maxlength={80} required />
          </div>
          <Champ nom="telephone" libelle="Téléphone (facultatif)" type="tel" valeur={val('telephone', c.telephone)} erreur={e.telephone} autocomplete="tel" />
          <p class="aide">Les réponses de vos clients arrivent sur {c.email}.</p>
        </section>
        <section id="messages">
          <h2>Vos trois messages</h2>
          <p class="aide">
            Ces textes marchent tels quels. Les mots entre accolades sont remplacés pour chaque client :{' '}
            {'{client}, {objet}, {montant}, {date}, {entreprise}'}. Votre signature s’ajoute toute seule. Un nouveau texte vaut
            pour tous les messages à venir, un nouveau délai pour les prochains devis seulement.
          </p>
          {sequenceDe(c).map((etape: Etape, i) => (
            <fieldset class="message">
              <legend>Message {i + 1}</legend>
              <Champ nom={`delai${i}`} libelle="Jours après l’envoi du devis" type="number" min={1} max={90} inputmode="numeric" valeur={val(`delai${i}`, etape.delai)} erreur={e[`delai${i}`]} />
              <Champ nom={`objet${i}`} libelle="Objet du mail" valeur={val(`objet${i}`, etape.objet)} erreur={e[`objet${i}`]} maxlength={150} />
              <Champ nom={`corps${i}`} libelle="Message" type="textarea" rows={9} valeur={val(`corps${i}`, etape.corps)} erreur={e[`corps${i}`]} maxlength={2000} />
            </fieldset>
          ))}
        </section>
        <button class="bouton">{nouveau ? 'C’est bon, on commence' : 'Enregistrer'}</button>
      </form>
      <div class="bas">
        <form method="post" action="/sortir">
          <button class="lien">Se déconnecter</button>
        </form>
        <form method="post" action="/reglages/supprimer" data-confirmer="Supprimer votre compte, tous vos devis et les coordonnées de vos clients ? C’est définitif.">
          <button class="lien danger">Supprimer mon compte</button>
        </form>
      </div>
    </PageAppli>
  )
}

export type Demande = { id: number; email: string; metier: string; devis_par_mois: string; cree_le: string; invite_le: string | null }

export const Admin = (p: { compte: Compte; demandes: Demande[]; comptes: number; devis: number }) => (
  <PageAppli titre="Demandes d’accès" compte={p.compte} admin actif="admin">
    <h1>Demandes d’accès</h1>
    <p class="sous">
      {p.demandes.length} demandes, {p.comptes} comptes, {p.devis} devis suivis.
    </p>
    {p.demandes.length === 0 ? (
      <section class="vide">
        <h2>Personne pour l’instant</h2>
        <p>Les demandes faites depuis la page d’accueil arrivent ici.</p>
      </section>
    ) : (
      <ul class="lignes">
        {p.demandes.map((d) => (
          <li>
            <div class="ligne">
              <span class="qui">
                <strong>{d.email}</strong>
                <span>{[d.metier, d.devis_par_mois && `${d.devis_par_mois} devis par mois`].filter(Boolean).join(', ')}</span>
              </span>
              <span class="ou">
                <span>{dateLongue(d.cree_le.slice(0, 10))}</span>
              </span>
              {d.invite_le ? (
                <span class="montant">Invité</span>
              ) : (
                <form method="post" action="/admin/inviter">
                  <input type="hidden" name="id" value={d.id} />
                  <button class="bouton clair">Inviter</button>
                </form>
              )}
            </div>
          </li>
        ))}
      </ul>
    )}
  </PageAppli>
)

const ACompleter = ({ valeur }: { valeur: string }) => (valeur ? <>{valeur}</> : <mark>à compléter avant la mise en ligne</mark>)

const PageTexte = (p: { titre: string; children?: unknown }) => (
  <Page titre={`${p.titre} · ${NOM}`} classe="simple">
    <header class="large tete">
      <a href="/">
        <Logo />
      </a>
    </header>
    <main class="etroit prose">
      <h1>{p.titre}</h1>
      {p.children as never}
    </main>
    <PiedPublic />
  </Page>
)

export const MentionsLegales = ({ env }: { env: Env }) => (
  <PageTexte titre="Mentions légales">
    <h2>Éditeur du site</h2>
    <p>
      <ACompleter valeur={env.EDITEUR_NOM} />
      <br />
      Adresse : <ACompleter valeur={env.EDITEUR_ADRESSE} />
      <br />
      SIREN : <ACompleter valeur={env.EDITEUR_SIREN} />
      <br />
      Contact : <ACompleter valeur={env.CONTACT_EMAIL} />
    </p>
    <h2>Hébergeur</h2>
    <p>Cloudflare, Inc., 101 Townsend Street, San Francisco, CA 94107, États-Unis.</p>
  </PageTexte>
)

export const Confidentialite = ({ env }: { env: Env }) => (
  <PageTexte titre="Confidentialité">
    <h2>Si vous utilisez {NOM}</h2>
    <p>
      On garde votre adresse mail, votre nom, votre entreprise, votre téléphone si vous le donnez, et les devis que vous
      ajoutez. Ces données servent uniquement à faire fonctionner le service. Vous pouvez supprimer un devis ou tout votre
      compte à tout moment. L’effacement est immédiat, une sauvegarde technique peut en garder une copie jusqu’à 30 jours.
    </p>
    <h2>Si vous avez reçu un message</h2>
    <p>
      Une entreprise à qui vous avez demandé un devis utilise {NOM} pour vous écrire. Elle a indiqué votre nom, votre adresse
      mail, l’objet et le montant du devis. C’est elle qui est responsable de ces données, {NOM} les traite pour son compte.
      Chaque message contient un lien pour ne plus en recevoir.
    </p>
    <h2>Si vous avez demandé un accès</h2>
    <p>On garde votre adresse mail et votre métier pour vous répondre. Écrivez-nous pour les faire effacer.</p>
    <h2>Prestataires</h2>
    <p>
      Le site et sa base sont hébergés par Cloudflare, les mails partent par Resend. Ces deux sociétés sont américaines.
      Aucune donnée n’est vendue, et il n’y a ni publicité ni outil de mesure d’audience. Le seul cookie est celui qui vous
      garde connecté.
    </p>
    <h2>Vos droits</h2>
    <p>
      Vous pouvez demander à voir, corriger ou effacer vos données : <ACompleter valeur={env.CONTACT_EMAIL} />. Vous pouvez
      aussi saisir la CNIL sur cnil.fr.
    </p>
  </PageTexte>
)

export const BoiteDev = (p: { courriels: { id: number; destinataire: string; expediteur: string; sujet: string; texte: string; cree_le: string }[] }) => (
  <PageTexte titre="Mails envoyés en local">
    {p.courriels.map((c) => (
      <article class="apercu">
        <p class="a">
          De {c.expediteur} à {c.destinataire}
        </p>
        <p class="sujet">{c.sujet}</p>
        <p class="texte">
          {c.texte.split(/(https?:\/\/\S+)/).map((s) => (s.startsWith('http') ? <a href={s}>{s}</a> : s))}
        </p>
      </article>
    ))}
  </PageTexte>
)
