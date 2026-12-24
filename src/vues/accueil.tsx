import { NOM, PRIX_MENSUEL } from '../config'
import { rediger, SEQUENCE_PAR_DEFAUT } from '../messages'
import type { Champs, Erreurs } from '../saisie'
import { Apercu, Lignes, type DevisListe } from './devis'
import { Champ, Logo, Page, PiedPublic } from './gabarit'

const EXEMPLE = {
  client_nom: 'Mme Garnier',
  objet: 'la peinture du salon',
  montant_centimes: 202400,
  envoye_le: '2026-03-03',
}
const ARTISAN = { nom: 'Julien Morel', entreprise: 'Morel Peinture', telephone: '' }

const JOURS = [
  { id: 'j0', jour: 'Jour 0', quoi: 'Devis envoyé' },
  { id: 'j3', jour: 'Jour 3', quoi: 'Message 1' },
  { id: 'j8', jour: 'Jour 8', quoi: 'Message 2' },
  { id: 'j9', jour: 'Jour 9', quoi: 'Réponse' },
]

const Feuille = () => (
  <div class="feuille">
    <div class="f-haut">
      <strong>Morel Peinture</strong>
      <span>Devis n° 214</span>
    </div>
    <p class="f-client">
      Mme Garnier
      <br />
      Peinture du salon
    </p>
    <table>
      <tbody>
        <tr>
          <td>Lessivage et rebouchage, 62 m²</td>
          <td>434 €</td>
        </tr>
        <tr>
          <td>Deux couches sur les murs, 62 m²</td>
          <td>1 054 €</td>
        </tr>
        <tr>
          <td>Protection et nettoyage</td>
          <td>352 €</td>
        </tr>
        <tr class="f-tva">
          <td>TVA 10 %</td>
          <td>184 €</td>
        </tr>
        <tr class="f-total">
          <td>Total TTC</td>
          <td>2 024 €</td>
        </tr>
      </tbody>
    </table>
    <div class="f-signe">
      <span>Date et signature du client</span>
      <em aria-hidden="true">Bon pour accord</em>
    </div>
  </div>
)

const Demo = () => (
  <div class="demo">
    <fieldset class="jours">
      <legend class="cache">Suivre l’exemple jour par jour</legend>
      {JOURS.map((j) => (
        <label>
          <input type="radio" name="jour" id={j.id} checked={j.id === 'j3'} />
          <span>
            <strong>{j.jour}</strong>
            {j.quoi}
          </span>
        </label>
      ))}
    </fieldset>
    <div class="scene">
      <div class="liasse">
        <Feuille />
      </div>
      <div class="billets">
        <div class="billet b-j0">
          <p class="sujet">Vous notez le devis</p>
          <p class="texte">Le client, son mail, le montant. Vous repartez sur le chantier.</p>
        </div>
        <div class="billet b-j3">
          <Apercu {...rediger(SEQUENCE_PAR_DEFAUT[0]!, EXEMPLE, ARTISAN)} a="Mme Garnier" />
        </div>
        <div class="billet b-j8">
          <Apercu {...rediger(SEQUENCE_PAR_DEFAUT[1]!, EXEMPLE, ARTISAN)} a="Mme Garnier" />
        </div>
        <div class="billet b-j9">
          <p class="sujet">Mme Garnier veut donner suite</p>
          <p class="texte">
            « On peut commencer début avril ? » Les messages s’arrêtent. Vous l’appelez et vous passez faire signer.
          </p>
        </div>
      </div>
    </div>
  </div>
)

const AUJOURDHUI = '2026-03-10'
const LISTE: DevisListe[] = [
  { id: 1, client_nom: 'Mme Garnier', objet: 'la peinture du salon', montant_centimes: 202400, envoye_le: '2026-03-02', statut: 'a_rappeler', reponse: 'oui', prochaine: null, envoyees: 2 },
  { id: 2, client_nom: 'M. Benali', objet: 'le ravalement du pignon', montant_centimes: 618000, envoye_le: '2026-03-03', statut: 'attente', reponse: null, prochaine: '2026-03-11', envoyees: 1 },
  { id: 3, client_nom: 'SCI des Tilleuls', objet: 'la cage d’escalier', montant_centimes: 345000, envoye_le: '2026-03-09', statut: 'attente', reponse: null, prochaine: '2026-03-12', envoyees: 0 },
  { id: 4, client_nom: 'M. et Mme Roussel', objet: 'deux chambres', montant_centimes: 187000, envoye_le: '2026-02-17', statut: 'accepte', reponse: 'oui', prochaine: null, envoyees: 2 },
]

const REGLES: [string, string][] = [
  ['Prévenu la veille', 'La veille au soir, vous recevez la liste de ce qui part le lendemain. Le client vous a déjà rappelé ? Un clic et rien ne part.'],
  ['Trois messages, pas un de plus', 'Le client peut aussi tout arrêter lui-même, depuis chaque message.'],
  ['Jamais le week-end', 'Ni la nuit, ni les jours fériés. Les messages partent en semaine, à partir de 9 h.'],
  ['Vos mots', 'Les textes sont prêts, et vous pouvez tous les changer. Ils sont signés de votre nom.'],
]

