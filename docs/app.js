'use strict';
/* Titan, version web. Same program, progression and ranks as the iPhone app.
   Everything stays in the browser of the phone (localStorage). */

const DATA = window.TITAN_DATA;
const EX = Object.fromEntries(DATA.exercises.map(e => [e.id, e]));
const MUSCLES = Object.fromEntries(DATA.muscles);
const TPL = ['A', 'B', 'C', 'J'];
const KEY = 'titan.web.v1';
const DAY = 86400000;
const COLORS = ['#3df0ff', '#ffc247', '#40ff9e', '#ff7ad9'];

// ---------------------------------------------------------------- state

function defaultProgram() {
  return Object.fromEntries(DATA.days.map((d, i) => [TPL[i], d.ex.map(({ id, ...e }) => ({ ex: id, ...e }))]));
}

function fresh() {
  return {
    v: 1,
    profile: { name: '', target: 3, minutes: 60, legs: true, female: false, sound: true, voice: false, warmups: true, count: 0 },
    weights: [], sessions: [], records: [], program: defaultProgram(), friends: [], notes: {}, parts: [],
    active: null, yanga: null, installHidden: false,
  };
}

function load() {
  try {
    const s = JSON.parse(localStorage.getItem(KEY));
    if (s && s.v === 1) return { ...fresh(), ...s, profile: { ...fresh().profile, ...s.profile } };
  } catch (e) { /* unreadable: start again */ }
  return fresh();
}

let S = load();
let view = S.active ? 'session' : 'home';
let summary = null;
let tip = '';
let chartEx = null;
const newDraft = friends => ({ friends, tpl: null, minutes: null, parts: [], variant: 0 });
let draft = newDraft([]);

function save() {
  try { localStorage.setItem(KEY, JSON.stringify(S)); }
  catch (e) { toast("Impossible d'enregistrer : la mémoire du navigateur est pleine ou bloquée."); }
}

// ---------------------------------------------------------------- formatting

