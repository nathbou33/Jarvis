/* Lacet (web) — outils de géométrie (coordonnées [lat, lng], distances en mètres) */
(function (root, factory) {
  var mod = factory();
  if (typeof module === 'object' && module.exports) module.exports = mod;
  else (root.Boucle = root.Boucle || {}).geo = mod;
})(typeof self !== 'undefined' ? self : this, function () {
  'use strict';

  var R = 6371008.8;
  function rad(d) { return d * Math.PI / 180; }
  function deg(r) { return r * 180 / Math.PI; }

  /** Distance orthodromique entre deux points, en mètres. */
  function distance(a, b) {
    var dLat = rad(b[0] - a[0]);
    var dLng = rad(b[1] - a[1]);
    var s = Math.sin(dLat / 2) * Math.sin(dLat / 2) +
      Math.cos(rad(a[0])) * Math.cos(rad(b[0])) * Math.sin(dLng / 2) * Math.sin(dLng / 2);
    return 2 * R * Math.asin(Math.min(1, Math.sqrt(s)));
  }

  /** Point atteint depuis p en suivant un cap (degrés) sur une distance (m). */
  function destination(p, bearingDeg, dist) {
    var d = dist / R;
    var b = rad(bearingDeg);
    var la1 = rad(p[0]);
    var lo1 = rad(p[1]);
    var la2 = Math.asin(Math.sin(la1) * Math.cos(d) + Math.cos(la1) * Math.sin(d) * Math.cos(b));
    var lo2 = lo1 + Math.atan2(Math.sin(b) * Math.sin(d) * Math.cos(la1), Math.cos(d) - Math.sin(la1) * Math.sin(la2));
    return [deg(la2), ((deg(lo2) + 540) % 360) - 180];
  }

  /** Cap initial de a vers b, en degrés [0, 360). */
  function bearing(a, b) {
    var la1 = rad(a[0]);
    var la2 = rad(b[0]);
    var dLo = rad(b[1] - a[1]);
    var y = Math.sin(dLo) * Math.cos(la2);
    var x = Math.cos(la1) * Math.sin(la2) - Math.sin(la1) * Math.cos(la2) * Math.cos(dLo);
    return (deg(Math.atan2(y, x)) + 360) % 360;
  }

  /** Distances cumulées le long d'un tracé. */
  function cumulative(coords) {
    var out = new Array(coords.length);
    out[0] = 0;
    for (var i = 1; i < coords.length; i++) out[i] = out[i - 1] + distance(coords[i - 1], coords[i]);
    return out;
  }

  function pathLength(coords) {
    var total = 0;
    for (var i = 1; i < coords.length; i++) total += distance(coords[i - 1], coords[i]);
    return total;
  }

  function same(a, b, tol) { return distance(a, b) <= tol; }

  /**
   * Supprime les « culs-de-sac » : quand le tracé repart exactement par où il est
   * venu (demi-tour sur un point de passage), l'aller et le retour s'annulent.
   * Les vraies boucles et la « queue de sucette » départ/arrivée sont conservées.
   */
  function removeBacktracks(coords, tol) {
    tol = tol == null ? 0.5 : tol;
    var stack = [];
    for (var i = 0; i < coords.length; i++) {
      var p = coords[i];
      var n = stack.length;
      if (n && same(stack[n - 1], p, tol)) continue;
      if (n >= 2 && same(stack[n - 2], p, tol)) { stack.pop(); continue; }
      stack.push(p);
    }
    return stack;
  }

  /**
   * Part du tracé (0..1) parcourue deux fois (mêmes tronçons dans un sens ou l'autre).
   * Sert à préférer les vraies boucles aux allers-retours déguisés.
   */
  function overlapRatio(coords) {
    var seen = Object.create(null);
    var keys = [];
    var lens = [];
    var total = 0;
    for (var i = 1; i < coords.length; i++) {
      var a = coords[i - 1][0].toFixed(5) + ',' + coords[i - 1][1].toFixed(5);
      var b = coords[i][0].toFixed(5) + ',' + coords[i][1].toFixed(5);
      var key = a < b ? a + '|' + b : b + '|' + a;
      var len = distance(coords[i - 1], coords[i]);
      seen[key] = (seen[key] || 0) + 1;
      keys.push(key);
      lens.push(len);
      total += len;
    }
    if (!total) return 0;
    var dup = 0;
    for (var j = 0; j < keys.length; j++) if (seen[keys[j]] > 1) dup += lens[j];
    return dup / total;
  }

  /**
   * Point le plus proche de p sur le tracé, en ne regardant que les segments
   * [lo, hi). Renvoie la distance au tracé et l'abscisse curviligne (along).
   */
  function nearestOnPath(coords, cum, p, lo, hi) {
    lo = Math.max(0, lo || 0);
    hi = Math.min(coords.length - 1, hi == null ? coords.length - 1 : hi);
    var kx = Math.cos(rad(p[0])) * 111320;
    var ky = 110574;
    var best = { dist: Infinity, index: -1, along: 0, point: coords[0] };
    for (var i = lo; i < hi; i++) {
      var a = coords[i];
      var b = coords[i + 1];
      var ax = (a[1] - p[1]) * kx, ay = (a[0] - p[0]) * ky;
      var bx = (b[1] - p[1]) * kx, by = (b[0] - p[0]) * ky;
      var dx = bx - ax, dy = by - ay;
      var len2 = dx * dx + dy * dy;
      var t = len2 ? Math.max(0, Math.min(1, -(ax * dx + ay * dy) / len2)) : 0;
      var px = ax + t * dx, py = ay + t * dy;
      var d = Math.sqrt(px * px + py * py);
      if (d < best.dist) {
        best = {
          dist: d,
          index: i,
          along: cum[i] + t * (cum[i + 1] - cum[i]),
          point: [a[0] + t * (b[0] - a[0]), a[1] + t * (b[1] - a[1])]
        };
      }
    }
    return best;
  }

  /** Premier index i tel que cum[i] >= value (recherche dichotomique). */
  function indexAt(cum, value) {
    var lo = 0, hi = cum.length - 1;
    while (lo < hi) {
      var mid = (lo + hi) >> 1;
      if (cum[mid] < value) lo = mid + 1; else hi = mid;
    }
    return lo;
  }

  /** Point situé à `along` mètres du début du tracé. */
  function pointAt(coords, cum, along) {
    if (along <= 0) return coords[0].slice();
    var total = cum[cum.length - 1];
    if (along >= total) return coords[coords.length - 1].slice();
    var i = indexAt(cum, along);
    var a = coords[i - 1], b = coords[i];
    var seg = cum[i] - cum[i - 1];
    var t = seg ? (along - cum[i - 1]) / seg : 0;
    return [a[0] + t * (b[0] - a[0]), a[1] + t * (b[1] - a[1])];
  }

  /** Tronque le tracé à `along` mètres. */
  function slicePath(coords, along) {
    var cum = cumulative(coords);
    if (along >= cum[cum.length - 1]) return coords.slice();
    var i = indexAt(cum, along);
    var out = coords.slice(0, i);
    out.push(pointAt(coords, cum, along));
    return out;
  }

  /** n points régulièrement espacés le long du tracé, avec leur abscisse. */
  function resample(coords, n) {
    var cum = cumulative(coords);
    var total = cum[cum.length - 1];
    var out = [];
    for (var k = 0; k < n; k++) {
      var along = n === 1 ? 0 : total * k / (n - 1);
      out.push({ along: along, point: pointAt(coords, cum, along) });
    }
    return out;
  }

  /** Simplification Douglas-Peucker (tolérance en mètres), pour stocker les tracés. */
  function simplify(coords, tol) {
    if (coords.length < 3) return coords.slice();
    var keep = new Uint8Array(coords.length);
    keep[0] = keep[coords.length - 1] = 1;
    var stack = [[0, coords.length - 1]];
    while (stack.length) {
      var seg = stack.pop();
      var first = seg[0], last = seg[1];
      var maxD = 0, idx = -1;
      var cum2 = [0, distance(coords[first], coords[last])];
      for (var i = first + 1; i < last; i++) {
        var d = nearestOnPath([coords[first], coords[last]], cum2, coords[i], 0, 1).dist;
        if (d > maxD) { maxD = d; idx = i; }
      }
      if (maxD > tol && idx > 0) {
        keep[idx] = 1;
        stack.push([first, idx], [idx, last]);
      }
    }
    var out = [];
    for (var j = 0; j < coords.length; j++) if (keep[j]) out.push(coords[j]);
    return out;
  }

  var DIRECTIONS = ['le nord', 'le nord-est', "l'est", 'le sud-est', 'le sud', 'le sud-ouest', "l'ouest", 'le nord-ouest'];
  /** « le nord-est »… pour un cap en degrés. */
  function compassName(b) {
    return DIRECTIONS[Math.round(((b % 360) + 360) % 360 / 45) % 8];
  }

  function centroid(coords) {
    var lat = 0, lng = 0;
    for (var i = 0; i < coords.length; i++) { lat += coords[i][0]; lng += coords[i][1]; }
    return [lat / coords.length, lng / coords.length];
  }

  return {
    distance: distance,
    destination: destination,
    bearing: bearing,
    cumulative: cumulative,
    pathLength: pathLength,
    removeBacktracks: removeBacktracks,
    overlapRatio: overlapRatio,
    nearestOnPath: nearestOnPath,
    pointAt: pointAt,
    slicePath: slicePath,
    resample: resample,
    simplify: simplify,
    compassName: compassName,
    centroid: centroid
  };
});
