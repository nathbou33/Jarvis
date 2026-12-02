/* Lacet (web) — sauvegarde locale (réglages, parcours enregistrés, activités) */
(function (root, factory) {
  var mod = factory();
  if (typeof module === 'object' && module.exports) module.exports = mod;
  else (root.Boucle = root.Boucle || {}).store = mod;
})(typeof self !== 'undefined' ? self : this, function () {
  'use strict';

  var PREFIX = 'boucle.';
  var memory = {}; // repli si le stockage est bloqué (navigation privée…)

  function storage() {
    try { return typeof localStorage !== 'undefined' ? localStorage : null; } catch (e) { return null; }
  }

  function get(key, fallback) {
    var raw = null;
    var s = storage();
    try { raw = s ? s.getItem(PREFIX + key) : null; } catch (e) { raw = null; }
    if (raw == null) raw = memory[key];
    if (raw == null) return fallback;
    try { return JSON.parse(raw); } catch (e) { return fallback; }
  }

  /** Renvoie false si l'écriture a échoué (quota plein…). */
  function set(key, value) {
    var raw = JSON.stringify(value);
    memory[key] = raw;
    var s = storage();
    try { if (s) s.setItem(PREFIX + key, raw); return true; } catch (e) { return false; }
  }

  function remove(key) {
    delete memory[key];
    var s = storage();
    try { if (s) s.removeItem(PREFIX + key); } catch (e) { /* rien */ }
  }

  function uid() {
    return Date.now().toString(36) + Math.random().toString(36).slice(2, 7);
  }

  /** Arrondit des coordonnées à ~1 m pour alléger le stockage. */
  function compact(coords) {
    return coords.map(function (c) { return [Math.round(c[0] * 1e5) / 1e5, Math.round(c[1] * 1e5) / 1e5]; });
  }

  function list(key) { return get(key, []); }

  function add(key, item) {
    var items = list(key);
    items.unshift(item);
    return set(key, items);
  }

  function del(key, id) {
    set(key, list(key).filter(function (it) { return it.id !== id; }));
  }

  return { get: get, set: set, remove: remove, uid: uid, compact: compact, list: list, add: add, del: del };
});
