'use strict';
const test = require('node:test');
const assert = require('node:assert/strict');

const geo = require('../js/geo.js');
const calc = require('../js/calc.js');
const routing = require('../js/routing.js');
const Tracker = require('../js/tracker.js');
const gpx = require('../js/gpx.js');

const PARIS = [48.8566, 2.3522];
const LYON = [45.764, 4.8357];

/* ---------------- calc ---------------- */
test('calc: la troisième valeur se déduit des deux autres', () => {
  // 10 km à 6:00/km → 1 h
  let r = calc.solve({ distanceKm: 10, durationSec: NaN, speedKmh: 10 }, 'duration');
  assert.equal(Math.round(r.durationSec), 3600);
  // 45 min à 12 km/h → 9 km
  r = calc.solve({ distanceKm: NaN, durationSec: 2700, speedKmh: 12 }, 'distance');
  assert.ok(Math.abs(r.distanceKm - 9) < 1e-9);
  // 21,1 km en 1 h 45 → 12,06 km/h
  r = calc.solve({ distanceKm: 21.1, durationSec: 6300, speedKmh: NaN }, 'pace');
  assert.ok(Math.abs(r.speedKmh - 12.057) < 0.001);
});

test('calc: formats français', () => {
  assert.equal(calc.formatPace(330), '5:30');
  assert.equal(calc.formatPace(calc.paceFromSpeed(12)), '5:00');
  assert.equal(calc.formatSpeed(18.46), '18,5');
  assert.equal(calc.formatSpeed(20), '20');
  assert.equal(calc.formatDistance(850), '850 m');
  assert.equal(calc.formatDistance(5240), '5,24 km');
  assert.equal(calc.formatDistance(42195, 1), '42,2 km');
  assert.equal(calc.formatDuration(2700), '45 min');
  assert.equal(calc.formatDuration(3900), '1 h 05');
  assert.equal(calc.formatClock(3930), '1:05:30');
  assert.equal(calc.formatClock(332), '05:32');
  assert.equal(calc.formatDelta(23), '+0:23');
  assert.equal(calc.formatDelta(-65), '−1:05');
  assert.equal(calc.parseNumber('5,5'), 5.5);
  assert.ok(Number.isNaN(calc.parseNumber('')));
  assert.ok(Number.isNaN(calc.parseNumber('abc')));
  assert.equal(calc.spokenDuration(83), '1 minute 23 secondes');
});

test('calc: avertit pour une allure irréaliste', () => {
  assert.equal(calc.plausibility('run', 11), '');
  assert.match(calc.plausibility('walk', 15), /rapide/);
  assert.match(calc.plausibility('bike', 3), /lente/);
});

/* ---------------- geo ---------------- */
test('geo: distances et caps', () => {
  const d = geo.distance(PARIS, LYON);
  assert.ok(d > 390000 && d < 395000, String(d));
  const p = geo.destination(PARIS, 90, 1000);
  assert.ok(Math.abs(geo.distance(PARIS, p) - 1000) < 0.5);
  assert.ok(Math.abs(geo.bearing(PARIS, p) - 90) < 0.1);
  assert.equal(geo.compassName(44), 'le nord-est');
  assert.equal(geo.compassName(270), "l'ouest");
});

test('geo: supprime les culs-de-sac mais garde la boucle', () => {
  const a = PARIS;
  const b = geo.destination(a, 0, 500);
  const c = geo.destination(b, 90, 500);
  const spur = geo.destination(c, 90, 200);
  const d = geo.destination(c, 180, 500);
  // a → b → c → spur → c → d → a  (aller-retour inutile vers « spur »)
  const path = [a, b, c, spur, c, d, a];
  const cleaned = geo.removeBacktracks(path);
  assert.deepEqual(cleaned, [a, b, c, d, a]);
  // une « queue de sucette » (même rue au départ et à l'arrivée) n'est pas touchée
  const lollipop = [a, b, c, d, b, a];
  assert.deepEqual(geo.removeBacktracks(lollipop), lollipop);
});

test('geo: projection, découpe et rééchantillonnage', () => {
  const line = [PARIS, geo.destination(PARIS, 90, 1000), geo.destination(PARIS, 90, 2000)];
  const cum = geo.cumulative(line);
  const off = geo.destination(geo.destination(PARIS, 90, 1500), 0, 30);
  const near = geo.nearestOnPath(line, cum, off);
  assert.ok(Math.abs(near.along - 1500) < 2, String(near.along));
  assert.ok(Math.abs(near.dist - 30) < 1, String(near.dist));
  const half = geo.slicePath(line, 1250);
  assert.ok(Math.abs(geo.pathLength(half) - 1250) < 0.5);
  const rs = geo.resample(line, 5);
  assert.equal(rs.length, 5);
  assert.ok(Math.abs(rs[2].along - 1000) < 0.5);
  assert.equal(geo.simplify([PARIS, geo.destination(PARIS, 90, 500), geo.destination(PARIS, 90, 1000)], 1).length, 2);
});

