// Test de l'appli avec un faux Claude : node tools/test_app.js [mobile|bureau] [dossier de captures]
const {chromium} = require('playwright'), http = require('http'), fs = require('fs'), path = require('path');
const root = path.join(__dirname, '..'), [, , mode = 'mobile', shots] = process.argv;
const view = mode === 'mobile' ? {viewport: {width: 390, height: 844}, colorScheme: 'light'} : {viewport: {width: 1280, height: 900}, colorScheme: 'dark'};
const type = {'.html': 'text/html; charset=utf-8', '.json': 'application/json'};
const srv = http.createServer((q, r) => { const f = path.join(root, q.url === '/' ? 'index.html' : path.normalize(q.url.split('?')[0]));
  fs.readFile(f, (x, d) => x ? r.writeHead(404).end() : r.writeHead(200, {'content-type': type[path.extname(f)] || 'text/plain'}).end(d)); });
let bad = 0; const ok = (n, v, x = '') => { if (!v) bad++; console.log((v ? 'ok   ' : 'ÉCHEC') + ' ' + n, v ? '' : x); };
const fake = () => { const store = {}, subs = [], snap = () => ({docs: Object.values(store).map(d => ({data: () => d}))}), s = async () => ({text: ''});
  s.limits = async () => ({images: {maxCount: 4}, webSearch: {maxSearches: 5}});
  s.json = async (p, o) => { if (o.webSearch) return {prix: [{montant: 20, devise: 'GBP', type: 'vente', date: '2026-12-20', site: 'eBay<b>', titre: '<img src=x onerror=window.xss=1>', url: 'https://example.com/a'}, {montant: 9, devise: 'EUR', type: 'demande', url: 'javascript:alert(1)'}]}; if (window.ans.code) throw window.ans; return window.ans; };
  window.claude = {use: async n => n === 'sample' ? s : n === 'user' ? {id: async () => 'u1'} : n === 'db' ? {doc: p => ({set: async v => { store[p] = v; subs.forEach(f => f(snap())); }, delete: async () => { delete store[p]; subs.forEach(f => f(snap())); }}), collection: () => ({onSnapshot: f => { subs.push(f); f(snap()); }})} : null}; };
const H = 'Lewis Hamilton', cases = [ // nom, réponse de Claude, texte attendu dans le résultat, dans le message
  ['numéro et nom exacts', {annee: 2026, numero: '302', nom: H, categorie: 'Black Edge', certitude: 'haute'}, /Black Edge[\s\S]*Rare[\s\S]*7,85 à 11 €/, /Carte trouvée/],
  ['tirage /50', {annee: 2026, numero: '323', nom: H, categorie: 'Turbo Chrome', tirage: 50, exemplaire: 7, certitude: 'haute'}, /Ultra rare[\s\S]*88 €/, /7\/50/],
  ['LE 04 = LE04', {annee: 2024, numero: 'LE 04', nom: 'Charles Leclerc', certitude: 'haute'}, /LE04/, /Carte trouvée/],
  ['numéro illisible', {annee: 2025, numero: null, nom: 'Kimi Antonelli', categorie: 'Diamond Pull', certitude: 'moyenne'}, /n° 317[\s\S]*Ce n’est pas elle/, /photo du dos/],
  ['numéro mal lu', {annee: 2026, numero: '44', nom: H, categorie: 'F1 Hero', certitude: 'moyenne'}, /n° 34/, /ne correspond pas/],
  ['pièce unique sans prix', {annee: 2026, numero: '320', nom: 'Max Verstappen', categorie: 'Turbo Chrome', tirage: 1, certitude: 'haute'}, /Pièce unique[\s\S]*Aucune vente trouvée/, /Carte trouvée/],
  ['pas une Turbo Attax', {turbo_attax: false, raison: 'Match Attax'}, /Le résultat s’affichera ici/, /ne reconnais pas/],
  ['carte commune', {annee: 2026, numero: '236', nom: 'Alex Albon', certitude: 'haute'}, /Commune[\s\S]*0,21 €/, /Carte trouvée/],
  ['accès refusé', {code: 'not_granted'}, /Alex Albon/, /refusé/]];
srv.listen(0, async () => { const b = await chromium.launch(), p = await b.newPage(view), errs = []; p.setDefaultTimeout(5000);
  try { p.on('pageerror', x => errs.push(x.message)); await p.addInitScript(fake); await p.goto(`http://localhost:${srv.address().port}/`); await p.waitForSelector('#live');
    const shot = n => shots && p.screenshot({path: path.join(shots, `${mode}-${n}.png`)}), wide = () => p.evaluate(() => document.documentElement.scrollWidth > innerWidth);
    ok('exemple affiché au départ', /Exemple/.test(await p.innerText('#res'))); await p.evaluate(() => document.fonts.ready); await shot('scanner'); ok('pas de débordement', !await wide());
    const png = await p.screenshot({clip: {x: 0, y: 0, width: 200, height: 280}}); await p.setInputFiles('#photo-face', {name: 'a.png', mimeType: 'image/png', buffer: png});
    for (const [n, a, res, msg] of cases) { await p.waitForSelector('#go:not([disabled])'); await p.evaluate(a => window.ans = a, a.code ? a : {turbo_attax: true, ...a}); await p.click('#go'); await p.waitForSelector('#go:not([disabled])');
      const r = await p.innerText('#res'), m = await p.innerText('#smsg') + r; ok(n, res.test(r) && msg.test(m), r.slice(0, 400) + '\n--' + m.slice(0, 200)); }
    await p.evaluate(a => window.ans = a, {turbo_attax: true, ...cases[0][1]}); await p.click('#go'); await p.click('#live'); await p.waitForSelector('#lmsg .ok');
    ok('prix du jour ajouté, lien dangereux écarté', /7,85 à 24 €/.test(await p.innerText('#res .big')) && !await p.locator('a[href^=javascript]').count() && !await p.evaluate(() => window.xss));
    await p.click('#add'); await p.click('nav a[href="#collection"]'); await p.click('.own button:last-child'); await p.waitForTimeout(50); ok('collection : 2 exemplaires', /16 à 48 €/.test(await p.innerText('.sum')) && /2\s*cartes/.test(await p.innerText('.sum'))); await shot('collection');
    for (let i = 0; i < 2; i++) { await p.click('.own button:first-child'); await p.waitForTimeout(50); } ok('collection vidée', /vide/.test(await p.innerText('#col')));
    await p.click('nav a[href="#cartes"]'); await p.fill('#q', 'hamilton black edge'); ok('recherche', (await p.innerText('#lst')).includes('n° 302')); await shot('cartes'); ok('pas de débordement (cartes)', !await wide());
    await p.click('nav a[href="#raretes"]'); ok('7 niveaux de rareté', await p.locator('#scale>div').count() === 7); await shot('raretes'); ok('pas de débordement (raretés)', !await wide());
    ok('aucune erreur JavaScript', !errs.length, errs.join()); } catch (x) { ok('exécution', false, x.message); }
  await b.close(); srv.close(); process.exit(bad ? 1 : 0); });