const esc = v => String(v ?? '').replace(/[&<>"']/g, c => ({ '&': '&amp;', '<': '&lt;', '>': '&gt;', '"': '&quot;', "'": '&#39;' }[c]));
const nf = v => (Math.round(v * 100) / 100).toString().replace('.', ',');
const kg = v => nf(v) + ' kg';
const num = s => { const t = String(s).replace(',', '.').trim(); const v = Number(t); return t === '' || !isFinite(v) || v < 0 ? null : v; };
const uid = () => Date.now().toString(36) + Math.random().toString(36).slice(2, 7);
const clock = sec => {
  const s = Math.max(0, Math.round(sec)), h = Math.floor(s / 3600), m = Math.floor(s / 60) % 60, r = String(s % 60).padStart(2, '0');
  return h ? `${h}:${String(m).padStart(2, '0')}:${r}` : `${m}:${r}`;
};
const dateText = d => new Date(d).toLocaleDateString('fr-FR', { weekday: 'short', day: 'numeric', month: 'short' });
const exName = id => (EX[id] ? EX[id].n : id.replace(/^csv:/, ''));
const UNIT = { barbell: 'barre comprise', total: 'total', perDumbbell: 'par haltère', perArm: 'par bras', perSide: 'par côté',
  stack: 'total machine', plates: 'disques ajoutés', bodyweight: 'lest ajouté', assisted: 'assistance' };

// ---------------------------------------------------------------- strength maths

const oneRM = (w, r) => (r > 0 && w > 0 ? (r === 1 ? w : w * (1 + r / 30)) : 0);
const roundTo = (w, step) => (step > 0 ? Math.round(Math.round(w / step) * step * 100) / 100 : w);
const repMax = (orm, reps) => (reps <= 1 ? orm : orm / (1 + reps / 30));

function history(exId, person) {
  const out = [];
  for (const s of [...S.sessions].sort((a, b) => b.date - a.date)) {
    const entries = person ? (s.crew || []).find(c => c.name === person)?.entries : s.entries;
    const e = entries?.find(x => x.ex === exId);
    if (e && e.sets.length) out.push({ date: s.date, sets: e.sets });
  }
  return out;
}

function currentOneRM(exId, person) {
  let points = person ? [] : S.records.filter(r => r.ex === exId).map(r => [r.date, oneRM(r.w, r.r)]);
  for (const h of history(exId, person)) points.push([h.date, Math.max(...h.sets.map(x => oneRM(x.w, x.r)))]);
  points = points.filter(p => p[1] > 0);
  if (!points.length) return null;
  const recent = points.filter(p => p[0] >= Date.now() - 183 * DAY);
  return Math.max(...(recent.length ? recent : points).map(p => p[1]));
}

const bestEver = exId => Math.max(0, ...S.records.filter(r => r.ex === exId).map(r => oneRM(r.w, r.r)),
  ...history(exId).flatMap(h => h.sets.map(x => oneRM(x.w, x.r))));

/** Double progression: reps first, then the load (same rules as the iPhone app). */
function advice(p, person) {
  const d = EX[p.ex] || { inc: 2.5 };
  const h = history(p.ex, person), last = h[0]?.sets || [], inc = d.inc;
  const same = n => Array(p.sets).fill(n);
  if (!last.length) {
    const orm = currentOneRM(p.ex, person);
    if (orm) {
      const w = roundTo(repMax(orm, p.max + 2), inc);
      return { w, reps: same(p.max), last, text: `Calculé depuis ton record : commence à ${kg(w)} pour ${p.max} reps.` };
    }
    return { w: null, reps: same(p.min), last, text: `Première fois : une charge que tu peux soulever ${p.max} fois proprement, en gardant 1 ou 2 reps en réserve.` };
  }
  const top = Math.max(...last.map(x => x.w));
  const work = last.filter(x => x.w === top);
  const minReps = Math.min(...work.map(x => x.r));
  if (work.length >= p.sets && work.every(x => x.r >= p.max)) {
    if (d.as) {
      const w = Math.max(0, roundTo(top - inc, inc));
      return { w, reps: same(p.min), last, text: `Toutes tes séries à ${p.max} reps : baisse l'assistance à ${kg(w)}.` };
    }
    if (inc <= 0) return { w: top, reps: same(p.max + 2), last, text: `Objectif atteint : vise ${p.max + 2}.` };
    const w = roundTo(top + inc, inc < 1 ? 0.25 : 0.5);
    return { w, reps: same(p.min), last, text: `Toutes tes séries à ${p.max} reps : passe à ${kg(w)} et repars à ${p.min} reps.` };
  }
  if (minReps < p.min) {
    const prev = h[1]?.sets;
    if (prev && top > 0 && Math.max(...prev.map(x => x.w)) === top && Math.min(...prev.filter(x => x.w === top).map(x => x.r)) < p.min) {
      const w = d.as ? roundTo(top + inc, inc) : Math.max(0, roundTo(top * 0.9, inc));
      return { w, reps: same(p.max), last, text: `Deux séances sous ${p.min} reps à ${kg(top)} : redescends à ${kg(w)} pour repartir plus fort.` };
    }
    return { w: top, reps: same(p.min), last, text: `Garde ${kg(top)} et vise au moins ${p.min} reps partout.` };
  }
  const reps = Array.from({ length: p.sets }, (_, i) => {
    const prevReps = i < last.length && last[i].w === top ? last[i].r : minReps;
    return Math.min(p.max, Math.max(p.min, prevReps + 1));
  });
  return { w: top, reps, last, text: `Garde ${kg(top)} et ajoute 1 rep là où tu peux (objectif : ${p.max} partout).` };
}

// ---------------------------------------------------------------- time

function warmupCount(i, list) {
  const d = EX[list[i].ex];
  if (!S.profile.warmups || !d || !d.c) return 0;
  if (list.slice(0, i).some(p => EX[p.ex]?.c && EX[p.ex].m === d.m)) return 0;
  return i === 0 ? 3 : 2;
}

function seconds(list, people) {
  if (!list.length) return 0;
  const n = Math.max(1, people);
  return list.reduce((t, p, i) => {
    const work = 20 + Math.floor((p.min + p.max) / 2) * 3.5;
    const warm = warmupCount(i, list) * Math.max(n * 30 + 50, 80);
    return t + warm + p.sets * Math.max(work + p.rest, n * work) - p.rest + (n - 1) * work;
  }, 0) + (list.length - 1) * 100 + 180;
}

const PRIORITY = new Set(['chest', 'back', 'shoulders', 'biceps', 'triceps']);

/** The higher, the more an exercise must stay. */
function importance(list, i) {
  const d = EX[list[i].ex];
  return (d?.c ? 10 : 0) + (PRIORITY.has(d?.m) ? 4 : 0) + (list.filter(p => EX[p.ex]?.m === d?.m).length === 1 ? 5 : 0) + (list.length - i) * 0.5;
}

/** Index of the exercise to remove first (never the first one). */
function leastImportant(list) {
  let worst = 1;
  for (let i = 2; i < list.length; i++) if (importance(list, i) < importance(list, worst)) worst = i;
  return worst;
}

const standard = d => (d.t ? { ex: d.id, sets: 3, min: 30, max: 60, rest: 45 }
  : { ex: d.id, sets: 3, min: d.c ? 8 : 10, max: d.c ? 10 : 15, rest: d.c ? 120 : 75 });

/** Another exercise for the muscle of the session that has the fewest. */
function extraFor(list) {
  const used = new Set(list.map(p => p.ex)), n = {};
  list.forEach(p => { const m = EX[p.ex]?.m; if (m) n[m] = (n[m] || 0) + 1; });
  for (const m of Object.keys(n).sort((a, b) => (PRIORITY.has(b) ? 1 : 0) - (PRIORITY.has(a) ? 1 : 0) || n[a] - n[b])) {
    const pool = DATA.exercises.filter(e => e.m === m && !used.has(e.id));
    const heavy = list.some(p => EX[p.ex]?.m === m && EX[p.ex].c);
    const pick = pool.find(e => !heavy || !e.c) || pool[0];
    if (pick) return standard(pick);
  }
  return null;
}

/** The session cut or completed to the number of exercises chosen. */
function resized(base, count) {
  const list = base.map(p => ({ ...p }));
  while (list.length > Math.max(1, count)) list.splice(leastImportant(list), 1);
  while (list.length < count) {
    const extra = extraFor(list);
    if (!extra) break;
    list.push(extra);
  }
  return list;
}

/**
 * Fits the session into the time chosen: fewer exercises, then sets, then rests; or more sets.
 * With a number of exercises chosen (count), that number is kept and only sets and rests move.
 */
function fit(base, minutes, people, count = 0) {
  const list = count ? resized(base, count) : base.map(p => ({ ...p }));
  const goal = minutes * 60, total = () => seconds(list, people);
  const removed = count ? base.filter(b => !list.some(p => p.ex === b.ex)).map(b => exName(b.ex)) : [];
  while (!count && total() > goal + 150 && list.length > 2) {
    const worst = leastImportant(list);
    removed.push(exName(list[worst].ex));
    list.splice(worst, 1);
  }
  while (total() > goal + 150) {
    const options = list.filter(p => p.sets > 2);
    if (!options.length) break;
    options.sort((a, b) => (EX[a.ex]?.c ? 1 : 0) - (EX[b.ex]?.c ? 1 : 0) || b.sets - a.sets);
    options[0].sets -= 1;
  }
  for (let again = true; again && total() > goal + 60;) {
    again = false;
    for (const p of list) if (p.rest - 15 >= (EX[p.ex]?.c ? 90 : 45)) { p.rest -= 15; again = true; }
  }
  for (let guard = 0; guard < 20 && total() < goal - 150; guard++) {
    const options = list.filter(p => p.sets < 5).sort((a, b) => a.sets - b.sets || (EX[b.ex]?.c ? 1 : 0) - (EX[a.ex]?.c ? 1 : 0));
    if (!options.length) break;
    options[0].sets += 1;
    if (total() > goal + 150) { options[0].sets -= 1; break; }
  }
  return { list, removed, minutes: Math.round(total() / 60) };
}

// ---------------------------------------------------------------- tailor-made session

const PARTS = { chest: 'Pecs', back: 'Dos', shoulders: 'Épaules', biceps: 'Biceps', triceps: 'Triceps', legs: 'Jambes', glutes: 'Fessiers', abs: 'Abdos' };
/** Order of the exercises in a session: the biggest muscles first, abs last. */
const PART_ORDER = ['legs', 'chest', 'back', 'shoulders', 'glutes', 'biceps', 'triceps', 'abs'];
/* Per part, most important exercise first: [interchangeable choices, sets, min reps, max reps, rest]. Same as the iPhone app. */
const SLOTS = {
  chest: [['bench chestPress dbBench smithBench', 4, 6, 8, 150], ['dbIncline inclineBench inclinePressMachine smithIncline', 3, 8, 10, 120],
    ['cableFly pecDeck lowCableFly dbFly', 3, 12, 15, 75], ['inclinePressMachine smithIncline chestPress declinePressMachine dips', 3, 8, 10, 120],
    ['pecDeck lowCableFly cableFly pushUp', 3, 12, 15, 75]],
  back: [['latPulldown pullUp assistedPullUp', 4, 6, 10, 150], ['rowMachine chestSupportedRow seatedRow tBarRow barbellRow dbRow', 3, 8, 10, 120],
    ['highRow closeGripPulldown seatedRow dbRow', 3, 8, 10, 120], ['straightArmPulldown pulloverMachine singleArmPulldown', 3, 12, 15, 75],
    ['tBarRow barbellRow dbRow invertedRow', 3, 8, 10, 90]],
  shoulders: [['dbShoulderPress shoulderPressMachine ohp smithOHP', 3, 8, 10, 120], ['lateralRaise cableLateral lateralMachine', 4, 12, 15, 60],
    ['reversePecDeck facePull dbRearDelt cableRearDelt', 3, 12, 15, 60], ['shoulderPressMachine ohp smithOHP arnoldPress', 3, 8, 10, 120],
    ['cableLateral lateralMachine frontRaise uprightRow', 3, 12, 15, 60]],
  biceps: [['ezCurl barbellCurl bicepsMachine dbCurl', 3, 8, 10, 90], ['hammerCurl cableCurl dbCurl', 3, 10, 12, 75],
    ['preacherCurl bayesianCurl concentrationCurl bicepsMachine', 3, 10, 12, 75], ['inclineCurl cableCurl dbCurl', 3, 10, 12, 75]],
  triceps: [['tricepsMachine closeGripBench barPushdown', 3, 8, 12, 90], ['overheadCable dbOverhead skullCrusher tricepsExtensionMachine', 3, 10, 12, 75],
    ['ropePushdown barPushdown tricepsExtensionMachine benchDips', 3, 10, 12, 75], ['closeGripBench skullCrusher kickback', 3, 8, 10, 90]],
  legs: [['squat hackSquat legPress smithSquat seatedLegPress gobletSquat', 4, 6, 8, 180], ['rdl dbRdl lyingLegCurl legCurl', 3, 8, 10, 120],
    ['legPress seatedLegPress hackSquat bulgarian lunges', 3, 10, 12, 120], ['legCurl lyingLegCurl', 3, 10, 12, 75],
    ['calfRaise seatedCalf legPressCalf smithCalf', 4, 12, 15, 60], ['legExtension lunges gobletSquat', 3, 12, 15, 75]],
  glutes: [['hipThrust barbellHipThrust trapBarDeadlift', 3, 8, 12, 120], ['bulgarian lunges gluteKickback', 3, 10, 12, 90],
    ['hipAbduction cableKickback gluteKickback', 3, 12, 15, 60], ['gluteKickback cableKickback kettlebellSwing', 3, 12, 15, 60]],
  abs: [['abCrunch cableCrunch declineCrunch crunch', 3, 12, 15, 45], ['kneeRaise hangingLegRaise crunch', 3, 12, 15, 45],
    ['plank sidePlank', 3, 30, 60, 45], ['rotaryTorso woodchop pallofPress russianTwist', 3, 12, 15, 45]],
};

const PART_MUSCLES = { chest: ['chest'], back: ['back'], shoulders: ['shoulders', 'rearDelts'], biceps: ['biceps'],
  triceps: ['triceps'], legs: ['quads', 'hamstrings', 'calves'], glutes: ['glutes'], abs: ['abs', 'obliques'] };

const partList = parts => Object.keys(PARTS).filter(p => parts.includes(p)).map(p => PARTS[p]);
const partsName = parts => (parts.length > 3 ? 'Sur mesure' : partList(parts).join(' · '));

/**
 * Every part gets its main exercise, then the parts take turns until the time is full,
 * or until the number of exercises asked for (count).
 */
function buildParts(parts, minutes, people, variant, count = 0) {
  const order = PART_ORDER.filter(p => parts.includes(p));
  const limit = minutes * 60 + 150, picked = order.map(() => []), used = new Set();
  const rounds = Math.max(0, ...order.map(p => SLOTS[p].length));
  const full = () => count > 0 && picked.flat().length >= count;
  for (let round = 0; round < rounds; round++) {
    order.forEach((part, i) => {
      const slot = SLOTS[part][round];
      if (!slot || full()) return;
      const pool = slot[0].split(' ').filter(id => EX[id]);
      const id = pool.map((_, k) => pool[(variant + k) % pool.length]).find(x => !used.has(x));
      if (!id) return;
      const e = { ex: id, sets: slot[1], min: slot[2], max: slot[3], rest: slot[4] };
      // Automatic: the first exercise of a part is always kept, the others only if there is time.
      if (!count && picked[i].length) {
        const trial = picked.map((list, k) => (k === i ? [...list, e] : list)).flat();
        if (trial.length > 9 || seconds(trial, people) > limit) return;
      }
      used.add(id);
      picked[i].push(e);
    });
    // Every part has its exercise: shorten the sets before anything has to be dropped.
    if (round === 0 && !count) {
      while (seconds(picked.flat(), people) > limit) {
        const longest = picked.map(list => list[0]).filter(e => e && e.sets > 2).sort((a, b) => b.sets - a.sets)[0];
        if (!longest) break;
        longest.sets -= 1;
      }
    }
  }
  // More exercises asked for than the lists above hold: take others for the same muscles.
  for (let added = count > 0; added && !full();) {
    added = false;
    order.forEach((part, i) => {
      const d = !full() && DATA.exercises.find(e => PART_MUSCLES[part].includes(e.m) && !used.has(e.id));
      if (!d) return;
      used.add(d.id);
      picked[i].push(standard(d));
      added = true;
    });
  }
  return picked.flat();
}

/** The session being prepared: from the muscles picked, else from the program. */
function planned() {
  const minutes = draft.minutes || S.profile.minutes, people = draft.friends.length + 1;
  const custom = draft.parts.length > 0, tpl = custom ? null : draft.tpl || nextTpl();
  const count = S.profile.count || 0;
  const base = custom ? buildParts(draft.parts, minutes, people, draft.variant, count) : S.program[tpl];
  const plan = fit(base, minutes, people, count);
  const notes = [];
  if (custom) {
    const missing = draft.parts.filter(part => !plan.list.some(p => PART_MUSCLES[part].includes(EX[p.ex]?.m)));
    if (missing.length) notes.push(`Pas de place pour : ${partList(missing).join(', ')}.`);
  }
  if (plan.removed.length) notes.push(`Retiré pour ${count ? `faire ${count} exercices` : 'tenir le temps'} : ${plan.removed.join(', ')}.`);
  if (count) {
    const n = plan.list.length;
    if (n < count) notes.push(`Seulement ${n} exercices possibles avec ces muscles.`);
    if (plan.minutes > minutes + 5) notes.push(`Avec ${n} exercices, prévois environ ${plan.minutes} min.`);
    else if (plan.minutes < minutes - 5) notes.push(`Avec ${n} exercices, la séance dure environ ${plan.minutes} min.`);
  }
  return {
    tpl, minutes, custom, count, plan, notes,
    name: custom ? partsName(draft.parts) : dayInfo(tpl).name,
    opt: custom ? false : dayInfo(tpl).opt,
  };
}

// ---------------------------------------------------------------- weeks

function weekStart(d = Date.now()) {
  const x = new Date(d);
  x.setHours(0, 0, 0, 0);
  x.setDate(x.getDate() - ((x.getDay() + 6) % 7));
  return x.getTime();
}

const addDays = (t, n) => { const d = new Date(t); d.setDate(d.getDate() + n); return d.getTime(); };
const inWeek = (start) => S.sessions.filter(s => s.date >= start && s.date < addDays(start, 7));
const mainCount = start => inWeek(start).filter(s => !s.opt).length;

function streak() {
  let w = weekStart();
  if (mainCount(w) < S.profile.target) w = addDays(w, -7);
  let n = 0;
  while (n < 520 && mainCount(w) >= S.profile.target) { n++; w = addDays(w, -7); }
  return n;
}

function weeksText() {
  const n = streak();
  return n ? `${n} semaine${n > 1 ? 's' : ''} complète${n > 1 ? 's' : ''} d'affilée` : 'Pas encore de semaine complète';
}

function nextTpl() {
  const last = S.sessions.filter(s => !s.opt && ['A', 'B', 'C'].includes(s.tpl)).sort((a, b) => b.date - a.date)[0];
  return last ? ['B', 'C', 'A'][['A', 'B', 'C'].indexOf(last.tpl)] : 'A';
}

const dayInfo = t => DATA.days[TPL.indexOf(t)] || { name: 'Séance libre', sub: '', opt: false };
const volume = entries => entries.reduce((t, e) => t + e.sets.reduce((a, x) => a + x.w * x.r, 0), 0);
const bodyWeight = () => [...S.weights].sort((a, b) => b.d - a.d)[0]?.kg || null;

// ---------------------------------------------------------------- strength rank

const TIERS = [['Bronze', 'Débutant', '#d98c4d'], ['Argent', 'Novice', '#ccd9e6'], ['Or', 'Intermédiaire', '#ffc247'],
  ['Platine', 'Confirmé', '#3df0ff'], ['Diamant', 'Avancé', '#99b3ff'], ['Titan', 'Élite', '#ff453b']];
const ROMAN = ['I', 'II', 'III', 'IV', 'V', 'VI'];
const AREAS = [
  { label: 'Pecs', t: [0.75, 1.0, 1.25, 1.5, 1.8], lifts: [['bench', 1], ['chestPress', 1.05], ['dbIncline', 0.33], ['dbBench', 0.38], ['inclineBench', 0.82], ['smithBench', 1.05], ['smithIncline', 0.85], ['inclinePressMachine', 0.85], ['dips', 1.3], ['assistedDip', 1.3]] },
  { label: 'Dos', t: [0.75, 0.95, 1.15, 1.35, 1.6], lifts: [['latPulldown', 1], ['pullUp', 1.2], ['assistedPullUp', 1.2], ['rowMachine', 0.95], ['seatedRow', 1], ['closeGripPulldown', 1], ['highRow', 1], ['barbellRow', 0.9], ['tBarRow', 0.85], ['chestSupportedRow', 0.4], ['dbRow', 0.5]] },
  { label: 'Épaules', t: [0.5, 0.65, 0.8, 1.0, 1.2], lifts: [['ohp', 1], ['shoulderPressMachine', 1.15], ['dbShoulderPress', 0.4], ['smithOHP', 1.1], ['arnoldPress', 0.35]] },
  { label: 'Biceps', t: [0.35, 0.5, 0.6, 0.75, 0.9], lifts: [['ezCurl', 1], ['barbellCurl', 1], ['bicepsMachine', 1], ['dbCurl', 0.45], ['hammerCurl', 0.5], ['inclineCurl', 0.38], ['preacherCurl', 0.85], ['cableCurl', 0.9], ['bayesianCurl', 0.4], ['concentrationCurl', 0.4]] },
  { label: 'Triceps', t: [0.65, 0.85, 1.05, 1.3, 1.5], lifts: [['tricepsMachine', 1.3], ['closeGripBench', 1], ['barPushdown', 0.6], ['ropePushdown', 0.5], ['overheadCable', 0.4], ['tricepsExtensionMachine', 0.6], ['skullCrusher', 0.4], ['dbOverhead', 0.35]] },
  { label: 'Jambes', legs: true, t: [1.0, 1.25, 1.55, 1.9, 2.3], lifts: [['squat', 1], ['legPress', 1.8], ['seatedLegPress', 1.4], ['hackSquat', 1.1], ['smithSquat', 1], ['rdl', 0.85], ['deadlift', 1.2]] },
];
const BW_ADDED = new Set(['pullUp', 'dips']);

const realLoad = (w, id, bw) => (EX[id].as ? Math.max(0, bw - w) : BW_ADDED.has(id) ? bw + w : w);

function scoreFor(ratio, t) {
  if (ratio <= 0) return 0;
  if (ratio < t[0]) return ratio / t[0];
  for (let i = 0; i < t.length - 1; i++) if (ratio < t[i + 1]) return i + 1 + (ratio - t[i]) / (t[i + 1] - t[i]);
  return t.length;
}

const tierOf = score => Math.max(0, Math.min(5, Math.floor(score)));

function computeRank(sessions, records) {
  const bw = bodyWeight();
  const areas = AREAS.map(a => {
    const t = a.t.map(v => v * (S.profile.female ? (a.legs ? 0.75 : 0.6) : 1));
    let best = null;
    if (bw) for (const [id, factor] of a.lifts) {
      const sets = records.filter(r => r.ex === id).map(r => [r.date, r.w, r.r]);
      for (const s of sessions) for (const e of s.entries) if (e.ex === id) for (const x of e.sets) sets.push([s.date, x.w, x.r]);
      let points = sets.filter(p => p[2] > 0).map(p => [p[0], oneRM(realLoad(p[1], id, bw), Math.min(p[2], 12))]).filter(p => p[1] > 0);
      if (!points.length) continue;
      const recent = points.filter(p => p[0] >= Date.now() - 183 * DAY);
      if (recent.length) points = recent;
      const orm = Math.max(...points.map(p => p[1]));
      const score = scoreFor(orm / factor / bw, t);
      if (!best || score > best.score) best = { score, id, orm, factor };
    }
    if (!best) return { ...a, score: null };
    const tier = tierOf(best.score);
    return { ...a, ...best, tier, next: tier < 5 ? t[tier] * bw * best.factor : null };
  });
  const measured = areas.filter(a => a.score !== null);
  const score = measured.length ? measured.reduce((t, a) => t + a.score, 0) / measured.length : null;
  return { areas, measured: measured.length, score, tier: score === null ? null : tierOf(score), provisional: measured.length < 3 };
}

const progressOf = score => (score >= 5 ? 1 : score - Math.floor(score));
const unitSuffix = d => ({ barbell: ' barre comprise', perDumbbell: ' par haltère', perArm: ' par bras', perSide: ' par côté', plates: ' de disques' }[d.lm] || '');

function goalText(orm, id, bw) {
  const d = EX[id], eight = repMax(orm, 8), step = Math.max(d.inc, 0.5), up = w => Math.ceil(w / step - 0.001) * step;
  if (d.as) {
    const help = Math.floor((bw - eight) / step + 0.001) * step;
    return help > 0 ? `8 reps avec seulement ${kg(help)} d'assistance` : '8 reps sans assistance';
  }
  if (BW_ADDED.has(id)) {
    const reps = Math.ceil(30 * (orm / bw - 1) - 0.001);
    return reps <= 12 ? `${Math.max(1, reps)} reps au poids du corps` : `8 reps avec ${kg(Math.max(step, up(eight - bw)))} de lest`;
  }
  return `8 reps à ${kg(up(eight))}${unitSuffix(d)}`;
}

function maxText(orm, id, bw) {
  if (EX[id].as) return bw - orm > 0 ? `${kg(Math.round(bw - orm))} d'assistance` : 'sans assistance';
  if (BW_ADDED.has(id)) return orm - bw >= 0.5 ? `+${kg(Math.round(orm - bw))} de lest` : 'au poids du corps';
  return `${kg(Math.round(orm))}${unitSuffix(EX[id])}`;
}

const shield = (tier, size) => `<span class="shield" style="width:${size}px;height:${size}px">
  <svg viewBox="0 0 24 24" aria-hidden="true"><path fill="${tier === null || tier === undefined ? 'rgba(255,255,255,.15)' : TIERS[tier][2]}" d="M12 1 3 4.5v6.3c0 5.6 3.8 10.6 9 12.2 5.2-1.6 9-6.6 9-12.2V4.5z"/></svg>
  <b style="font-size:${Math.round(size * 0.3)}px;${tier === null || tier === undefined ? 'color:#fff' : ''}">${tier === null || tier === undefined ? '?' : ROMAN[tier]}</b></span>`;

// ---------------------------------------------------------------- sound, voice, screen

let audio = null;
let wake = null;

function unlockAudio() {
  try {
    const A = window.AudioContext || window.webkitAudioContext;
    if (!audio && A) audio = new A();
    if (audio && audio.state !== 'running') audio.resume();
  } catch (e) { audio = null; }
}

function beep() {
  if (!S.profile.sound || !audio) return;
  [0, 0.25, 0.5].forEach((at, i) => {
    const o = audio.createOscillator(), g = audio.createGain(), t = audio.currentTime + at;
    o.frequency.value = i === 2 ? 1320 : 880;
    g.gain.setValueAtTime(0.0001, t);
    g.gain.exponentialRampToValueAtTime(0.6, t + 0.02);
    g.gain.exponentialRampToValueAtTime(0.0001, t + 0.2);
    o.connect(g).connect(audio.destination);
    o.start(t);
    o.stop(t + 0.22);
  });
}

function say(text) {
  if (!S.profile.voice || !window.speechSynthesis) return;
  const u = new SpeechSynthesisUtterance(text);
  u.lang = 'fr-FR';
  speechSynthesis.speak(u);
}

async function keepAwake() {
  try {
    if (S.active && !wake && navigator.wakeLock && document.visibilityState === 'visible') {
      wake = await navigator.wakeLock.request('screen');
      wake.addEventListener('release', () => { wake = null; });
    } else if (!S.active && wake) {
      await wake.release();
      wake = null;
    }
  } catch (e) { wake = null; }
}

function toast(text) {
  document.querySelector('.toast')?.remove();
  const t = document.createElement('div');
  t.className = 'toast';
  t.setAttribute('role', 'status');
  t.textContent = text;
  document.body.append(t);
  setTimeout(() => t.remove(), 4000);
}

// ---------------------------------------------------------------- workout

function makeLane(p, person, warmups) {
  const d = EX[p.ex] || {}, a = advice(p, person.me ? null : person.name);
  const sets = a.reps.map((r, i) => ({ w: a.w, r, target: r, done: false, warm: false, lastW: a.last[i]?.w ?? null, lastR: a.last[i]?.r ?? null }));
  if (warmups && a.w >= 20) {
    const ramp = [[0.5, 8], [0.7, 4], [0.85, 2]].slice(-warmups);
    const warm = ramp.map(([pct, r]) => {
      let w = roundTo(a.w * pct, Math.max(d.inc || 2.5, 2.5));
      if (d.bar) w = Math.max(20, w);
      return { w, r, target: r, done: false, warm: true, lastW: null, lastR: null };
    }).filter(x => x.w < a.w);
    sets.unshift(...warm);
  }
  return { p: person.id, advice: a.text, sets };
}

function makeExercise(p, people, warmups) {
  return { uid: uid(), ex: p.ex, sets: p.sets, min: p.min, max: p.max, rest: p.rest, lanes: people.map(q => makeLane(p, q, warmups)) };
}

function startWorkout() {
  unlockAudio();
  const { tpl, name, opt, plan } = planned();
  const people = [{ id: 'me', name: S.profile.name || 'Moi', me: true, c: 0 },
    ...draft.friends.map((name, i) => ({ id: 'f' + i, name, me: false, c: (i % 3) + 1 }))];
  S.active = {
    tpl, name, opt, start: Date.now(), people, rests: {}, focus: null,
    ex: plan.list.map((p, i) => makeExercise(p, people, warmupCount(i, plan.list))),
  };
  tip = '';
  save();
  keepAwake();
  go('session');
}

const person = id => S.active.people.find(q => q.id === id);
const exDone = e => e.lanes.every(l => l.sets.every(s => s.done));

/** Next set of one person: the exercise in progress first, then the order of the session. */
function nextSet(pid) {
  const a = S.active;
  const list = [...a.ex].sort((x, y) => (y.uid === a.focus) - (x.uid === a.focus));
  for (const e of list) {
    const lane = e.lanes.find(l => l.p === pid);
    const i = lane ? lane.sets.findIndex(s => !s.done) : -1;
    if (i >= 0) return { e, lane, i, set: lane.sets[i] };
  }
  return null;
}

/** "Série 3/4" or "Échauffement". */
function setNumber(n) {
  if (n.set.warm) return 'Échauffement';
  const work = n.lane.sets.filter(s => !s.warm);
  return `Série ${work.indexOf(n.set) + 1}/${work.length}`;
}

const setText = n => `${exName(n.e.ex)} : ${n.set.w === null ? 'charge à choisir' : kg(n.set.w)} × ${n.set.r}${n.set.warm ? ' (échauffement)' : ''}`;

function toggleSet(euid, pid, i) {
  const a = S.active, e = a.ex.find(x => x.uid === euid), lane = e.lanes.find(l => l.p === pid), s = lane.sets[i];
  unlockAudio();
  a.focus = euid;
  if (s.done) { s.done = false; save(); render(); return; }
  const d = EX[e.ex] || {};
  if (s.w === null) {
    if (d.lm === 'bodyweight' || d.t) s.w = 0;
    else {
      toast('Écris d\'abord le poids de cette série.');
      document.getElementById(`w-${euid}-${pid}-${i}`)?.focus();
      return;
    }
  }
  if (!(s.r > 0)) s.r = s.target;
  s.done = true;
  adjust(e, lane, i);
  if (a.ex.some(x => !exDone(x)) && nextSet(pid)) {
    const rest = s.warm ? 50 : e.rest;
    a.rests[pid] = { start: Date.now(), end: Date.now() + rest * 1000, said: false };
    say(`${a.people.length > 1 ? person(pid).name + ', ' : ''}repos, ${rest} secondes.`);
  } else {
    delete a.rests[pid];
    if (!nextSet(pid)) say('Dernière série validée.');
  }
  save();
  render();
}

/** A set much too hard makes the next ones lighter, much too easy heavier. */
function adjust(e, lane, i) {
  const s = lane.sets[i], d = EX[e.ex] || {};
  if (s.warm || !(s.w > 0) || d.t) return;
  const inc = Math.max(0.5, d.inc || 2.5);
  const next = lane.sets.filter((x, k) => k > i && !x.done && !x.warm && x.w === s.w);
  if (!next.length) return;
  const target = Math.max(s.target, e.min);
  let w = null, text = '';
  if (s.r <= target - 3 || s.r < e.min - 1) {
    w = d.as ? s.w + inc : Math.max(0, Math.min(s.w - inc, roundTo(s.w * 0.92, inc)));
    text = `Série dure (${s.r} reps) : ${kg(w)} pour la suite.`;
  } else if (s.r >= Math.max(target, e.max) + 3) {
    w = d.as ? Math.max(0, s.w - inc) : s.w + inc;
    text = `Trop facile (${s.r} reps) : ${kg(w)} pour la suite.`;
  }
  if (w === null) return;
  next.forEach(x => { x.w = w; });
  tip = `${exName(e.ex)} · ${text}`;
}

/** Typing a value updates the set and the following ones that had the same weight (no redraw, to keep the keyboard). */
function setValue(euid, pid, i, field, text) {
  const e = S.active.ex.find(x => x.uid === euid), lane = e.lanes.find(l => l.p === pid), s = lane.sets[i];
  const v = num(text);
  if (field === 'w') {
    const old = s.w;
    s.w = v;
    lane.sets.forEach((x, k) => {
      if (k > i && !x.done && x.warm === s.warm && x.w === old) {
        x.w = v;
        const input = document.getElementById(`w-${euid}-${pid}-${k}`);
        if (input) input.value = v === null ? '' : nf(v);
      }
    });
  } else s.r = v === null ? 0 : Math.round(v);
  S.active.focus = euid;
  save();
}

function finishWorkout() {
  const a = S.active;
  const logged = pid => a.ex.map(e => {
    const sets = (e.lanes.find(l => l.p === pid)?.sets || []).filter(s => s.done && !s.warm && s.r > 0).map(s => ({ w: s.w || 0, r: s.r }));
    return sets.length ? { ex: e.ex, name: exName(e.ex), sets } : null;
  }).filter(Boolean);
  const entries = logged('me');
  if (!entries.length) {
    if (confirm('Aucune de tes séries n\'est validée. Abandonner la séance ?')) cancelWorkout(false);
    return;
  }
  const open = a.ex.some(e => !exDone(e));
  if (open && !confirm('Il reste des séries. Terminer quand même ?')) return;

  const before = computeRank(S.sessions, S.records);
  const prs = [];
  for (const e of entries) {
    const old = bestEver(e.ex);
    const best = [...e.sets].sort((x, y) => oneRM(y.w, y.r) - oneRM(x.w, x.r))[0];
    if (old > 0 && oneRM(best.w, best.r) > old + 0.01) {
      prs.push({ name: e.name, w: best.w, r: best.r });
      S.records.push({ id: uid(), ex: e.ex, w: best.w, r: best.r, date: Date.now(), src: 'séance' });
    }
  }
  const crew = a.people.filter(q => !q.me).map(q => ({ name: q.name, entries: logged(q.id) })).filter(c => c.entries.length);
  const session = { id: uid(), date: a.start, end: Date.now(), tpl: a.tpl, name: a.name, opt: a.opt, entries, crew };
  S.sessions.push(session);
  S.active = null;
  draft = newDraft(draft.friends);
  save();

  const now = computeRank(S.sessions, S.records);
  const ups = [];
  if (now.tier !== null && before.tier !== null && !before.provisional && now.tier > before.tier) ups.push(['Rang général', now.tier]);
  now.areas.forEach((x, i) => {
    const old = before.areas[i];
    if (x.score !== null && (old.score === null || x.tier > old.tier)) ups.push([x.label, x.tier]);
  });
  const scores = [{ name: S.profile.name || 'Moi', entries }, ...crew].map(c => ({
    name: c.name, volume: volume(c.entries), sets: c.entries.reduce((t, e) => t + e.sets.length, 0),
  })).sort((x, y) => y.volume - x.volume);
  summary = { session, prs, ups, scores };
  keepAwake();
  go('summary');
}

function cancelWorkout(ask = true) {
  if (ask && !confirm('Abandonner la séance ? Rien ne sera enregistré.')) return;
  S.active = null;
  save();
  keepAwake();
  go('home');
}

// ---------------------------------------------------------------- views

const $view = document.getElementById('view');

function go(v) {
  view = v;
  closeSheet();
  render();
  window.scrollTo(0, 0);
}

function render() {
  const y = window.scrollY;
  const pages = { home, prepare, session, summary: summaryView, progress, rank, settings };
  if (view === 'session' && !S.active) view = 'prepare';
  $view.innerHTML = (pages[view] || home)();
  window.scrollTo(0, y);
  const tabs = [['home', '⌂', 'Accueil'], ['session', '🏋️', 'Séance'], ['progress', '📈', 'Progrès'], ['rank', '🛡', 'Rang'], ['settings', '⚙', 'Réglages']];
  const current = view === 'prepare' || view === 'summary' ? 'session' : view;
  document.getElementById('tabs').innerHTML = tabs.map(([id, ico, label]) =>
    `<button data-act="tab" data-id="${id}" class="${current === id ? 'on' : ''}"${current === id ? ' aria-current="page"' : ''}><span class="ico" aria-hidden="true">${ico}</span>${label}</button>`).join('');
  renderRest();
}

const standalone = () => window.matchMedia('(display-mode: standalone)').matches || navigator.standalone === true;

function yangaCard() {
  if (!S.yanga) return '<button data-act="yanga">🥤 J\'ai pris ma Yanga (rappel dans 20 min)</button>';
  const left = (S.yanga.end - Date.now()) / 1000;
  return `<div class="card gold-card"><div class="row between"><div><div class="label gold">Yanga</div>
    <div class="num" style="font-size:28px" id="yanga-time">${left > 0 ? clock(left) : 'Va en rechercher !'}</div></div>
    <button data-act="yanga-stop">${left > 0 ? 'Annuler' : 'OK'}</button></div></div>`;
}

function home() {
  const w = weekStart(), done = mainCount(w), tpl = nextTpl(), info = dayInfo(tpl);
  const rank = computeRank(S.sessions, S.records);
  const today = (new Date().getDay() + 6) % 7;
  const days = ['L', 'M', 'M', 'J', 'V', 'S', 'D'].map((letter, i) => {
    const from = addDays(w, i);
    const on = S.sessions.some(s => s.date >= from && s.date < addDays(w, i + 1));
    return `<div><i class="${on ? 'on' : ''} ${i === today ? 'today' : ''}"></i>${letter}</div>`;
  }).join('');
  const lastPR = [...S.records].sort((a, b) => b.date - a.date)[0];
  const install = !standalone() && !S.installHidden ? `<div class="card banner">
      <div class="label gold">À faire en premier</div>
      <p>Pour l'avoir comme une appli : dans <b>Safari</b>, touche <b>Partager</b> (le carré avec la flèche), puis <b>« Sur l'écran d'accueil »</b>. Ouvre ensuite Titan avec la nouvelle icône.</p>
      <p class="muted small">Fais-le avant d'enregistrer des séances : Safari et l'icône ne partagent pas leurs données.</p>
      <button data-act="hide-install">Compris</button></div>` : '';
  return `<div><p class="muted">${esc(new Date().toLocaleDateString('fr-FR', { weekday: 'long', day: 'numeric', month: 'long' }))}</p>
      <h1>${S.profile.name ? 'Salut, ' + esc(S.profile.name) : 'TITAN'}</h1></div>
    ${install}
    <div class="card">
      <div class="row between"><div class="label">Cette semaine</div><div class="num">${done}/${S.profile.target}</div></div>
      <div class="week">${days}</div>
      <p class="muted small">${weeksText()}</p>
    </div>
    ${S.active ? `<div class="card done"><div class="label green">Séance en cours</div><h3>${esc(S.active.name)}</h3>
        <button class="success big" data-act="tab" data-id="session">Reprendre la séance</button></div>`
      : `<div class="card"><div class="label">Prochaine séance</div><h3>${esc(info.name)}</h3><p class="muted">${esc(info.sub)}</p>
        <p class="muted small">${S.program[tpl].slice(0, 4).map(p => esc(exName(p.ex))).join(' · ')} …</p>
        <button class="primary big" data-act="prepare" data-id="${tpl}">Préparer la séance</button>
        <button class="big choose" data-act="custom">🎯 Choisir mes muscles</button></div>`}
    <button class="card" style="flex-direction:row;align-items:center;justify-content:flex-start;text-align:left;width:100%" data-act="tab" data-id="rank">
      ${shield(rank.tier, 48)}
      <span class="grow"><span class="label" style="display:block">Rang de force${rank.tier !== null ? ' · ' + TIERS[rank.tier][0] : ''}</span>
      <span class="muted small" style="font-weight:500">${rank.tier !== null ? `${TIERS[rank.tier][1]} · ${rank.measured}/6 muscles classés${rank.provisional ? ' (provisoire)' : ''}`
        : bodyWeight() ? 'Valide des séries pour obtenir ton rang.' : 'Ajoute ton poids de corps pour le découvrir.'}</span></span>
    </button>
    ${yangaCard()}
    ${lastPR ? `<div class="card gold-card"><div class="label gold">Dernier record</div><div class="row between"><span>${esc(exName(lastPR.ex))}</span><b class="num">${kg(lastPR.w)} × ${lastPR.r}</b></div></div>` : ''}`;
}

function prepare() {
  if (S.active) return session();
  const { tpl, minutes, custom, count, name, plan, notes } = planned();
  const end = new Date(Date.now() + plan.minutes * 60000).toLocaleTimeString('fr-FR', { hour: '2-digit', minute: '2-digit' });
  const chips = (list, on, act) => `<div class="row wrap">${list.map(([v, label]) =>
    `<button class="chip ${v === on ? 'on' : ''}" data-act="${act}" data-id="${esc(v)}">${esc(label)}</button>`).join('')}</div>`;
  const known = [...new Set([...S.friends, ...draft.friends])];
  return `<h1>Préparer</h1>
    <h2>Muscles à travailler</h2>
    <p class="muted small">Touche les muscles : Titan choisit les exercices.</p>
    <div class="parts">${Object.entries(PARTS).map(([id, label]) =>
      `<button class="chip ${draft.parts.includes(id) ? 'on' : ''}" data-act="part" data-id="${id}" aria-pressed="${draft.parts.includes(id)}">${label}</button>`).join('')}</div>
    <h2>Ou une séance du programme</h2>${chips(TPL.filter(t => S.profile.legs || t !== 'J').map(t => [t, dayInfo(t).name]), tpl, 'pick-tpl')}
    ${custom ? '' : `<p class="muted">${esc(dayInfo(tpl).sub)}</p>`}
    <h2>Temps disponible</h2>${chips([30, 45, 60, 75, 90, 120].map(m => [String(m), m + ' min']), String(minutes), 'pick-min')}
    <h2>Nombre d'exercices</h2>${chips([0, 3, 4, 5, 6, 7, 8, 9, 10, 12].map(n => [String(n), n ? String(n) : 'Auto']), String(count), 'pick-count')}
    <p class="muted small">${count ? "Les séries et les repos s'ajustent à ta durée." : 'Auto : Titan choisit selon ta durée.'}</p>
    <h2>Avec des amis (sur ton téléphone)</h2>
    <div class="row wrap">${known.map(n => `<button class="chip ${draft.friends.includes(n) ? 'on' : ''}" data-act="friend" data-id="${esc(n)}">${esc(n)}</button>`).join('')}
      <button class="chip" data-act="add-friend">+ Ami</button></div>
    <h2>${custom ? 'Ta séance · ' + esc(name) : esc(name)}</h2>
    ${custom ? '<button data-act="variant">↻ Autre proposition d\'exercices</button>' : ''}
    <div class="card">
      <div class="row between"><div class="label">${plan.list.length} exercices</div><div class="muted small">≈ ${plan.minutes} min · fini vers ${end}</div></div>
      ${plan.list.map(p => `<div class="row between"><span class="grow">${esc(exName(p.ex))}</span><span class="muted num">${p.sets} × ${p.min}-${p.max}</span></div>`).join('')}
      ${notes.map(n => `<p class="muted small">${esc(n)}</p>`).join('')}
    </div>
    <button class="primary big" data-act="start">Commencer la séance</button>`;
}

function exerciseCard(e) {
  const a = S.active, d = EX[e.ex] || { lm: 'total', cue: '' }, group = a.people.length > 1;
  const note = S.notes[e.ex];
  return `<div class="card ${exDone(e) ? 'done' : ''}">
    <div class="row between"><div class="grow"><h3>${esc(exName(e.ex))}</h3>
      ${d.fr ? `<p class="cyan small">${esc(d.fr)}</p>` : ''}
      <p class="muted small">${e.sets} × ${e.min}-${e.max} ${d.t ? 's' : 'reps'} · repos ${clock(e.rest)} · poids ${UNIT[d.lm] || ''}</p></div>
      ${exDone(e) ? '<span class="green" style="font-size:24px" aria-label="Exercice terminé">✓</span>' : ''}</div>
    ${note ? `<p class="green small">⚙ ${esc(note)}</p>` : ''}
    ${e.lanes.map(l => {
      const q = person(l.p);
      let n = 0;
      return `${group ? `<div class="person" style="color:${COLORS[q.c]}"><span class="dot" style="background:${COLORS[q.c]}"></span>${esc(q.name)}</div>` : ''}
        <p class="small muted">${esc(l.advice)}</p>
        <div class="set"><span></span><span class="set-head">kg</span><span class="set-head">${d.t ? 'secondes' : 'reps'}</span><span></span></div>
        ${l.sets.map((s, i) => `<div class="set ${s.done ? 'done' : ''}">
          <span class="idx">${s.warm ? 'É' : ++n}</span>
          <input id="w-${e.uid}-${l.p}-${i}" inputmode="decimal" autocomplete="off" aria-label="Poids, série ${i + 1}" data-f="w" data-e="${e.uid}" data-p="${l.p}" data-i="${i}" value="${s.w === null ? '' : nf(s.w)}" placeholder="kg">
          <input inputmode="numeric" autocomplete="off" aria-label="Répétitions, série ${i + 1}" data-f="r" data-e="${e.uid}" data-p="${l.p}" data-i="${i}" value="${s.r || ''}">
          <button class="check" data-act="set" data-e="${e.uid}" data-p="${l.p}" data-i="${i}" aria-label="${s.done ? 'Décocher' : 'Valider'} la série ${i + 1}" aria-pressed="${s.done}">✓</button>
        </div>${s.lastW !== null && !s.done ? `<p class="muted" style="font-size:12px;margin:-4px 0 0 38px">Dernière fois : ${kg(s.lastW)} × ${s.lastR}</p>` : ''}`).join('')}
        <div class="row"><button class="chip" data-act="add-set" data-e="${e.uid}" data-p="${l.p}">+ série</button>
          <button class="chip" data-act="del-set" data-e="${e.uid}" data-p="${l.p}">− série</button></div>`;
    }).join('')}
    <div class="row wrap" style="border-top:1px solid var(--line);padding-top:10px">
      <button class="chip" data-act="cue" data-e="${e.uid}">Conseil</button>
      <button class="chip" data-act="swap" data-e="${e.uid}">Remplacer</button>
      <button class="chip danger" data-act="del-ex" data-e="${e.uid}">Supprimer</button>
    </div></div>`;
}

function session() {
  const a = S.active;
  if (!a) return prepare();
  const sets = a.ex.flatMap(e => e.lanes.flatMap(l => l.sets));
  return `<div class="row between"><div><h1 style="font-size:24px">${esc(a.name)}</h1>
      <p class="muted num"><span id="elapsed">${clock((Date.now() - a.start) / 1000)}</span> · ${sets.filter(s => s.done).length}/${sets.length} séries</p></div>
      <button class="success" data-act="finish">Terminer</button></div>
    ${tip ? `<div class="card gold-card"><p class="gold">${esc(tip)}</p></div>` : ''}
    ${a.ex.map(exerciseCard).join('')}
    <button data-act="add-ex">+ Ajouter un exercice</button>
    ${yangaCard()}
    <button class="big success" data-act="finish">Terminer et enregistrer</button>
    <button class="ghost" data-act="cancel">Abandonner la séance</button>`;
}

/** One chrono per person, with the next set and a button to validate it directly. */
function renderRest() {
  const bar = document.getElementById('restbar'), a = S.active;
  const list = a && view === 'session' ? a.people.filter(q => a.rests[q.id]) : [];
  bar.innerHTML = list.map(q => {
    const r = a.rests[q.id], left = (r.end - Date.now()) / 1000, n = nextSet(q.id);
    return `<div class="rest ${left <= 0 ? 'over' : ''}" data-rest="${q.id}">
      <div class="row"><div class="num time">${left > 0 ? clock(left) : 'GO'}</div>
        <div class="grow"><b style="color:${a.people.length > 1 ? COLORS[q.c] : '#fff'}">${esc(a.people.length > 1 ? q.name : left > 0 ? 'Repos' : 'C\'est reparti !')}</b>
          <div class="small">${n ? `${setNumber(n)} · ${esc(setText(n))}` : 'Terminé'}</div></div></div>
      <div class="row">${n ? `<button class="validate" data-act="set" data-e="${n.e.uid}" data-p="${q.id}" data-i="${n.i}">✓ Valider la série</button>` : ''}
        <button data-act="rest-add" data-p="${q.id}">+30 s</button>
        <button data-act="rest-skip" data-p="${q.id}">${left > 0 ? 'Passer' : 'Fermer'}</button></div></div>`;
  }).join('');
  document.body.classList.toggle('resting', list.length > 0);
  document.body.style.setProperty('--restbar', bar.offsetHeight + 'px');
}

function summaryView() {
  if (!summary) return home();
  const { session: s, prs, ups, scores } = summary;
  return `<h1>Séance enregistrée ✓</h1><p class="muted">${esc(s.name)}</p>
    <div class="tiles"><div class="tile"><span class="num">${clock((s.end - s.date) / 1000)}</span><span class="cap">Durée</span></div>
      <div class="tile"><span class="num">${s.entries.reduce((t, e) => t + e.sets.length, 0)}</span><span class="cap">Séries</span></div>
      <div class="tile"><span class="num">${Math.round(volume(s.entries))}</span><span class="cap">kg soulevés</span></div></div>
    ${ups.length ? `<div class="card gold-card"><div class="label gold">Rang de force</div>${ups.map(([label, tier]) =>
      `<div class="row">${shield(tier, 32)}<b>${esc(label)} : ${TIERS[tier][0]}</b></div>`).join('')}</div>` : ''}
    ${prs.length ? `<div class="card gold-card"><div class="label gold">Nouveaux records</div>${prs.map(p =>
      `<div class="row between"><span>${esc(p.name)}</span><b class="num gold">${kg(p.w)} × ${p.r}</b></div>`).join('')}</div>`
      : '<p class="muted">Pas de record aujourd\'hui : la régularité fait le travail.</p>'}
    ${scores.length > 1 ? `<div class="card"><div class="label green">Classement</div>${scores.map((x, i) =>
      `<div class="row between"><span>${['🥇', '🥈', '🥉'][i] || ''} ${esc(x.name)}</span><span class="num">${Math.round(x.volume)} kg · ${x.sets} série${x.sets > 1 ? 's' : ''}</span></div>`).join('')}</div>` : ''}
    <button class="primary big" data-act="tab" data-id="home">Fermer</button>`;
}

function barChart(points) {
  const max = Math.max(1, ...points.map(p => p[1])), W = 320, H = 130, bw = W / points.length;
  return `<svg class="chart" viewBox="0 0 ${W} ${H + 18}" role="img" aria-label="Volume par semaine">${points.map(([label, v], i) => {
    const h = Math.round((v / max) * (H - 16));
    return `<rect x="${i * bw + 4}" y="${H - h}" width="${bw - 8}" height="${h}" rx="4" fill="#3df0ff" opacity="${i === points.length - 1 ? 1 : 0.55}"/>
      ${v ? `<text x="${i * bw + bw / 2}" y="${H - h - 4}" fill="#fff" font-size="9" text-anchor="middle">${v >= 1000 ? nf(Math.round(v / 100) / 10) + ' t' : Math.round(v)}</text>` : ''}
      <text x="${i * bw + bw / 2}" y="${H + 13}" fill="#8b97a8" font-size="9" text-anchor="middle">${label}</text>`;
  }).join('')}</svg>`;
}

function lineChart(points) {
  if (points.length < 2) return `<p class="muted">${points.length ? 'Encore une séance et la courbe apparaît.' : 'Pas encore de données.'}</p>`;
  const W = 320, H = 130, values = points.map(p => p[1]);
  const min = Math.min(...values), max = Math.max(...values), span = max - min || 1;
  const xy = points.map((p, i) => [10 + (i * (W - 20)) / (points.length - 1), H - 14 - ((p[1] - min) / span) * (H - 34)]);
  return `<svg class="chart" viewBox="0 0 ${W} ${H + 6}" role="img" aria-label="Évolution du 1RM estimé">
    <polyline fill="none" stroke="#3df0ff" stroke-width="2.5" points="${xy.map(p => p.join(',')).join(' ')}"/>
    ${xy.map(([x, y]) => `<circle cx="${x}" cy="${y}" r="3.5" fill="#3df0ff"/>`).join('')}
    <text x="4" y="12" fill="#fff" font-size="10">${kg(Math.round(max))}</text>
    <text x="4" y="${H + 3}" fill="#8b97a8" font-size="10">${kg(Math.round(min))} · ${dateText(points[0][0])}</text>
    <text x="${W - 4}" y="${H + 3}" fill="#8b97a8" font-size="10" text-anchor="end">${dateText(points[points.length - 1][0])}</text></svg>`;
}

function progress() {
  if (!S.sessions.length) return `<h1>Progrès</h1><div class="card"><p>Termine ta première séance : tes courbes et ton historique apparaîtront ici.</p></div>`;
  const recent = S.sessions.filter(s => s.date >= Date.now() - 30 * DAY);
  const weeks = Array.from({ length: 8 }, (_, i) => {
    const start = addDays(weekStart(), -7 * (7 - i)), d = new Date(start);
    return [`${d.getDate()}/${d.getMonth() + 1}`, inWeek(start).reduce((t, s) => t + volume(s.entries), 0)];
  });
  const count = {};
  S.sessions.forEach(s => s.entries.forEach(e => { count[e.ex] = (count[e.ex] || 0) + 1; }));
  const trained = Object.keys(count).sort((a, b) => count[b] - count[a]);
  const sel = trained.includes(chartEx) ? chartEx : trained[0];
  const curve = sel ? history(sel).map(h => [h.date, Math.max(...h.sets.map(x => oneRM(x.w, x.r)))]).filter(p => p[1] > 0).reverse() : [];
  return `<h1>Progrès</h1>
    <div class="tiles"><div class="tile"><span class="num">${recent.length}</span><span class="cap">Séances 30 j</span></div>
      <div class="tile"><span class="num">${recent.reduce((t, s) => t + s.entries.reduce((a, e) => a + e.sets.length, 0), 0)}</span><span class="cap">Séries 30 j</span></div>
      <div class="tile"><span class="num">${S.sessions.length}</span><span class="cap">Séances total</span></div></div>
    <div class="card"><div class="label">Volume par semaine</div>${barChart(weeks)}</div>
    <div class="card"><div class="label">Force (1RM estimé)</div>
      ${sel ? `<select data-f="chart" aria-label="Exercice">${trained.map(id => `<option value="${esc(id)}"${id === sel ? ' selected' : ''}>${esc(exName(id))}</option>`).join('')}</select>` : ''}
      ${lineChart(curve)}</div>
    <h2>Historique</h2>
    ${[...S.sessions].sort((a, b) => b.date - a.date).slice(0, 60).map(s => `<details class="card">
      <summary class="row between"><span><b>${esc(s.name)}</b><br><span class="muted small">${esc(dateText(s.date))}${s.crew?.length ? ' · avec ' + esc(s.crew.map(c => c.name).join(', ')) : ''}</span></span>
        <span class="num">${Math.round(volume(s.entries))} kg</span></summary>
      ${s.entries.map(e => `<p class="small"><b>${esc(exName(e.ex))}</b> <span class="muted">${e.sets.map(x => `${nf(x.w)}×${x.r}`).join(' · ')}</span></p>`).join('')}
      <button class="chip danger" data-act="del-session" data-id="${esc(s.id)}">Supprimer cette séance</button></details>`).join('')}`;
}

function rank() {
  const r = computeRank(S.sessions, S.records), bw = bodyWeight(), t = r.tier;
  const records = [...S.records].sort((a, b) => b.date - a.date);
  return `<div style="text-align:center;display:flex;flex-direction:column;align-items:center;gap:8px">
      ${shield(t, 130)}<h1 style="color:${t === null ? '#fff' : TIERS[t][2]}">${t === null ? 'PAS ENCORE CLASSÉ' : TIERS[t][0].toUpperCase()}</h1>
      <p class="muted">${t === null ? (bw ? 'Valide des séries ou ajoute un record : ton rang apparaît tout seul.' : 'Écris ton poids de corps pour calculer ton rang.')
        : TIERS[t][1] + (r.provisional ? ' · provisoire (classe au moins 3 muscles)' : '')}</p>
      ${t !== null && t < 5 ? `<div class="bar" style="width:70%"><i style="width:${Math.round(progressOf(r.score) * 100)}%;background:${TIERS[t][2]}"></i></div>
        <p class="muted small">${Math.round(progressOf(r.score) * 100)} % vers ${TIERS[t + 1][0]}</p>` : ''}</div>
    <div class="card">
      <label class="field">Ton poids de corps (kg)<input inputmode="decimal" autocomplete="off" data-f="bw" value="${bw ? nf(bw) : ''}" placeholder="ex. 75"></label>
      <div class="row"><button class="chip ${S.profile.female ? '' : 'on'}" data-act="scale" data-id="m">Barème hommes</button>
        <button class="chip ${S.profile.female ? 'on' : ''}" data-act="scale" data-id="f">Barème femmes</button></div></div>
    ${bw ? '<h2>Muscle par muscle</h2>' + r.areas.map(a => `<div class="card">
      <div class="row">${shield(a.score === null ? null : a.tier, 40)}<div><b>${a.label}</b><br>
        <span class="small" style="color:${a.score === null ? 'var(--muted)' : TIERS[a.tier][2]}">${a.score === null ? 'Pas encore classé' : TIERS[a.tier][0] + ' · ' + TIERS[a.tier][1]}</span></div></div>
      ${a.score === null ? `<p class="muted small">Fais une série de : ${a.lifts.slice(0, 3).map(l => esc(exName(l[0]))).join(', ')}.</p>`
        : `<div class="bar"><i style="width:${Math.round(progressOf(a.score) * 100)}%;background:${TIERS[a.tier][2]}"></i></div>
           <p class="muted small">${esc(exName(a.id))} : ton max sur 1 rép est estimé à ${maxText(a.orm, a.id, bw)}</p>
           <p class="small" style="font-weight:700;color:${TIERS[Math.min(5, a.tier + 1)][2]}">${a.next ? `Pour passer ${TIERS[a.tier + 1][0]} : ${goalText(a.next, a.id, bw)}` : 'Rang maximum atteint !'}</p>`}
      </div>`).join('') : ''}
    <p class="muted small">Le rang compare ton 1RM estimé (6 derniers mois) à ton poids de corps. Les repères sont indicatifs : les machines varient d'une marque à l'autre.</p>
    <h2>Mes records</h2>
    <div class="card">
      <button data-act="rec-ex">${draft.recEx ? esc(exName(draft.recEx)) : 'Choisir l\'exercice…'}</button>
      <div class="row"><input id="rec-w" inputmode="decimal" autocomplete="off" placeholder="kg" aria-label="Poids du record"><input id="rec-r" inputmode="numeric" autocomplete="off" placeholder="reps" aria-label="Répétitions du record"></div>
      <button class="primary" data-act="rec-add">Ajouter ce record</button></div>
    ${records.slice(0, 40).map(x => `<div class="row between card" style="flex-direction:row"><span class="grow">${esc(exName(x.ex))}<br><span class="muted small">${esc(dateText(x.date))}</span></span>
      <b class="num">${kg(x.w)} × ${x.r}</b><button class="ghost" data-act="rec-del" data-id="${esc(x.id)}" aria-label="Supprimer ce record">✕</button></div>`).join('')}`;
}

function settings() {
  const p = S.profile;
  const toggle = (f, label) => `<label class="switch"><span>${label}</span><input type="checkbox" data-f="${f}" ${p[f] ? 'checked' : ''}></label>`;
  return `<h1>Réglages</h1>
    <div class="card">
      <label class="field">Ton prénom<input data-f="name" autocomplete="off" value="${esc(p.name)}"></label>
      <label class="field">Séances par semaine<select data-f="target">${[2, 3, 4, 5, 6].map(n => `<option ${n === p.target ? 'selected' : ''}>${n}</option>`).join('')}</select></label>
      ${toggle('legs', 'Séance jambes (optionnelle)')}
      ${toggle('warmups', 'Séries d\'échauffement')}
      ${toggle('sound', 'Bip à la fin du repos')}
      ${toggle('voice', 'Coach vocal')}
      <p class="muted small">Pour entendre le bip : son de l'iPhone activé, et Titan ouvert à l'écran.</p>
    </div>
    <h2>Mon programme</h2>
    ${TPL.map((t, i) => `<details class="card" data-day="${t}"${draft.open === t ? ' open' : ''}><summary><b>${esc(DATA.days[i].name)}</b><br><span class="muted small">${esc(DATA.days[i].sub)}</span></summary>
      ${S.program[t].map((x, k) => `<div class="row"><span class="grow">${esc(exName(x.ex))}<br><span class="muted small">${x.sets} séries · ${x.min}-${x.max}</span></span>
        <button class="chip" data-act="prog-swap" data-id="${t}" data-i="${k}">Changer</button>
        <button class="chip danger" data-act="prog-del" data-id="${t}" data-i="${k}" aria-label="Retirer">✕</button></div>`).join('')}
      <button data-act="prog-add" data-id="${t}">+ Ajouter un exercice</button></details>`).join('')}
    <button data-act="prog-reset">Remettre le programme d'origine</button>
    <h2>Mes données</h2>
    <div class="card">
      <p class="muted small">Tes données restent dans ce téléphone. Fais une sauvegarde de temps en temps.</p>
      <button data-act="export">Sauvegarder mes données</button>
      <button data-act="import">Restaurer une sauvegarde</button>
      <button data-act="import-csv">Importer les séances de l'ancienne app (CSV)</button>
      <input type="file" id="file-json" accept=".json,application/json" hidden>
      <input type="file" id="file-csv" accept=".csv,text/csv,text/plain" hidden>
      <button class="ghost danger" data-act="reset">Tout effacer</button>
    </div>`;
}

// ---------------------------------------------------------------- sheets

const $sheet = document.getElementById('sheet');
let onPick = null;

function openSheet(html) {
  $sheet.innerHTML = `<div class="sheet" role="dialog" aria-modal="true">${html}<button data-act="close">Fermer</button></div>`;
  $sheet.hidden = false;
}

function closeSheet() { $sheet.hidden = true; $sheet.innerHTML = ''; onPick = null; }

function pickerList(muscle, query) {
  const fold = s => s.normalize('NFD').replace(/[\u0300-\u036f]/g, '').toLowerCase();
  const q = fold(query);
  const list = DATA.exercises.filter(e => (q ? fold(e.n + ' ' + e.fr).includes(q) : !muscle || e.m === muscle));
  return DATA.muscles.map(([m, label]) => {
    const items = list.filter(e => e.m === m);
    return items.length ? `<div class="label">${label}</div>` + items.map(e =>
      `<button class="pick" data-act="picked" data-id="${e.id}">${esc(e.n)}${e.fr ? `<small>${esc(e.fr)}</small>` : ''}</button>`).join('') : '';
  }).join('') || '<p class="muted">Aucun exercice trouvé.</p>';
}

/** Exercise list; `muscle` shows that muscle first (the search looks everywhere). */
function pickExercise(title, muscle, done) {
  openSheet(`<h3>${esc(title)}</h3><input id="search" placeholder="Chercher un exercice" autocomplete="off" aria-label="Chercher un exercice">
    <div id="picker" style="display:flex;flex-direction:column;gap:8px">${pickerList(muscle, '')}</div>`);
  onPick = done;
  document.getElementById('search').addEventListener('input', ev => {
    document.getElementById('picker').innerHTML = pickerList(muscle, ev.target.value);
  });
}

// ---------------------------------------------------------------- backup and import

async function exportData() {
  const name = `titan-sauvegarde-${new Date().toISOString().slice(0, 10)}.json`;
  const file = new File([JSON.stringify(S)], name, { type: 'application/json' });
  try {
    if (navigator.canShare && navigator.canShare({ files: [file] })) { await navigator.share({ files: [file] }); return; }
  } catch (e) { if (e.name === 'AbortError') return; }
  const a = document.createElement('a');
  a.href = URL.createObjectURL(file);
  a.download = name;
  a.click();
  setTimeout(() => URL.revokeObjectURL(a.href), 10000);
}

function importJSON(text) {
  let data;
  try { data = JSON.parse(text); } catch (e) { data = null; }
  if (!data || data.v !== 1 || !Array.isArray(data.sessions)) { toast('Ce fichier n\'est pas une sauvegarde Titan.'); return; }
  if (!confirm(`Remplacer les données actuelles par la sauvegarde (${data.sessions.length} séances) ?`)) return;
  S = { ...fresh(), ...data, profile: { ...fresh().profile, ...data.profile }, active: null };
  save();
  go('home');
}

/** The CSV exported by the iPhone app: date;seance;exercice;serie;charge_kg;reps;… */
function importCSV(text) {
  const lines = text.replace(/^\uFEFF/, '').split(/\r?\n/).filter(Boolean);
  if (!lines[0]?.startsWith('date;seance;exercice')) { toast('Ce n\'est pas le fichier CSV de l\'app Titan.'); return; }
  const byName = new Map();
  DATA.exercises.forEach(e => { byName.set(e.n.toLowerCase(), e.id); if (e.fr) byName.set(e.fr.toLowerCase(), e.id); });
  const sessions = new Map();
  for (const line of lines.slice(1)) {
    const [date, name, exercise, , w, r] = line.split(';');
    const t = new Date(String(date).replace(' ', 'T')).getTime();
    const weight = Number(w), reps = Number(r);
    if (!t || !exercise || !isFinite(weight) || !(reps > 0)) continue;
    const key = date + name;
    if (!sessions.has(key)) {
      const tpl = ['Séance A', 'Séance B', 'Séance C', 'Jambes'].indexOf(name);
      sessions.set(key, { id: uid(), date: t, end: t + 3600000, tpl: tpl < 0 ? null : TPL[tpl], name, opt: tpl === 3, entries: [], crew: [] });
    }
    const s = sessions.get(key), ex = byName.get(exercise.toLowerCase()) || 'csv:' + exercise;
    let entry = s.entries.find(e => e.ex === ex);
    if (!entry) { entry = { ex, name: exercise, sets: [] }; s.entries.push(entry); }
    entry.sets.push({ w: weight, r: reps });
  }
  const known = new Set(S.sessions.map(s => Math.floor(s.date / 60000) + s.name));
  const fresh_ = [...sessions.values()].filter(s => !known.has(Math.floor(s.date / 60000) + s.name));
  S.sessions.push(...fresh_);
  save();
  render();
  toast(`${fresh_.length} séance(s) importée(s).`);
}

// ---------------------------------------------------------------- events

const actions = {
  tab: el => go(el.dataset.id === 'session' && !S.active ? 'prepare' : el.dataset.id),
  prepare: el => { draft.tpl = el.dataset.id; draft.parts = []; go('prepare'); },
  custom: () => { draft.parts = [...(S.parts || [])]; go('prepare'); },
  part: el => {
    const id = el.dataset.id;
    draft.parts = draft.parts.includes(id) ? draft.parts.filter(x => x !== id) : [...draft.parts, id];
    draft.variant = 0;
    S.parts = draft.parts;
    save();
    render();
  },
  variant: () => { draft.variant += 1; render(); },
  'pick-tpl': el => { draft.tpl = el.dataset.id; draft.parts = []; render(); },
  'pick-count': el => { S.profile.count = Number(el.dataset.id); save(); render(); },
  'pick-min': el => { draft.minutes = Number(el.dataset.id); S.profile.minutes = draft.minutes; save(); render(); },
  friend: el => {
    const n = el.dataset.id;
    if (draft.friends.includes(n)) draft.friends = draft.friends.filter(x => x !== n);
    else if (draft.friends.length < 3) draft.friends.push(n);
    render();
  },
  'add-friend': () => {
    const n = (prompt('Prénom de ton ami') || '').trim().slice(0, 20);
    if (!n) return;
    if (!S.friends.includes(n)) S.friends.push(n);
    if (!draft.friends.includes(n) && draft.friends.length < 3) draft.friends.push(n);
    save();
    render();
  },
  start: () => startWorkout(),
  set: el => toggleSet(el.dataset.e, el.dataset.p, Number(el.dataset.i)),
  'add-set': el => {
    const lane = S.active.ex.find(x => x.uid === el.dataset.e).lanes.find(l => l.p === el.dataset.p);
    const last = [...lane.sets].reverse().find(s => !s.warm) || { w: null, r: 8, target: 8 };
    lane.sets.push({ w: last.w, r: last.target, target: last.target, done: false, warm: false, lastW: null, lastR: null });
    save();
    render();
  },
  'del-set': el => {
    const lane = S.active.ex.find(x => x.uid === el.dataset.e).lanes.find(l => l.p === el.dataset.p);
    if (lane.sets.length > 1 && !lane.sets[lane.sets.length - 1].done) lane.sets.pop();
    save();
    render();
  },
  'del-ex': el => {
    const e = S.active.ex.find(x => x.uid === el.dataset.e);
    const done = e.lanes.some(l => l.sets.some(s => s.done));
    if (!confirm(`Supprimer « ${exName(e.ex)} » de la séance ?${done ? ' Les séries déjà validées seront perdues.' : ''}`)) return;
    S.active.ex = S.active.ex.filter(x => x !== e);
    if (S.active.ex.every(exDone)) S.active.rests = {};
    save();
    render();
  },
  swap: el => {
    const e = S.active.ex.find(x => x.uid === el.dataset.e);
    pickExercise('Remplacer ' + exName(e.ex), EX[e.ex]?.m, id => {
      const i = S.active.ex.indexOf(e);
      S.active.ex[i] = makeExercise({ ex: id, sets: e.sets, min: e.min, max: e.max, rest: e.rest }, S.active.people, 0);
      save();
      render();
    });
  },
  'add-ex': () => pickExercise('Ajouter un exercice', null, id => {
    const c = EX[id].c;
    S.active.ex.push(makeExercise({ ex: id, sets: 3, min: c ? 8 : 10, max: c ? 10 : 15, rest: c ? 120 : 75 }, S.active.people, 0));
    save();
    render();
  }),
  cue: el => {
    const e = S.active.ex.find(x => x.uid === el.dataset.e), d = EX[e.ex] || {};
    const video = 'https://www.youtube.com/results?search_query=' + encodeURIComponent(exName(e.ex) + ' technique musculation');
    openSheet(`<h3>${esc(exName(e.ex))}</h3><p>${esc(d.cue || '')}</p>
      <a class="btn" href="${video}" target="_blank" rel="noopener">▶ Voir des vidéos</a>
      <label class="field">Mes réglages de la machine (siège, dossier…)<input data-f="note" data-id="${esc(e.ex)}" autocomplete="off" value="${esc(S.notes[e.ex] || '')}"></label>`);
  },
  finish: () => finishWorkout(),
  cancel: () => cancelWorkout(),
  'rest-add': el => {
    const r = S.active.rests[el.dataset.p];
    if (r.end <= Date.now()) r.start = Date.now();
    r.end = Math.max(r.end, Date.now()) + 30000;
    r.said = false;
    save();
    renderRest();
  },
  'rest-skip': el => { delete S.active.rests[el.dataset.p]; save(); renderRest(); },
  yanga: () => { unlockAudio(); S.yanga = { end: Date.now() + 20 * 60000, said: false }; save(); render(); },
  'yanga-stop': () => { S.yanga = null; save(); render(); },
  'hide-install': () => { S.installHidden = true; save(); render(); },
  scale: el => { S.profile.female = el.dataset.id === 'f'; save(); render(); },
  'rec-ex': () => pickExercise('Exercice du record', null, id => { draft.recEx = id; render(); }),
  'rec-add': () => {
    const w = num(document.getElementById('rec-w').value), r = num(document.getElementById('rec-r').value);
    if (!draft.recEx || w === null || !(r >= 1)) { toast('Choisis l\'exercice, puis écris le poids et les reps.'); return; }
    S.records.push({ id: uid(), ex: draft.recEx, w, r: Math.round(r), date: Date.now(), src: 'saisi' });
    save();
    render();
    toast('Record ajouté.');
  },
  'rec-del': el => {
    if (!confirm('Supprimer ce record ?')) return;
    S.records = S.records.filter(x => x.id !== el.dataset.id);
    save();
    render();
  },
  'del-session': el => {
    if (!confirm('Supprimer cette séance de l\'historique ?')) return;
    S.sessions = S.sessions.filter(x => x.id !== el.dataset.id);
    save();
    render();
  },
  'prog-swap': el => {
    const t = el.dataset.id, k = Number(el.dataset.i), x = S.program[t][k];
    draft.open = t;
    pickExercise('Remplacer ' + exName(x.ex), EX[x.ex]?.m, id => { S.program[t][k] = { ...x, ex: id }; save(); render(); });
  },
  'prog-del': el => {
    const t = el.dataset.id;
    draft.open = t;
    if (S.program[t].length <= 1) return;
    S.program[t].splice(Number(el.dataset.i), 1);
    save();
    render();
  },
  'prog-add': el => {
    const t = el.dataset.id;
    draft.open = t;
    pickExercise('Ajouter au programme', null, id => {
      const c = EX[id].c;
      S.program[t].push({ ex: id, sets: 3, min: c ? 8 : 10, max: c ? 10 : 15, rest: c ? 120 : 75 });
      save();
      render();
    });
  },
  'prog-reset': () => {
    if (!confirm('Remettre le programme d\'origine ?')) return;
    S.program = defaultProgram();
    save();
    render();
  },
  export: () => exportData(),
  import: () => document.getElementById('file-json').click(),
  'import-csv': () => document.getElementById('file-csv').click(),
  reset: () => {
    if (!confirm('Effacer toutes tes séances, records et réglages ? C\'est définitif.')) return;
    S = fresh();
    draft = newDraft([]);
    save();
    go('home');
  },
  picked: el => { const done = onPick; closeSheet(); done?.(el.dataset.id); },
  close: () => { closeSheet(); render(); },
};

document.addEventListener('click', ev => {
  if (ev.target === $sheet) { closeSheet(); render(); return; }
  const el = ev.target.closest('[data-act]');
  if (el) actions[el.dataset.act]?.(el);
});

document.addEventListener('change', ev => {
  const el = ev.target, f = el.dataset.f;
  if (el.id === 'file-json' || el.id === 'file-csv') {
    el.files[0]?.text().then(el.id === 'file-json' ? importJSON : importCSV);
    el.value = '';
    return;
  }
  if (!f) return;
  if (f === 'w' || f === 'r') { setValue(el.dataset.e, el.dataset.p, Number(el.dataset.i), f, el.value); renderRest(); return; }
  if (f === 'chart') { chartEx = el.value; render(); return; }
  if (f === 'note') { const v = el.value.trim(); if (v) S.notes[el.dataset.id] = v; else delete S.notes[el.dataset.id]; save(); return; }
  if (f === 'bw') {
    const v = num(el.value);
    if (v !== null && v >= 30 && v <= 300) {
      const day = new Date().setHours(0, 0, 0, 0);
      S.weights = S.weights.filter(x => x.d < day);
      S.weights.push({ d: Date.now(), kg: v });
      save();
      render();
    } else toast('Écris un poids entre 30 et 300 kg.');
    return;
  }
  if (f === 'name') S.profile.name = el.value.trim().slice(0, 30);
  else if (f === 'target') S.profile.target = Number(el.value);
  else S.profile[f] = el.checked;
  save();
});

document.addEventListener('toggle', ev => {
  const day = ev.target.dataset?.day;
  if (day) draft.open = ev.target.open ? day : draft.open === day ? null : draft.open;
}, true);

// ---------------------------------------------------------------- clock

setInterval(() => {
  const a = S.active;
  if (a) {
    const elapsed = document.getElementById('elapsed');
    if (elapsed) elapsed.textContent = clock((Date.now() - a.start) / 1000);
    let changed = false;
    for (const q of a.people) {
      const r = a.rests[q.id];
      if (!r) continue;
      const left = (r.end - Date.now()) / 1000;
      if (left <= 0 && !r.said) {
        r.said = true;
        changed = true;
        beep();
        if (navigator.vibrate) navigator.vibrate([200, 100, 200]);
        const n = nextSet(q.id);
        say(`${a.people.length > 1 ? q.name + ', ' : ''}c'est reparti.${n ? ' ' + setText(n).replace(' : ', ', ').replace('×', 'pour') : ''}`);
      } else if (left > 0) {
        const time = document.querySelector(`[data-rest="${q.id}"] .time`);
        if (time) time.textContent = clock(left);
      }
    }
    if (changed) { save(); renderRest(); }
  }
  if (S.yanga) {
    const left = (S.yanga.end - Date.now()) / 1000, el = document.getElementById('yanga-time');
    if (left <= 0 && !S.yanga.said) {
      S.yanga.said = true;
      save();
      beep();
      say('Vous pouvez aller en rechercher !');
      toast('Yanga : vous pouvez aller en rechercher !');
      if (el) el.textContent = 'Va en rechercher !';
    } else if (left > 0 && el) el.textContent = clock(left);
  }
}, 250);

document.addEventListener('visibilitychange', () => {
  if (document.visibilityState === 'visible') { unlockAudio(); keepAwake(); }
});
document.addEventListener('pointerdown', () => { unlockAudio(); keepAwake(); }, { passive: true });

if (navigator.storage?.persist) navigator.storage.persist().catch(() => {});
if ('serviceWorker' in navigator && location.protocol !== 'file:') navigator.serviceWorker.register('sw.js').catch(() => {});

render();