test('geo: taux de recouvrement', () => {
  const a = PARIS, b = geo.destination(a, 0, 1000);
  assert.ok(geo.overlapRatio([a, b, a]) > 0.99);
  const c = geo.destination(b, 90, 1000);
  assert.equal(geo.overlapRatio([a, b, c, a]), 0);
});

/* ---------------- routing (serveur simulé) ---------------- */
// Faux OSRM : relie les points en ligne droite avec un détour de 30 %.
function fakeOsrm(log) {
  return (url) => {
    if (log) log.push(url);
    const coordsPart = url.split('/driving/')[1].split('?')[0];
    const pts = coordsPart.split(';').map((s) => s.split(',').map(Number)).map(([lng, lat]) => [lat, lng]);
    const coords = [];
    for (let i = 0; i < pts.length - 1; i++) {
      const a = pts[i], b = pts[i + 1];
      // détour : on passe par un point décalé perpendiculairement
      const mid = geo.destination([(a[0] + b[0]) / 2, (a[1] + b[1]) / 2], (geo.bearing(a, b) + 90) % 360, geo.distance(a, b) * 0.42);
      coords.push(a, mid);
    }
    coords.push(pts[pts.length - 1]);
    const body = { code: 'Ok', routes: [{ geometry: { coordinates: coords.map(([lat, lng]) => [lng, lat]) } }] };
    return Promise.resolve({ ok: true, status: 200, json: () => Promise.resolve(body) });
  };
}

test('routing: une boucle converge vers la distance demandée', async () => {
  const r = await routing.buildLoop({ start: LYON, target: 10000, profile: 'foot', bearing: 45, dir: 1, seed: 1, fetch: fakeOsrm() });
  assert.ok(r.err <= 0.04, 'écart ' + r.err);
  assert.ok(geo.distance(r.coords[0], LYON) < 1);
  assert.ok(geo.distance(r.coords[r.coords.length - 1], LYON) < 1);
});

test('routing: aller-retour symétrique de la bonne longueur', async () => {
  const r = await routing.buildOutAndBack({ start: LYON, target: 8000, profile: 'foot', bearing: 120, seed: 1, fetch: fakeOsrm() });
  assert.ok(Math.abs(r.distance - 8000) < 50, String(r.distance));
  assert.ok(geo.distance(r.coords[r.coords.length - 1], LYON) < 1);
  assert.ok(geo.overlapRatio(r.coords) > 0.95);
});

test('routing: plusieurs propositions dans des directions différentes', async () => {
  const log = [];
  const list = await routing.generate({ start: LYON, target: 6000, profile: 'bike', type: 'loop', count: 3, seed: 3, baseBearing: 0, fetch: fakeOsrm(log) });
  assert.equal(list.length, 3);
  assert.ok(log.every((u) => u.startsWith(routing.ROUTERS.bike)));
  const headings = list.map((r) => r.heading).sort((a, b) => a - b);
  assert.ok(headings[2] - headings[0] > 60);
});

test('routing: message clair quand aucun chemin n’existe', async () => {
  const noRoute = () => Promise.resolve({ ok: false, status: 400, json: () => Promise.resolve({ code: 'NoRoute' }) });
  await assert.rejects(routing.generate({ start: LYON, target: 5000, profile: 'foot', type: 'loop', fetch: noRoute }), /Aucun chemin praticable/);
});

test('routing: dénivelé lissé', () => {
  const samples = [100, 101, 100, 101, 100, 110, 120, 130, 120, 110, 100].map((ele, i) => ({ along: i * 100, ele }));
  const e = routing.summarizeElevation(samples);
  assert.ok(e.gain >= 20 && e.gain <= 30, String(e.gain));
  assert.ok(Math.abs(e.gain - e.loss) <= 4);
});

/* ---------------- tracker ---------------- */
function runAlong(tracker, coords, speedMs, t0, opts) {
  opts = opts || {};
  const cum = geo.cumulative(coords);
  const total = cum[cum.length - 1];
  const events = [];
  let t = t0;
  for (let d = 0; d <= total; d += speedMs * 2) {
    let p = geo.pointAt(coords, cum, d);
    if (opts.offset) p = geo.destination(p, 0, opts.offset);
    events.push(...tracker.addFix({ lat: p[0], lng: p[1], accuracy: 5, time: t }));
    t += 2000;
  }
  return { t, events };
}

