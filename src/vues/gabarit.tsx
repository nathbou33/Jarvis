import type { Child } from 'hono/jsx'
import { NOM, type Compte } from '../config'

export const Logo = () => (
  <span class="logo">
    <svg viewBox="0 0 28 28" width="28" height="28" aria-hidden="true">
      <path d="M9 2h16v19H9z" fill="var(--rose)" />
      <path d="M3 7h16v19H3z" fill="#fff" stroke="var(--encre)" stroke-width="2" />
      <path d="m7 16.5 3.2 3.500L15.5 13" fill="none" stroke="var(--bleu)" stroke-width="2.6" />
    </svg>
    <span>{NOM}</span>
  </span>
)

export const Page = (p: {
  titre: string
  description?: string
  classe?: string
  script?: string
  indexer?: boolean
  /** Vignette et adresse affichées quand on partage le lien. */
  image?: string
  adresse?: string
  children?: Child
}) => (
  <html lang="fr">
    <head>
      <meta charset="utf-8" />
      <title>{p.titre}</title>
      <meta name="viewport" content="width=device-width, initial-scale=1" />
      {p.description && <meta name="description" content={p.description} />}
      {!p.indexer && <meta name="robots" content="noindex" />}
      {p.image && (
        <>
          <meta property="og:type" content="website" />
          <meta property="og:locale" content="fr_FR" />
          <meta property="og:title" content={p.titre} />
          <meta property="og:description" content={p.description} />
          <meta property="og:url" content={p.adresse} />
          <meta property="og:image" content={p.image} />
          <meta name="twitter:card" content="summary_large_image" />
          <link rel="canonical" href={p.adresse} />
        </>
      )}
      <meta name="theme-color" content="#1f3fa6" />
      <link rel="icon" href="/icones/icone.svg" type="image/svg+xml" />
      <link rel="apple-touch-icon" href="/icones/icone-180.png" />
      <link rel="manifest" href="/manifest.webmanifest" />
      <link rel="preload" href="/polices/barlow-latin-400-normal.woff2" as="font" type="font/woff2" crossorigin="" />
      <link rel="preload" href="/polices/barlow-semi-condensed-latin-700-normal.woff2" as="font" type="font/woff2" crossorigin="" />
      <link rel="stylesheet" href="/style.css" />
      {p.script && <script src={p.script} defer></script>}
    </head>
    <body class={p.classe}>{p.children}</body>
  </html>
)

export const PiedPublic = () => (
  <footer class="pied">
    <div class="large">
      <Logo />
      <nav aria-label="Informations">
        <a href="/connexion">Se connecter</a>
        <a href="/mentions-legales">Mentions légales</a>
        <a href="/confidentialite">Confidentialité</a>
      </nav>
    </div>
  </footer>
)

/** Page courte centrée : connexion, confirmation, réponse du client. */
export const PageSimple = (p: { titre: string; children?: Child; script?: string }) => (
  <Page titre={`${p.titre} · ${NOM}`} classe="simple" script={p.script}>
    <header class="large tete">
      <a href="/" aria-label={`${NOM}, accueil`}>
        <Logo />
      </a>
    </header>
    <main class="etroit">{p.children}</main>
  </Page>
)

export const PageAppli = (p: {
  titre: string
  compte: Compte
  admin: boolean
  actif?: 'devis' | 'reglages' | 'admin'
  children?: Child
}) => (
  <Page titre={`${p.titre} · ${NOM}`} classe="appli" script="/appli.js">
    <header class="barre">
      <div class="large">
        <a href="/devis" aria-label="Mes devis">
          <Logo />
        </a>
        <nav aria-label="Menu">
          <a href="/devis" aria-current={p.actif === 'devis' ? 'page' : undefined}>
            Devis
          </a>
          <a href="/reglages" aria-current={p.actif === 'reglages' ? 'page' : undefined}>
            Réglages
          </a>
          {p.admin && (
            <a href="/admin" aria-current={p.actif === 'admin' ? 'page' : undefined}>
              Demandes
            </a>
          )}
        </nav>
      </div>
    </header>
    <main class="large contenu">{p.children}</main>
  </Page>
)

export const Champ = (p: {
  nom: string
  libelle: string
  aide?: string
  erreur?: string
  valeur?: string | number
  type?: string
  [attribut: string]: unknown
}) => {
  const { nom, libelle, aide, erreur, valeur, type = 'text', ...reste } = p
  const decrit = [aide && `${nom}-aide`, erreur && `${nom}-erreur`].filter(Boolean).join(' ') || undefined
  const communs = {
    id: nom,
    name: nom,
    'aria-describedby': decrit,
    'aria-invalid': erreur ? 'true' : undefined,
    ...reste,
  }
  return (
    <div class="champ">
      <label for={nom}>{libelle}</label>
      {aide && (
        <p class="aide" id={`${nom}-aide`}>
          {aide}
        </p>
      )}
      {type === 'textarea' ? <textarea {...communs}>{valeur}</textarea> : <input type={type} value={valeur} {...communs} />}
      {erreur && (
        <p class="erreur" id={`${nom}-erreur`}>
          {erreur}
        </p>
      )}
    </div>
  )
}
