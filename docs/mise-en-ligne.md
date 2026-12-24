# Mettre Bonsuivi en ligne

Coût : le nom de domaine, autour de 10 € par an. Cloudflare et Resend ont une offre gratuite suffisante pour démarrer.

## 1. Le domaine

Achetez `bonsuivi.fr` (non enregistré au 24 décembre 2026, à vérifier) chez OVH, Gandi ou un autre. Avant de payer, cherchez aussi le nom sur [data.inpi.fr](https://data.inpi.fr) pour voir si une marque existe déjà.

Créez un compte sur [cloudflare.com](https://dash.cloudflare.com/sign-up), ajoutez le domaine, et recopiez chez le vendeur du domaine les deux serveurs DNS que Cloudflare indique.

## 2. Les mails

1. Créez un compte sur [resend.com](https://resend.com), ajoutez le domaine, et copiez dans Cloudflare les lignes DNS demandées. Attendez que le domaine soit marqué « Verified ».
2. Créez une clé API avec le droit d'envoi seulement. Gardez-la pour l'étape 3.
3. Dans Cloudflare, « Email Routing », créez `contact@bonsuivi.fr` redirigé vers votre boîte.

L'offre gratuite de Resend s'arrête à 100 mails par jour et 3 000 par mois.

## 3. Le site

Sur un ordinateur avec [Node](https://nodejs.org) installé, dans le dossier du projet :

```sh
npm install
npx wrangler login
npx wrangler d1 create bonsuivi --location weur
```

La dernière commande affiche un `database_id`. Copiez-le dans `wrangler.jsonc`, et remplissez au même endroit :

| Variable | Exemple |
| --- | --- |
| `ADRESSE_SITE` | `https://bonsuivi.fr` |
| `ADRESSE_ENVOI` | `relances@bonsuivi.fr` |
| `EDITEUR_NOM`, `EDITEUR_ADRESSE`, `EDITEUR_SIREN` | ceux de la micro-entreprise |
| `CONTACT_EMAIL` | `contact@bonsuivi.fr` |

Ajoutez aussi le domaine, juste après la ligne `"main"` :

```json
"routes": [{ "pattern": "bonsuivi.fr", "custom_domain": true }],
```

Puis :

```sh
npm run deploy
npx wrangler secret put RESEND_API_KEY
npx wrangler secret put ADMIN_EMAIL
```

`ADMIN_EMAIL` est votre adresse. Elle vous donne accès à la page « Demandes », où vous invitez les gens. Ne mettez jamais la clé Resend dans un fichier du dépôt.

## 4. Vérifier avant d'en parler

1. Demandez un accès avec une deuxième adresse à vous, puis invitez-la depuis « Demandes ».
2. Connectez-vous avec, et ajoutez un devis dont le client est une troisième adresse, chez Gmail de préférence.
3. Attendez le mail de la veille, puis celui du client. Regardez qu'il n'arrive pas dans les indésirables.
4. Répondez « Je donne suite » et vérifiez que l'artisan reçoit l'avis.

## 5. Avant de faire payer

- Créez la micro-entreprise sur [formalites.entreprises.gouv.fr](https://formalites.entreprises.gouv.fr). C'est gratuit, les sites qui font payer sont des intermédiaires.
- Le paiement n'est pas encore dans l'appli. Pour les premiers clients, un lien de paiement Stripe envoyé par mail suffit.
- Écrivez des conditions de vente et un contrat de sous-traitance des données (article 28 du RGPD), puisque l'appli garde les coordonnées des clients des artisans.
