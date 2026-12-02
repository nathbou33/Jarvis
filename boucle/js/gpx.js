/* Lacet (web) — export GPX (parcours pour une montre/Komoot, activité pour Strava) */
(function (root, factory) {
  var mod = factory();
  if (typeof module === 'object' && module.exports) module.exports = mod;
  else (root.Boucle = root.Boucle || {}).gpx = mod;
})(typeof self !== 'undefined' ? self : this, function () {
  'use strict';

  function esc(s) {
    return String(s).replace(/[<>&'"]/g, function (c) {
      return { '<': '&lt;', '>': '&gt;', '&': '&amp;', "'": '&apos;', '"': '&quot;' }[c];
    });
  }

  function header(name, time) {
    return '<?xml version="1.0" encoding="UTF-8"?>\n' +
      '<gpx version="1.1" creator="Lacet" xmlns="http://www.topografix.com/GPX/1/1" ' +
      'xmlns:xsi="http://www.w3.org/2001/XMLSchema-instance" ' +
      'xsi:schemaLocation="http://www.topografix.com/GPX/1/1 http://www.topografix.com/GPX/1/1/gpx.xsd">\n' +
      '  <metadata><name>' + esc(name) + '</name>' + (time ? '<time>' + time + '</time>' : '') + '</metadata>\n';
  }

  /** Parcours planifié (sans horaires) : coords [[lat, lng], …]. */
  function fromRoute(name, coords) {
    var pts = coords.map(function (c) {
      return '      <trkpt lat="' + c[0].toFixed(6) + '" lon="' + c[1].toFixed(6) + '"></trkpt>';
    }).join('\n');
    return header(name) +
      '  <trk>\n    <name>' + esc(name) + '</name>\n    <trkseg>\n' + pts + '\n    </trkseg>\n  </trk>\n</gpx>\n';
  }

  /** Activité enregistrée (avec horaires) : points [{lat, lng, t, ele}], type 'running'… */
  function fromActivity(name, points, type) {
    var pts = points.map(function (p) {
      var ele = p.ele != null && isFinite(p.ele) ? '<ele>' + Number(p.ele).toFixed(1) + '</ele>' : '';
      return '      <trkpt lat="' + p.lat.toFixed(6) + '" lon="' + p.lng.toFixed(6) + '">' + ele +
        '<time>' + new Date(p.t).toISOString() + '</time></trkpt>';
    }).join('\n');
    var time = points.length ? new Date(points[0].t).toISOString() : null;
    return header(name, time) +
      '  <trk>\n    <name>' + esc(name) + '</name>\n' + (type ? '    <type>' + esc(type) + '</type>\n' : '') +
      '    <trkseg>\n' + pts + '\n    </trkseg>\n  </trk>\n</gpx>\n';
  }

  /** Nom de fichier sans caractères gênants. */
  function filename(name) {
    return (name || 'parcours').normalize('NFD').replace(/[\u0300-\u036f]/g, '')
      .replace(/[^a-zA-Z0-9]+/g, '-').replace(/^-|-$/g, '').toLowerCase() + '.gpx';
  }

  return { fromRoute: fromRoute, fromActivity: fromActivity, filename: filename };
});
