/* Lacet (web) — génération automatique de parcours (OSRM) et dénivelé (Open-Meteo) */
(function (root, factory) {
  var isNode = typeof module === 'object' && module.exports;
  var geo = isNode ? require('./geo.js') : root.Boucle.geo;
  var mod = factory(geo);
  if (isNode) module.exports = mod;
  else (root.Boucle = root.Boucle || {}).routing = mod;
})(typeof self !== 'undefined' ? self : this, function (geo) {
  'use strict';

  // Serveurs OSRM publics de FOSSGIS (ceux utilisés par openstreetmap.org) :
  // un profil piéton et un profil vélo, sans clé d'API.
  var ROUTERS = {
    foot: 'https://routing.openstreetmap.de/routed-foot/route/v1/driving/',
    bike: 'https://routing.openstreetmap.de/routed-bike/route/v1/driving/'
  };
  var ELEVATION_URL = 'https://api.open-meteo.com/v1/elevation';

  var TOLERANCE = 0.04;      // écart accepté sur la distance (4 %)
  var MAX_ITERATIONS = 5;

  function RoutingError(message) {
    this.name = 'RoutingError';
    this.message = message;
  }
  RoutingError.prototype = Object.create(Error.prototype);

  function wait(ms, signal) {
    return new Promise(function (resolve, reject) {
      var t = setTimeout(resolve, ms);
      if (signal) signal.addEventListener('abort', function () { clearTimeout(t); reject(abortError()); }, { once: true });
    });
  }
  function abortError() {
    var e = new Error('Annulé');
    e.name = 'AbortError';
    return e;
  }

  /** fetch avec délai maximal, qui respecte aussi l'annulation demandée par l'appelant. */
  function fetchWithTimeout(doFetch, url, signal, ms) {
    if (signal && signal.aborted) return Promise.reject(abortError());
    var ctrl = typeof AbortController !== 'undefined' ? new AbortController() : null;
    var timedOut = false;
    var timer = setTimeout(function () { timedOut = true; if (ctrl) ctrl.abort(); }, ms);
    function onAbort() { if (ctrl) ctrl.abort(); }
    if (signal) signal.addEventListener('abort', onAbort, { once: true });
    function cleanup() {
      clearTimeout(timer);
      if (signal) signal.removeEventListener('abort', onAbort);
    }
    return doFetch(url, { signal: ctrl ? ctrl.signal : signal }).then(function (res) {
      cleanup();
      return res;
    }, function (err) {
      cleanup();
      if (signal && signal.aborted) throw abortError();
      if (timedOut) { var e = new Error('Délai dépassé'); e.name = 'TimeoutError'; throw e; }
      throw err;
    });
  }

  /** Générateur pseudo-aléatoire reproductible (mulberry32). */
  function seeded(seed) {
    var a = seed >>> 0;
    return function () {
      a = (a + 0x6D2B79F5) >>> 0;
      var t = a;
      t = Math.imul(t ^ (t >>> 15), t | 1);
      t ^= t + Math.imul(t ^ (t >>> 7), t | 61);
      return ((t ^ (t >>> 14)) >>> 0) / 4294967296;
    };
  }

  /** Itinéraire OSRM passant par `points` ; renvoie les coordonnées [lat, lng]. */
  function route(profile, points, opts) {
    opts = opts || {};
    var doFetch = opts.fetch || fetch;
    var base = ROUTERS[profile];
    if (!base) return Promise.reject(new RoutingError('Profil inconnu : ' + profile));
    var url = base + points.map(function (p) { return p[1].toFixed(6) + ',' + p[0].toFixed(6); }).join(';') +
      '?overview=full&geometries=geojson&steps=false&alternatives=false';

    function attempt(n) {
      return fetchWithTimeout(doFetch, url, opts.signal, 15000).then(function (res) {
        if ((res.status === 429 || res.status >= 500) && n < 2) {
          return wait(800 * (n + 1), opts.signal).then(function () { return attempt(n + 1); });
        }
        if (res.status === 429) throw new RoutingError('Le serveur d’itinéraires est très sollicité. Réessaie dans quelques secondes.');
        if (!res.ok && res.status !== 400) throw new RoutingError('Le serveur d’itinéraires ne répond pas (' + res.status + ').');
        return res.json().then(function (data) {
          if (data.code !== 'Ok' || !data.routes || !data.routes.length) {
            if (data.code === 'NoRoute' || data.code === 'NoSegment') {
              throw new RoutingError('Aucun chemin praticable trouvé depuis ce point de départ. Essaie un départ sur une rue ou un chemin.');
            }
            throw new RoutingError('Impossible de calculer l’itinéraire (' + (data.message || data.code) + ').');
          }
          return data.routes[0].geometry.coordinates.map(function (c) { return [c[1], c[0]]; });
        });
      }, function (err) {
        if (err && err.name === 'AbortError') throw err;
        if (n < 1) return wait(600, opts.signal).then(function () { return attempt(n + 1); });
        throw new RoutingError('Pas de connexion au serveur d’itinéraires. Vérifie ta connexion internet.');
      });
    }
    return attempt(0);
  }

  /**
   * Points de passage répartis sur un cercle qui passe par le départ.
   * Le centre du cercle est dans la direction `bearing` ; `dir` = sens de rotation.
   */
  function loopWaypoints(start, radius, bearing, count, jitter, dir) {
    var center = geo.destination(start, bearing, radius);
    var back = (bearing + 180) % 360;
    var pts = [];
    for (var k = 1; k <= count; k++) {
      var angle = back + dir * k * 360 / (count + 1);
      pts.push(geo.destination(center, angle, radius * jitter[k - 1]));
    }
    return pts;
  }

  function cleanLoop(raw) {
    var coords = geo.removeBacktracks(raw);
    if (coords.length < 2 || geo.pathLength(coords) < 0.3 * geo.pathLength(raw)) return raw;
    return coords;
  }

  /**
   * Boucle d'environ `target` mètres. On route à travers des points placés sur un
   * cercle, puis on ajuste le rayon jusqu'à tomber sur la bonne distance.
   */
  function buildLoop(opts) {
    var target = opts.target;
    var count = target < 2500 ? 3 : 4;
    var rnd = seeded(opts.seed);
    var jitter = [];
    for (var i = 0; i < count; i++) jitter.push(0.82 + rnd() * 0.36);
    // périmètre du polygone ≈ 5,9 r, et les rues allongent d'environ 30 %
    var radius = target / 7.6;
    var best = null;
    var iteration = 0;

    function step() {
      // si ça ne converge pas, on tourne un peu le cercle pour changer de rues
      var wobble = iteration >= 2 ? (iteration - 1) * 14 * (iteration % 2 ? 1 : -1) : 0;
      var wps = loopWaypoints(opts.start, radius, opts.bearing + wobble, count, jitter, opts.dir);
      return route(opts.profile, [opts.start].concat(wps, [opts.start]), opts).then(function (raw) {
        var coords = cleanLoop(raw);
        var d = geo.pathLength(coords);
        var err = Math.abs(d - target) / target;
        if (!best || err < best.err) best = { coords: coords, distance: d, err: err };
        iteration++;
        if (opts.onStep) opts.onStep();
        if (err <= TOLERANCE || iteration >= MAX_ITERATIONS || !d) return best;
        radius *= Math.max(0.5, Math.min(2, target / d));
        return step();
      });
    }
    return step();
  }

  /**
   * Aller-retour : on route vers un point lointain dans la direction choisie, on
   * coupe le trajet à mi-distance puis on revient par le même chemin.
   */
  function buildOutAndBack(opts) {
    var half = opts.target / 2;
    var reach = half / 1.1;
    var best = null;
    var iteration = 0;

    function step() {
      var end = geo.destination(opts.start, opts.bearing, reach);
      return route(opts.profile, [opts.start, end], opts).then(function (raw) {
        var len = geo.pathLength(raw);
        iteration++;
        if (opts.onStep) opts.onStep();
        if (len >= half * (1 - TOLERANCE / 2) || iteration >= MAX_ITERATIONS) {
          var out = len > half ? geo.slicePath(raw, half) : raw;
          var coords = out.concat(out.slice(0, -1).reverse());
          var d = geo.pathLength(coords);
          var cand = { coords: coords, distance: d, err: Math.abs(d - opts.target) / opts.target };
          if (!best || cand.err < best.err) best = cand;
          if (len >= half * (1 - TOLERANCE / 2)) return best;
        }
        reach *= Math.max(1.2, Math.min(3, half / Math.max(len, 1) * 1.1));
        return step();
      });
    }
    return step();
  }

  /** Note d'un parcours : plus elle est basse, mieux c'est. */
  function score(r, type) {
    return r.err + (type === 'loop' ? 0.6 * r.overlap : 0);
  }

  /**
   * Génère plusieurs propositions de parcours dans des directions différentes.
   * opts: { start, target (m), profile, type: 'loop'|'outback', count, fetch, signal, onProgress }
   */
  function generate(opts) {
    var count = opts.count || 3;
    var base = opts.baseBearing != null ? opts.baseBearing : Math.random() * 360;
    var seed = opts.seed != null ? opts.seed : Math.floor(Math.random() * 1e9);
    var done = 0;
    var expected = count * 3;
    function onStep() {
      done++;
      if (opts.onProgress) opts.onProgress(Math.min(0.95, done / expected));
    }
    var tasks = [];
    for (var i = 0; i < count; i++) {
      var o = {
        start: opts.start,
        target: opts.target,
        profile: opts.profile,
        bearing: (base + i * 360 / count) % 360,
        dir: i % 2 ? 1 : -1,
        seed: seed + i * 7919,
        fetch: opts.fetch,
        signal: opts.signal,
        onStep: onStep
      };
      tasks.push(opts.type === 'outback' ? buildOutAndBack(o) : buildLoop(o));
    }
    return Promise.allSettled(tasks).then(function (results) {
      var ok = [];
      var firstError = null;
      results.forEach(function (r) {
        if (r.status === 'fulfilled') ok.push(r.value);
        else if (!firstError) firstError = r.reason;
      });
      if (!ok.length) throw firstError || new RoutingError('Aucun parcours trouvé.');
      ok.forEach(function (r) {
        r.overlap = geo.overlapRatio(r.coords);
        r.type = opts.type;
        // direction générale : vers le point le plus éloigné du départ
        var far = r.coords[0], farD = 0;
        r.coords.forEach(function (p) { var d = geo.distance(opts.start, p); if (d > farD) { farD = d; far = p; } });
        r.heading = geo.bearing(opts.start, far);
      });
      ok = dedupe(ok);
      ok.sort(function (a, b) { return score(a, opts.type) - score(b, opts.type); });
      // on n'affiche pas un parcours très loin de l'objectif s'il y en a de bons
      if (ok[0].err <= 0.1) ok = ok.filter(function (r) { return r.err <= 0.2; });
      return ok;
    });
  }

  /** Écarte les parcours presque identiques (même direction et même longueur). */
  function dedupe(list) {
    var out = [];
    list.forEach(function (r) {
      var twin = out.some(function (o) {
        var dh = Math.abs(((o.heading - r.heading) + 540) % 360 - 180);
        return dh < 20 && Math.abs(o.distance - r.distance) / r.distance < 0.03;
      });
      if (!twin) out.push(r);
    });
    return out;
  }

  /**
   * Profil altimétrique : jusqu'à 100 points échantillonnés le long du tracé.
   * Renvoie { samples: [{along, ele}], gain, loss, min, max }.
   */
  function elevation(coords, opts) {
    opts = opts || {};
    var doFetch = opts.fetch || fetch;
    var total = geo.pathLength(coords);
    var n = Math.max(12, Math.min(100, Math.ceil(total / 40)));
    var samples = geo.resample(coords, n);
    var url = ELEVATION_URL +
      '?latitude=' + samples.map(function (s) { return s.point[0].toFixed(5); }).join(',') +
      '&longitude=' + samples.map(function (s) { return s.point[1].toFixed(5); }).join(',');
    function attempt(k) {
      return fetchWithTimeout(doFetch, url, opts.signal, 15000).then(function (res) {
        if (res.status === 429 && k < 2) return wait(1500 * (k + 1), opts.signal).then(function () { return attempt(k + 1); });
        if (!res.ok) throw new Error('Altitude indisponible (' + res.status + ')');
        return res.json();
      });
    }
    return attempt(0).then(function (data) {
      var eles = data.elevation;
      if (!eles || eles.length !== samples.length) throw new Error('Altitude indisponible');
      return summarizeElevation(samples.map(function (s, i) { return { along: s.along, ele: eles[i] }; }));
    });
  }

  /**
   * Dénivelés positif/négatif : lissage sur 3 points puis seuil de 2 m, pour ne
   * pas additionner le bruit du modèle de terrain (résolution ~90 m).
   */
  function summarizeElevation(raw) {
    var samples = raw.map(function (s, i) {
      var a = raw[Math.max(0, i - 1)].ele, c = raw[Math.min(raw.length - 1, i + 1)].ele;
      return { along: s.along, ele: (a + s.ele + c) / 3 };
    });
    var gain = 0, loss = 0;
    var ref = samples[0].ele;
    var min = Infinity, max = -Infinity;
    samples.forEach(function (s) {
      if (s.ele < min) min = s.ele;
      if (s.ele > max) max = s.ele;
      var diff = s.ele - ref;
      if (diff >= 2) { gain += diff; ref = s.ele; }
      else if (diff <= -2) { loss -= diff; ref = s.ele; }
    });
    return { samples: samples, gain: Math.round(gain), loss: Math.round(loss), min: min, max: max };
  }

  return {
    ROUTERS: ROUTERS,
    RoutingError: RoutingError,
    route: route,
    loopWaypoints: loopWaypoints,
    buildLoop: buildLoop,
    buildOutAndBack: buildOutAndBack,
    generate: generate,
    elevation: elevation,
    summarizeElevation: summarizeElevation,
    seeded: seeded
  };
});
