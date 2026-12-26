// Test de la version hébergée (sans Claude), servie sous /Jarvis/turbo-attax/ comme sur GitHub Pages : node tools/test_site.js [dossier de captures]
const {chromium} = require('playwright'), http = require('http'), fs = require('fs'), path = require('path');
const root = path.join(__dirname, '..'), shots = process.argv[2], base = '/Jarvis/turbo-attax/';
const type = {'.html': 'text/html; charset=utf-8', '.json': 'application/json', '.js': 'text/javascript', '.png': 'image/png', '.gz': 'application/gzip', '.webmanifest': 'application/manifest+json'}, manque = [];
const srv = http.createServer((q, r) => { const u = q.url.split('?')[0]; if (!u.startsWith(base)) { manque.push(u); return r.writeHead(404).end(); } const f = path.join(root, path.normalize(u.slice(base.length) || 'index.html'));
  fs.readFile(f, (x, d) => { if (x) { manque.push(u); return r.writeHead(404).end(); } r.writeHead(200, {'content-type': type[path.extname(f)] || 'text/plain'}).end(d); }); });
let bad = 0; const ok = (n, v, x = '') => { if (!v) bad++; console.log((v ? 'ok   ' : 'ÉCHEC') + ' ' + n, v ? '' : x); };
const carte = l => `<body style="margin:0;background:#111;color:#fff;font:700 44px sans-serif;text-align:center">${l.map(t => `<p style="margin:70px 0">${t}</p>`).join('')}`;
srv.listen(0, async () => { const b = await chromium.launch(), p = await b.newPage({viewport: {width: 390, height: 844}, colorScheme: 'light'}), errs = [], dehors = []; p.setDefaultTimeout(20000);
  try { p.on('pageerror', x => errs.push(x.message)); p.on('request', q => { const h = new URL(q.url()); if (/^http/.test(h.protocol) && h.hostname !== 'localhost' && !/fonts\.(googleapis|gstatic)\.com$/.test(h.hostname)) dehors.push(q.url()); });
    const photo = async l => { const q = await b.newPage({viewport: {width: 630, height: 880}}); await q.setContent(carte(l)); const f = await q.screenshot(); await q.close(); return {name: 'carte.png', mimeType: 'image/png', buffer: f}; };
    const go = async () => { await p.click('#go'); await p.waitForFunction(() => document.getElementById('go').textContent === 'Reconnaître la carte'); return {r: await p.innerText('#res'), m: await p.innerText('#smsg')}; };
    const shot = n => shots && p.screenshot({path: path.join(shots, `site-${n}.png`)});
    await p.goto(`http://localhost:${srv.address().port}${base}`); await p.waitForSelector('#solo:not([hidden])'); await p.evaluate(() => document.fonts.ready); await shot('scanner');
    ok('pas de débordement', !await p.evaluate(() => document.documentElement.scrollWidth > innerWidth)); ok('bouton éteint sans photo ni numéro', await p.isDisabled('#go'));
    let x; await p.fill('#num', 'le 8'); await p.selectOption('#an', '2026'); x = await go(); ok('numéro + année', /Isack Hadjar[\s\S]*Limited Edition/.test(x.r) && /Voici la carte n° LE8 de 2026/.test(x.r), x.r.slice(0, 300));
    await p.fill('#num', '999'); x = await go(); ok('numéro inconnu', /Aucune carte n° 999 en 2026/.test(x.m) && /s’affichera ici/.test(x.r), x.m);
    await p.selectOption('#an', ''); await p.fill('#num', '302'); x = await go(); ok('numéro sans année : toutes les années proposées', /une par année/.test(x.r) && await p.locator('#res .it').count() >= 3, x.r.slice(0, 300));
    await p.fill('#num', ''); await p.setInputFiles('#photo-face', await photo(['BLACK EDGE EDITION', 'LEWIS HAMILTON', 'FERRARI'])); x = await go(); ok('photo seule', /Lewis Hamilton[\s\S]*Black Edge/.test(x.r) && /Proposition à vérifier/.test(x.r), x.m + x.r.slice(0, 300)); await shot('photo');
    await p.setInputFiles('#photo-face', await photo(['QUALIFYING MASTER', 'PIERRE GASLY', 'ATTACK 70'])); await p.fill('#num', '103'); x = await go(); ok('photo + numéro : bonne année choisie', /Turbo Attax 2023, n° 103/.test(x.r) && /D’après la photo/.test(x.r), x.r.slice(0, 300));
    await p.fill('#num', ''); await p.setInputFiles('#photo-face', await photo(['', ''])); x = await go(); ok('photo illisible : demande le numéro', /Tape son petit numéro/.test(x.m) && /s’affichera ici/.test(x.r), x.m);
    ok('photo jamais envoyée ailleurs', !dehors.length, dehors.join());
    await p.fill('#num', '302'); await p.selectOption('#an', '2026'); await go(); await p.click('#add'); await p.waitForFunction(() => /Ajoutée/.test(document.getElementById('amsg').textContent)); await p.reload(); await p.waitForSelector('.big'); await p.click('nav a[href="#collection"]'); await p.waitForSelector('#v-collection:not([hidden])');
    x = await p.innerText('#col'); ok('collection gardée après rechargement', /Lewis Hamilton/.test(x) && /écran d’accueil/.test(x), x.slice(0, 200)); await shot('collection');
    const i = await p.evaluate(async () => { const m = await (await fetch('app.webmanifest')).json(); return Promise.all(m.icons.map(async k => (await fetch(k.src)).ok)); }); ok('icônes de l’écran d’accueil', i.length === 2 && i.every(Boolean));
    ok('aucun fichier manquant', !manque.length, manque.join()); ok('aucune erreur JavaScript', !errs.length, errs.join()); } catch (x) { ok('exécution', false, x.message); }
  await b.close(); srv.close(); process.exit(bad ? 1 : 0); });