const QUESTIONS: [string, string][] = [
  ['Ça ne va pas agacer mes clients ?', 'Ils vous ont demandé ce devis. Trois messages polis en deux semaines, c’est ce que vous feriez si vous aviez le temps. Et chacun peut les arrêter en un clic.'],
  ['Où arrivent les réponses ?', 'S’il clique dans le message, vous êtes prévenu et les relances s’arrêtent toutes seules. S’il répond au mail, sa réponse tombe directement dans votre boîte : pensez alors à noter le devis comme accepté ou perdu.'],
  ['Le client voit-il que c’est automatique ?', `Le message porte votre nom et celui de votre entreprise. Une petite ligne en bas précise qu’il a été envoyé avec ${NOM}.`],
  ['Je dois changer de logiciel de devis ?', `Non. Vous continuez avec le vôtre, ou avec Word, ou avec un carnet. ${NOM} ne fait que la relance.`],
  ['Ça marche sur téléphone ?', 'Oui, depuis le navigateur. Vous pouvez l’ajouter à l’écran d’accueil comme une application.'],
]

export const Accueil = (p: { valeurs?: Champs; erreurs?: Erreurs; inscrit?: boolean }) => {
  const v = p.valeurs ?? {}
  const e = p.erreurs ?? {}
  return (
    <Page
      titre={`${NOM} : la relance de devis pour les artisans`}
      description="Vos devis sans réponse, relancés en votre nom par mail. Trois messages, vous êtes prévenu la veille, tout s’arrête dès que le client répond."
      classe="accueil"
      script="/accueil.js"
      indexer
    >
      <div class="heros">
        <header class="large tete">
          <Logo />
          <nav aria-label="Menu">
            <a href="#prix">Prix</a>
            <a href="/connexion">Se connecter</a>
          </nav>
        </header>
        <main class="large heros-corps">
          <div class="propos">
            <h1>Vos devis sans réponse, on les relance pour vous</h1>
            <p>
              Vous envoyez le devis, vous retournez sur le chantier. {NOM} écrit au client en votre nom et vous prévient dès
              qu’il répond.
            </p>
            <a class="bouton jaune" href="#acces">
              Demander un accès
            </a>
          </div>
          <Demo />
        </main>
      </div>

      <section class="calcul">
        <div class="large">
          <h2>Combien dorment chez vous ?</h2>
          <div class="calcul-corps">
            <div class="reglettes">
              <label for="nb">
                Devis restés sans réponse chaque mois <output id="nb-val">4</output>
              </label>
              <input type="range" id="nb" min="1" max="20" value="4" />
              <label for="moyen">
                Montant moyen d’un devis <output id="moyen-val">1 500 €</output>
              </label>
              <input type="range" id="moyen" min="200" max="10000" step="100" value="1500" />
            </div>
            <div class="resultat" aria-live="polite">
              <p class="enorme" id="total">
                6 000 €
              </p>
              <p>
                de travail chiffré chaque mois et resté sans nouvelles. Un seul devis récupéré à ce prix, c’est{' '}
                <strong id="mois">78 mois</strong> de {NOM}.
              </p>
            </div>
          </div>
        </div>
      </section>

      <section class="bande">
        <div class="large cote">
          <div>
            <h2>Un coup d’œil, vous savez qui rappeler</h2>
            <p>
              Ajouter un devis, c’est cinq cases. Ensuite, la liste se tient à jour : ceux qui ont répondu en haut, les autres
              suivent leur cours.
            </p>
          </div>
          <figure>
            <Lignes devis={LISTE} aujourdhui={AUJOURDHUI} inerte />
            <figcaption>Exemple avec des clients inventés</figcaption>
          </figure>
        </div>
      </section>

      <section class="bande regles">
        <div class="large">
          <h2>C’est vous qui gardez la main</h2>
          <dl>
            {REGLES.map(([t, d]) => (
              <div>
                <dt>{t}</dt>
                <dd>{d}</dd>
              </div>
            ))}
          </dl>
        </div>
      </section>

      <section class="acces" id="prix">
        <div class="large cote">
          <div>
            <h2>Un seul prix</h2>
            <p class="enorme">{PRIX_MENSUEL} €</p>
            <p>
              par mois, sans engagement, avec autant de devis que vous en faites. {NOM} démarre : l’accès est gratuit pendant la
              phase de test. On vous préviendra avant de passer au tarif normal, et on ne vous demande pas de carte bancaire.
            </p>
          </div>
          <div id="acces" class="carton">
            {p.inscrit ? (
              <div role="status">
                <h2>C’est noté</h2>
                <p>On ouvre les accès petit à petit. Vous recevrez un mail avec votre lien dès que c’est votre tour.</p>
              </div>
            ) : (
              <form method="post" action="/attente#acces" class="formulaire" novalidate>
                <h2>Demander un accès</h2>
                <Champ nom="email" libelle="Votre adresse mail" type="email" inputmode="email" autocomplete="email" autocapitalize="none" valeur={v.email} erreur={e.email} required />
                <Champ nom="metier" libelle="Votre métier" placeholder="Peintre, plombier, paysagiste…" valeur={v.metier} maxlength={60} />
                <div class="champ">
                  <label for="devis_par_mois">Devis envoyés par mois</label>
                  <select id="devis_par_mois" name="devis_par_mois">
                    {['moins de 5', '5 à 15', '15 à 30', 'plus de 30'].map((o) => (
                      <option selected={v.devis_par_mois === o}>{o}</option>
                    ))}
                  </select>
                </div>
                <div class="piege" aria-hidden="true">
                  <label for="site_web">Ne pas remplir</label>
                  <input id="site_web" name="site_web" tabindex={-1} autocomplete="off" />
                </div>
                <button class="bouton">Demander un accès</button>
              </form>
            )}
          </div>
        </div>
      </section>

      <section class="bande">
        <div class="large cote questions">
          <h2>Ce qu’on nous demande</h2>
          <div>
            {QUESTIONS.map(([q, r]) => (
              <details>
                <summary>{q}</summary>
                <p>{r}</p>
              </details>
            ))}
          </div>
        </div>
      </section>
      <PiedPublic />
    </Page>
  )
}
