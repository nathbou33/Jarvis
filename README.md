# Bonsuivi

Relance de devis pour les artisans. L'artisan note un devis envoyé, le service écrit au client trois fois en quinze jours, en son nom, et s'arrête dès que le client répond.

- [Mettre le site en ligne](docs/mise-en-ligne.md)
- [Trouver les premiers clients](docs/premiers-clients.md)

## Travailler en local

Il faut Node 22 ou plus récent.

```sh
npm install
cp .dev.vars.example .dev.vars
npm run dev
```

Le site s'ouvre sur http://localhost:8787. Aucun mail ne part : ils s'affichent sur http://localhost:8787/dev/courriels. Pour entrer, demandez un lien avec l'adresse `ADMIN_EMAIL` de `.dev.vars`, puis ouvrez-le depuis cette page.

Pour déclencher les relances à une date donnée :

```sh
curl "localhost:8787/cdn-cgi/handler/scheduled?time=$(date -d '2027-01-05 13:00' +%s)000"
```

`npm test` lance les tests, `npm run types` vérifie les types.

## Où est quoi

| Fichier | Rôle |
| --- | --- |
| `src/index.tsx` | Toutes les pages et les formulaires |
| `src/relances.ts` | Ce qui part, quand, et ce qui l'empêche de partir |
| `src/dates.ts` | Jours ouvrés, jours fériés, calcul des dates |
| `src/messages.ts` | Les trois textes par défaut |
| `src/courriel.ts` | Envoi des mails par Resend |
| `src/vues/` | Le HTML des pages |
| `public/style.css` | Tout le style |
| `migrations/` | La base de données |

## Règles d'envoi

- Une relance ne part que si l'artisan en a été prévenu un jour précédent.
- Envois de 9 h à 17 h, heure de Paris, jamais le week-end ni un jour férié. Annonces entre 17 h et 22 h.
- Jamais deux messages au même client à moins de deux jours d'écart, même après une panne.
- Un client qui répond « non » ou demande l'arrêt ne peut plus être relancé pour ce devis.
- Après trois échecs, la relance est abandonnée et l'artisan le voit sur la fiche du devis.