test('tracker: distance, tours et écart à l’objectif', () => {
  const route = [PARIS, geo.destination(PARIS, 90, 3000)];
  const tr = new Tracker({ route: { coords: route }, targetSpeedKmh: 10, splitKm: 1 });
  const t0 = 1_000_000;
  tr.start(t0);
  // on court à 12 km/h alors que l'objectif est 10 km/h → en avance
  const { t, events } = runAlong(tr, route, 12 / 3.6, t0);
  const s = tr.stats(t);
  assert.ok(Math.abs(s.distance - 3000) < 15, String(s.distance));
  assert.equal(events.filter((e) => e.type === 'split').length, 2);
  assert.ok(s.delta < 0, 'devrait être en avance');
  assert.ok(s.progress > 0.98);
  assert.equal(s.offRoute, 0);
});

test('tracker: la pause ne compte ni le temps ni la distance', () => {
  const tr = new Tracker({ targetSpeedKmh: 10 });
  tr.start(0);
  tr.addFix({ lat: PARIS[0], lng: PARIS[1], accuracy: 5, time: 0 });
  const p1 = geo.destination(PARIS, 0, 100);
  tr.addFix({ lat: p1[0], lng: p1[1], accuracy: 5, time: 30000 });
  tr.pause(30000);
  const p2 = geo.destination(p1, 0, 500);
  tr.addFix({ lat: p2[0], lng: p2[1], accuracy: 5, time: 90000 });
  tr.resume(90000);
  assert.equal(Math.round(tr.elapsed(90000)), 30);
  const p3 = geo.destination(p2, 0, 100);
  tr.addFix({ lat: p3[0], lng: p3[1], accuracy: 5, time: 120000 });
  tr.addFix({ lat: p3[0] + 0.0009, lng: p3[1], accuracy: 5, time: 150000 });
  assert.ok(Math.abs(tr.distance - 200) < 2, String(tr.distance));
});

test('tracker: ignore les positions imprécises et les sauts GPS', () => {
  const tr = new Tracker({ targetSpeedKmh: 10 });
  tr.start(0);
  tr.addFix({ lat: PARIS[0], lng: PARIS[1], accuracy: 5, time: 0 });
  const jump = geo.destination(PARIS, 0, 2000);
  tr.addFix({ lat: jump[0], lng: jump[1], accuracy: 5, time: 2000 });  // 1000 m/s : aberrant
  const fuzzy = geo.destination(PARIS, 0, 60);
  tr.addFix({ lat: fuzzy[0], lng: fuzzy[1], accuracy: 120, time: 20000 }); // trop imprécis
  assert.equal(tr.distance, 0);
});

test('tracker: détecte la sortie de parcours', () => {
  const route = [PARIS, geo.destination(PARIS, 90, 2000)];
  const tr = new Tracker({ route: { coords: route }, targetSpeedKmh: 10 });
  tr.start(0);
  runAlong(tr, route.slice(), 3, 0, { offset: 120 });
  assert.ok(tr.isOffRoute());
  assert.ok(tr.stats(1e6).offRoute > 100);
});

test('tracker: sauvegarde et reprise', () => {
  const route = [PARIS, geo.destination(PARIS, 90, 2000)];
  const tr = new Tracker({ route: { coords: route }, targetSpeedKmh: 10 });
  tr.start(0);
  runAlong(tr, [PARIS, geo.destination(PARIS, 90, 1200)], 3, 0);
  const copy = Tracker.fromJSON(JSON.parse(JSON.stringify(tr.toJSON())));
  assert.equal(copy.distance, tr.distance);
  assert.equal(copy.splits.length, 1);
  assert.equal(Math.round(copy.stats(800000).remaining), Math.round(tr.stats(800000).remaining));
});

/* ---------------- gpx ---------------- */
test('gpx: parcours et activité', () => {
  const route = gpx.fromRoute('Course <5 km> & co', [PARIS, LYON]);
  assert.match(route, /<name>Course &lt;5 km&gt; &amp; co<\/name>/);
  assert.equal((route.match(/<trkpt /g) || []).length, 2);
  const act = gpx.fromActivity('Course du soir', [{ lat: 48.1, lng: 2.1, t: Date.UTC(2026, 0, 1, 18), ele: 35 }], 'running');
  assert.match(act, /<time>2026-01-01T18:00:00.000Z<\/time><\/trkpt>/);
  assert.match(act, /<type>running<\/type>/);
  assert.match(act, /<metadata><name>Course du soir<\/name><time>/);
  assert.equal(gpx.filename('Vélo 40 km vers l’est'), 'velo-40-km-vers-l-est.gpx');
});
