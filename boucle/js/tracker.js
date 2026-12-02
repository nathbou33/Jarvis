/* Lacet (web) — enregistrement d'une activité en direct (GPS) et comparaison à l'objectif */
(function (root, factory) {
  var isNode = typeof module === 'object' && module.exports;
  var geo = isNode ? require('./geo.js') : root.Boucle.geo;
  var mod = factory(geo);
  if (isNode) module.exports = mod;
  else (root.Boucle = root.Boucle || {}).Tracker = mod;
})(typeof self !== 'undefined' ? self : this, function (geo) {
  'use strict';

  var MAX_ACCURACY = 40;      // m : on ignore les positions trop imprécises
  var MIN_STEP = 4;           // m : en dessous, c'est du bruit GPS
  var MAX_SPEED = 30;         // m/s : au-delà, saut GPS aberrant
  var OFF_ROUTE = 50;         // m : distance au parcours au-delà de laquelle on prévient

  /**
   * route: { coords } ou null ; targetSpeedKmh : allure visée ;
   * splitKm : intervalle des « tours » (1 km à pied, 5 km à vélo).
   */
  function Tracker(opts) {
    opts = opts || {};
    this.route = opts.route && opts.route.coords && opts.route.coords.length > 1 ? opts.route.coords : null;
    this.routeCum = this.route ? geo.cumulative(this.route) : null;
    this.routeLength = this.routeCum ? this.routeCum[this.routeCum.length - 1] : 0;
    this.targetSpeed = (opts.targetSpeedKmh || 10) / 3.6; // m/s
    this.splitEvery = (opts.splitKm || 1) * 1000;
    this.points = [];      // positions retenues {lat, lng, t, ele}
    this.distance = 0;
    this.splits = [];      // durée (s) de chaque tour
    this.lastSplitTime = 0;
    this.along = 0;        // progression sur le parcours (m)
    this.offRoute = 0;     // distance au parcours (m)
    this.startedAt = null;
    this.pausedTotal = 0;  // ms
    this.pausedAt = null;
    this.last = null;
  }

  Tracker.prototype.start = function (now) {
    this.startedAt = now;
  };

  Tracker.prototype.isPaused = function () { return this.pausedAt != null; };

  Tracker.prototype.pause = function (now) {
    if (this.pausedAt == null) this.pausedAt = now;
  };

  Tracker.prototype.resume = function (now) {
    if (this.pausedAt != null) {
      this.pausedTotal += now - this.pausedAt;
      this.pausedAt = null;
      // on ne compte pas la distance parcourue pendant la pause
      this.last = null;
    }
  };

  /** Temps écoulé hors pauses, en secondes. */
  Tracker.prototype.elapsed = function (now) {
    if (this.startedAt == null) return 0;
    var end = this.pausedAt != null ? this.pausedAt : now;
    return Math.max(0, (end - this.startedAt - this.pausedTotal) / 1000);
  };

  /**
   * Ajoute une position GPS. Renvoie la liste des événements produits
   * (ex. { type: 'split', index, km, seconds }).
   */
  Tracker.prototype.addFix = function (fix) {
    var events = [];
    if (this.startedAt == null || this.pausedAt != null) return events;
    var acc = fix.accuracy == null ? 0 : fix.accuracy;
    var p = [fix.lat, fix.lng];

    this.updateProgress(p);

    if (acc > MAX_ACCURACY && this.last) return events;
    if (!this.last) {
      this.last = { p: p, t: fix.time };
      this.points.push({ lat: fix.lat, lng: fix.lng, t: fix.time, ele: fix.altitude });
      return events;
    }
    var d = geo.distance(this.last.p, p);
    var dt = (fix.time - this.last.t) / 1000;
    if (d < Math.max(MIN_STEP, acc * 0.3)) return events;
    if (dt > 0 && d / dt > MAX_SPEED) return events;

    this.distance += d;
    this.last = { p: p, t: fix.time };
    this.points.push({ lat: fix.lat, lng: fix.lng, t: fix.time, ele: fix.altitude });

    var elapsed = this.elapsed(fix.time);
    while (this.distance >= (this.splits.length + 1) * this.splitEvery) {
      var seconds = elapsed - this.lastSplitTime;
      this.splits.push(seconds);
      this.lastSplitTime = elapsed;
      events.push({ type: 'split', index: this.splits.length, km: this.splits.length * this.splitEvery / 1000, seconds: seconds });
    }
    return events;
  };

  /** Position sur le parcours : on cherche d'abord près de la dernière position connue. */
  Tracker.prototype.updateProgress = function (p) {
    if (!this.route) return;
    var cum = this.routeCum;
    var lo = indexAtOrBefore(cum, this.along - 150);
    var hi = indexAtOrBefore(cum, this.along + 1500) + 1;
    var near = geo.nearestOnPath(this.route, cum, p, lo, hi);
    if (near.dist <= OFF_ROUTE) {
      this.jumpVotes = 0;
      this.offRoute = near.dist;
      this.along = Math.max(this.along, near.along);
      return;
    }
    // Loin de la portion attendue : est-on sur une autre partie du parcours (raccourci) ?
    var global = geo.nearestOnPath(this.route, cum, p, 0, this.route.length - 1);
    this.offRoute = Math.min(near.dist, global.dist);
    if (global.dist <= OFF_ROUTE) {
      // on ne « saute » qu'après 3 positions concordantes, pour ignorer un croisement
      this.jumpVotes = (this.jumpVotes || 0) + 1;
      if (this.jumpVotes >= 3) { this.along = global.along; this.jumpVotes = 0; }
    } else {
      this.jumpVotes = 0;
    }
  };

  Tracker.prototype.isOffRoute = function () { return !!this.route && this.offRoute > OFF_ROUTE; };

  /** Vitesse récente (m/s) sur les ~30 dernières secondes. */
  Tracker.prototype.currentSpeed = function (now) {
    var pts = this.points;
    if (pts.length < 2) return 0;
    var lastT = pts[pts.length - 1].t;
    if (now - lastT > 15000) return 0;
    var d = 0;
    var i = pts.length - 1;
    while (i > 0 && lastT - pts[i - 1].t <= 30000) {
      d += geo.distance([pts[i - 1].lat, pts[i - 1].lng], [pts[i].lat, pts[i].lng]);
      i--;
    }
    var dt = (lastT - pts[i].t) / 1000;
    return dt >= 5 ? d / dt : 0;
  };

  /** Tableau de bord complet à l'instant `now` (ms). */
  Tracker.prototype.stats = function (now) {
    var elapsed = this.elapsed(now);
    var avgSpeed = elapsed > 0 ? this.distance / elapsed : 0;
    var expected = this.distance / this.targetSpeed;          // temps « idéal » pour la distance faite
    var remaining = this.route ? Math.max(0, this.routeLength - this.along) : null;
    var progress = this.route ? Math.min(1, this.along / this.routeLength) : null;
    var etaSpeed = avgSpeed > 0.5 ? avgSpeed : this.targetSpeed;
    return {
      elapsed: elapsed,
      distance: this.distance,
      avgSpeed: avgSpeed,
      currentSpeed: this.currentSpeed(now),
      delta: elapsed - expected,                                // > 0 : en retard
      remaining: remaining,
      progress: progress,
      projectedTotal: remaining != null ? elapsed + remaining / etaSpeed : null,
      targetTotal: this.route ? this.routeLength / this.targetSpeed : null,
      offRoute: this.isOffRoute() ? this.offRoute : 0
    };
  };

  Tracker.prototype.toJSON = function () {
    return {
      route: this.route,
      targetSpeedKmh: this.targetSpeed * 3.6,
      splitKm: this.splitEvery / 1000,
      points: this.points,
      distance: this.distance,
      splits: this.splits,
      lastSplitTime: this.lastSplitTime,
      along: this.along,
      startedAt: this.startedAt,
      pausedTotal: this.pausedTotal,
      pausedAt: this.pausedAt
    };
  };

  Tracker.fromJSON = function (data) {
    var t = new Tracker({ route: data.route ? { coords: data.route } : null, targetSpeedKmh: data.targetSpeedKmh, splitKm: data.splitKm });
    t.points = data.points || [];
    t.distance = data.distance || 0;
    t.splits = data.splits || [];
    t.lastSplitTime = data.lastSplitTime || 0;
    t.along = data.along || 0;
    t.startedAt = data.startedAt;
    t.pausedTotal = data.pausedTotal || 0;
    t.pausedAt = data.pausedAt;
    var lp = t.points[t.points.length - 1];
    t.last = lp ? { p: [lp.lat, lp.lng], t: lp.t } : null;
    return t;
  };

  function indexAtOrBefore(cum, value) {
    if (value <= 0) return 0;
    var lo = 0, hi = cum.length - 1;
    while (lo < hi) {
      var mid = (lo + hi + 1) >> 1;
      if (cum[mid] <= value) lo = mid; else hi = mid - 1;
    }
    return lo;
  }

  Tracker.OFF_ROUTE = OFF_ROUTE;
  return Tracker;
});
