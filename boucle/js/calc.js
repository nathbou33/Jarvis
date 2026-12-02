/* Lacet (web) — sports, allures et formats d'affichage */
(function (root, factory) {
  var mod = factory();
  if (typeof module === 'object' && module.exports) module.exports = mod;
  else (root.Boucle = root.Boucle || {}).calc = mod;
})(typeof self !== 'undefined' ? self : this, function () {
  'use strict';

  /**
   * unit: 'pace' = allure en min/km (course), 'speed' = vitesse en km/h.
   * min/max : vitesses plausibles (km/h) pour avertir en cas de faute de frappe.
   * splitKm : fréquence des annonces vocales.
   */
  var SPORTS = {
    walk: { id: 'walk', label: 'Marche', icon: '🚶', profile: 'foot', unit: 'speed', speedKmh: 5, min: 2, max: 9, splitKm: 1, gpx: 'walking', verb: 'marche' },
    run: { id: 'run', label: 'Course', icon: '🏃', profile: 'foot', unit: 'pace', speedKmh: 10, min: 5, max: 25, splitKm: 1, gpx: 'running', verb: 'course' },
    bike: { id: 'bike', label: 'Vélo', icon: '🚴', profile: 'bike', unit: 'speed', speedKmh: 20, min: 6, max: 50, splitKm: 5, gpx: 'cycling', verb: 'sortie vélo' }
  };

  function pad(n) { return (n < 10 ? '0' : '') + n; }

  /** Lit « 5,5 », « 5.5 » ou « 5 » ; renvoie NaN si vide/invalide. */
  function parseNumber(str) {
    if (str == null) return NaN;
    var s = String(str).trim().replace(',', '.');
    if (!s || !/^-?\d*\.?\d*$/.test(s)) return NaN;
    return parseFloat(s);
  }

  function formatDecimal(x, digits) {
    return x.toFixed(digits).replace('.', ',');
  }

  /** Secondes par km → « 5:30 ». */
  function formatPace(secPerKm) {
    if (!isFinite(secPerKm) || secPerKm <= 0) return '–:––';
    var s = Math.round(secPerKm);
    return Math.floor(s / 60) + ':' + pad(s % 60);
  }

  function paceFromSpeed(kmh) { return kmh > 0 ? 3600 / kmh : Infinity; }
  function speedFromPace(secPerKm) { return secPerKm > 0 ? 3600 / secPerKm : 0; }

  /** km/h → « 18,5 » (sans décimale inutile). */
  function formatSpeed(kmh) {
    if (!isFinite(kmh) || kmh <= 0) return '–';
    var r = Math.round(kmh * 10) / 10;
    return r % 1 === 0 ? String(r) : formatDecimal(r, 1);
  }

  /** Mètres → « 5,24 km » ou « 850 m ». */
  function formatDistance(m, digits) {
    if (!isFinite(m)) return '–';
    if (m < 1000) return Math.round(m) + ' m';
    var d = digits == null ? (m < 10000 ? 2 : 1) : digits;
    return formatDecimal(m / 1000, d) + ' km';
  }

  /** Secondes → « 1 h 05 » / « 45 min ». */
  function formatDuration(sec) {
    if (!isFinite(sec)) return '–';
    var m = Math.round(sec / 60);
    if (m < 60) return m + ' min';
    var h = Math.floor(m / 60);
    var rest = m % 60;
    return h + ' h' + (rest ? ' ' + pad(rest) : '');
  }

  /** Secondes → « 1:05:30 » ou « 05:30 ». */
  function formatClock(sec) {
    if (!isFinite(sec) || sec < 0) sec = 0;
    sec = Math.floor(sec);
    var h = Math.floor(sec / 3600);
    var m = Math.floor((sec % 3600) / 60);
    var s = sec % 60;
    return h ? h + ':' + pad(m) + ':' + pad(s) : pad(m) + ':' + pad(s);
  }

  /** Écart en secondes → « +0:23 » / « −1:05 ». */
  function formatDelta(sec) {
    if (!isFinite(sec)) return '±0:00';
    var sign = sec > 0 ? '+' : sec < 0 ? '−' : '±';
    var a = Math.round(Math.abs(sec));
    var h = Math.floor(a / 3600);
    var m = Math.floor((a % 3600) / 60);
    var s = a % 60;
    return sign + (h ? h + ':' + pad(m) : m) + ':' + pad(s);
  }

  /** Durée parlée : « 1 heure 5 minutes », « 23 secondes ». */
  function spokenDuration(sec) {
    sec = Math.round(Math.abs(sec));
    var h = Math.floor(sec / 3600), m = Math.floor((sec % 3600) / 60), s = sec % 60;
    var parts = [];
    if (h) parts.push(h + (h > 1 ? ' heures' : ' heure'));
    if (m) parts.push(m + (m > 1 ? ' minutes' : ' minute'));
    if (s && !h) parts.push(s + (s > 1 ? ' secondes' : ' seconde'));
    return parts.join(' ') || '0 seconde';
  }

  /**
   * Résout le triangle distance / durée / vitesse.
   * values: { distanceKm, durationSec, speedKmh } ; computed: le champ à recalculer.
   */
  function solve(values, computed) {
    var v = { distanceKm: values.distanceKm, durationSec: values.durationSec, speedKmh: values.speedKmh };
    if (computed === 'distance') v.distanceKm = v.speedKmh * v.durationSec / 3600;
    else if (computed === 'duration') v.durationSec = v.speedKmh > 0 ? v.distanceKm / v.speedKmh * 3600 : NaN;
    else if (computed === 'pace') v.speedKmh = v.durationSec > 0 ? v.distanceKm / (v.durationSec / 3600) : NaN;
    return v;
  }

  /** Message d'avertissement si la vitesse semble irréaliste pour le sport. */
  function plausibility(sportId, speedKmh) {
    var sp = SPORTS[sportId];
    if (!sp || !isFinite(speedKmh) || speedKmh <= 0) return 'Allure invalide.';
    if (speedKmh > sp.max) return 'Cette allure est très rapide pour la ' + sp.label.toLowerCase() + ', vérifie tes valeurs.';
    if (speedKmh < sp.min) return 'Cette allure est très lente pour la ' + sp.label.toLowerCase() + ', vérifie tes valeurs.';
    return '';
  }

  return {
    SPORTS: SPORTS,
    parseNumber: parseNumber,
    formatDecimal: formatDecimal,
    formatPace: formatPace,
    paceFromSpeed: paceFromSpeed,
    speedFromPace: speedFromPace,
    formatSpeed: formatSpeed,
    formatDistance: formatDistance,
    formatDuration: formatDuration,
    formatClock: formatClock,
    formatDelta: formatDelta,
    spokenDuration: spokenDuration,
    solve: solve,
    plausibility: plausibility
  };
});
