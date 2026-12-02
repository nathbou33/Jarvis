/* Lacet (web) — interface */
(function () {
  'use strict';

  var B = window.Boucle;
  var geo = B.geo, calc = B.calc, routing = B.routing, store = B.store, gpx = B.gpx, Tracker = B.Tracker;
  var SPORTS = calc.SPORTS;
  var $ = function (id) { return document.getElementById(id); };

  var PHOTON = 'https://photon.komoot.io';

  /* =========================================================
     État
     ========================================================= */
  var settings = Object.assign({ sport: 'run', type: 'loop', home: null, speeds: {}, distanceKm: 5, voice: true }, store.get('settings', {}));
  if (!SPORTS[settings.sport]) settings.sport = 'run';

  var state = {
    sport: settings.sport,
    type: settings.type === 'outback' ? 'outback' : 'loop',
    distanceKm: settings.distanceKm > 0 ? settings.distanceKm : 5,
    durationSec: NaN,
    speedKmh: settings.speeds[settings.sport] || SPORTS[settings.sport].speedKmh,
    recent: ['distance', 'pace'],  // les deux derniers champs saisis ; le troisième est calculé
    start: null,                   // { latlng, label, source }
    user: null,                    // { latlng, accuracy }
    plan: null,                    // objectif figé au moment de la génération
    variants: [],
    selected: 0,
    view: 'plan',
    generating: null,
    picking: false,
    live: null,
    summary: null
  };

  function saveSettings() { store.set('settings', settings); }

  function cssVar(name) {
    return getComputedStyle(document.documentElement).getPropertyValue(name).trim();
  }

  /* =========================================================
     Carte
     ========================================================= */
  var map = L.map('map', { zoomControl: false, attributionControl: true }).setView([46.6, 2.4], 6);
  var OSM = '© <a href="https://www.openstreetmap.org/copyright">contributeurs OpenStreetMap</a>';
  // Fonds de carte gratuits et sans clé d'API, hébergés par OpenStreetMap France.
  var BASEMAPS = {
    plan: L.tileLayer('https://{s}.tile.openstreetmap.fr/osmfr/{z}/{x}/{y}.png', {
      maxZoom: 20, subdomains: 'abc', attribution: OSM + ' · tuiles <a href="https://www.openstreetmap.fr">OSM France</a>'
    }),
    cyclo: L.tileLayer('https://{s}.tile-cyclosm.openstreetmap.fr/cyclosm/{z}/{x}/{y}.png', {
      maxZoom: 20, subdomains: 'abc', attribution: OSM + ' · <a href="https://www.cyclosm.org">CyclOSM</a>'
    })
  };
  var basemap = BASEMAPS[settings.basemap] ? settings.basemap : 'plan';
  BASEMAPS[basemap].addTo(map);
  map.attributionControl.setPrefix('<a href="https://leafletjs.com">Leaflet</a>');

  function toggleBasemap() {
    map.removeLayer(BASEMAPS[basemap]);
    basemap = basemap === 'plan' ? 'cyclo' : 'plan';
    BASEMAPS[basemap].addTo(map);
    settings.basemap = basemap;
    saveSettings();
    toast(basemap === 'cyclo' ? 'Fond CyclOSM : pistes cyclables et chemins en évidence.' : 'Fond de carte standard.');
  }
  if (matchMedia('(pointer: fine)').matches) L.control.zoom({ position: 'bottomright' }).addTo(map);

  var layers = {
    routes: L.layerGroup().addTo(map),
    marks: L.layerGroup().addTo(map),
    track: null,
    start: null,
    user: null,
    accuracy: null,
    hover: null
  };

  function icon(html, size) {
    return L.divIcon({ className: '', html: html, iconSize: [size, size], iconAnchor: [size / 2, size / 2] });
  }
  var ICONS = {
    start: icon('<div class="mk-start"><svg><use href="#i-flag"/></svg></div>', 30),
    home: icon('<div class="mk-start"><svg><use href="#i-home"/></svg></div>', 30),
    user: icon('<div class="mk-user"></div>', 18),
    hover: icon('<div class="mk-hover"></div>', 14)
  };

  /** Zone de carte visible (hors panneau), pour cadrer les tracés. */
  function mapPadding() {
    var r = $('sheet').getBoundingClientRect();
    if (window.innerWidth >= 860) return { tl: [r.right + 32, 90], br: [48, 48] };
    return { tl: [28, 80], br: [28, Math.max(40, window.innerHeight - r.top + 24)] };
  }

  function fitTo(bounds, maxZoom) {
    var p = mapPadding();
    map.fitBounds(bounds, { paddingTopLeft: p.tl, paddingBottomRight: p.br, maxZoom: maxZoom || 16, animate: true });
  }

  /** Cadre la zone que couvrira un parcours de la distance visée. */
  function fitAroundStart() {
    if (!state.start) return;
    var size = Math.max(1200, (state.distanceKm || 5) * 1000 / 1.9);
    fitTo(L.latLng(state.start.latlng).toBounds(size), 16);
  }

  /** Centre la carte sur un point en tenant compte du panneau. */
  function panToVisible(latlng, zoom) {
    var p = mapPadding();
    var z = zoom || map.getZoom();
    var size = map.getSize();
    var offX = (p.tl[0] - p.br[0]) / 2;
    var offY = (p.tl[1] - p.br[1]) / 2;
    var pt = map.project(latlng, z).subtract([offX, offY]);
    var center = map.unproject(pt, z);
    if (size.x) map.setView(center, z, { animate: true });
  }

  /* =========================================================
     Notifications
     ========================================================= */
  var toastTimer = null;
  function toast(message, opts) {
    opts = opts || {};
    var el = $('toast');
    el.className = 'toast' + (opts.type === 'error' ? ' error' : '');
    el.textContent = '';
    var span = document.createElement('span');
    span.textContent = message;
    el.appendChild(span);
    (opts.actions || []).forEach(function (a) {
      var b = document.createElement('button');
      b.type = 'button';
      b.textContent = a.label;
      b.addEventListener('click', function () { hideToast(); a.fn(); });
      el.appendChild(b);
    });
    el.hidden = false;
    clearTimeout(toastTimer);
    if (opts.duration !== 0) toastTimer = setTimeout(hideToast, opts.duration || (opts.type === 'error' ? 6000 : 3500));
  }
  function hideToast() { $('toast').hidden = true; }

  /* =========================================================
     Vues
     ========================================================= */
  function setView(name) {
    ['plan', 'results', 'live', 'summary'].forEach(function (v) { $('view-' + v).hidden = v !== name; });
    state.view = name;
    $('sheet').classList.remove('collapsed');
    $('sheet').scrollTop = 0;
    if (layers.start) {
      if (name === 'plan') layers.start.dragging.enable(); else layers.start.dragging.disable();
    }
    $('btn-library').hidden = name === 'live';
  }

  $('sheet-handle').addEventListener('click', function () {
    $('sheet').classList.toggle('collapsed');
  });

  /* =========================================================
     Départ
     ========================================================= */
  var reverseToken = 0;

  function setStart(latlng, label, source, opts) {
    opts = opts || {};
    latlng = [latlng[0], latlng[1]];
    state.start = { latlng: latlng, label: label || 'Point sur la carte', source: source };
    var ic = source === 'home' ? ICONS.home : ICONS.start;
    if (!layers.start) {
      layers.start = L.marker(latlng, { icon: ic, draggable: true, keyboard: false, zIndexOffset: 1000, title: 'Départ (déplaçable)' }).addTo(map);
      layers.start.on('dragend', function () {
        var ll = layers.start.getLatLng();
        setStart([ll.lat, ll.lng], null, 'pick');
      });
    } else {
      layers.start.setLatLng(latlng).setIcon(ic);
    }
    if (state.view !== 'plan') layers.start.dragging.disable();
    renderStart();
    if (!label) {
      var token = ++reverseToken;
      $('start-name').textContent = 'Point sur la carte';
      reverseGeocode(latlng).then(function (name) {
        if (token !== reverseToken || !name || !state.start) return;
        state.start.label = name;
        renderStart();
      }, function () { /* on garde « Point sur la carte » */ });
    } else if (source === 'gps') {
      var t2 = ++reverseToken;
      reverseGeocode(latlng).then(function (name) {
        if (t2 !== reverseToken || !name || !state.start || state.start.source !== 'gps') return;
        state.start.label = 'Ma position · ' + name;
        renderStart();
      }, function () {});
    }
    if (opts.fit !== false) fitAroundStart();
  }

  function renderStart() {
    $('start-name').textContent = state.start ? state.start.label : 'Choisis un point de départ';
    var homeChip = document.querySelector('[data-start="home"]');
    homeChip.disabled = !settings.home;
    homeChip.title = settings.home ? '' : 'Aucun domicile enregistré';
    var setHome = $('btn-set-home');
    var isHome = settings.home && state.start && geo.distance(settings.home.latlng, state.start.latlng) < 5;
    setHome.disabled = !state.start || !!isHome;
    setHome.textContent = isHome ? 'Ce départ est ton domicile' : 'Définir ce départ comme domicile';
  }

  function placeLabel(p) {
    var main;
    if (p.housenumber && p.street) main = p.housenumber + ' ' + p.street;
    else main = p.name || p.street || '';
    var city = p.city || p.town || p.village || p.district || p.county || '';
    if (main && city && main !== city) return main + ', ' + city;
    return main || city || 'Point sur la carte';
  }

  function reverseGeocode(latlng) {
    return fetch(PHOTON + '/reverse?lat=' + latlng[0].toFixed(6) + '&lon=' + latlng[1].toFixed(6) + '&lang=fr&limit=1')
      .then(function (r) { if (!r.ok) throw new Error(r.status); return r.json(); })
      .then(function (d) { var f = d.features && d.features[0]; return f ? placeLabel(f.properties) : null; });
  }

  function locate() {
    return new Promise(function (resolve, reject) {
      if (!navigator.geolocation) {
        reject(new Error('La géolocalisation n’est pas disponible sur cet appareil. Choisis un départ sur la carte.'));
        return;
      }
      navigator.geolocation.getCurrentPosition(function (pos) {
        var r = { latlng: [pos.coords.latitude, pos.coords.longitude], accuracy: pos.coords.accuracy };
        showUser(r.latlng, r.accuracy);
        resolve(r);
      }, function (err) {
        var msg = err.code === 1
          ? 'Autorise l’accès à ta position, ou choisis un départ sur la carte.'
          : err.code === 3 ? 'La localisation prend trop de temps. Réessaie ou choisis un départ sur la carte.'
            : 'Position introuvable pour le moment. Choisis un départ sur la carte.';
        reject(new Error(msg));
      }, { enableHighAccuracy: true, timeout: 15000, maximumAge: 20000 });
    });
  }

  function showUser(latlng, accuracy) {
    state.user = { latlng: latlng, accuracy: accuracy };
    if (!layers.user) {
      layers.accuracy = L.circle(latlng, { radius: accuracy || 0, color: cssVar('--user'), weight: 1, opacity: .4, fillOpacity: .08, interactive: false }).addTo(map);
      layers.user = L.marker(latlng, { icon: ICONS.user, interactive: false, keyboard: false, zIndexOffset: 900 }).addTo(map);
    } else {
      layers.user.setLatLng(latlng);
      layers.accuracy.setLatLng(latlng).setRadius(accuracy || 0);
    }
  }

  function useGps() {
    $('start-name').textContent = 'Recherche de ta position…';
    return locate().then(function (r) {
      setStart(r.latlng, 'Ma position', 'gps');
    }, function (err) {
      renderStart();
      toast(err.message, { type: 'error' });
      openStartPanel(true);
    });
  }

  function openStartPanel(open) {
    var panel = $('start-panel');
    var show = open == null ? panel.hidden : open;
    panel.hidden = !show;
    $('btn-start-edit').setAttribute('aria-expanded', String(show));
    $('btn-start-edit').textContent = show ? 'Fermer' : 'Changer';
    if (!show) closeSearchResults();
  }

  function startPicking() {
    state.picking = true;
    $('pick-banner').hidden = false;
    $('sheet').classList.add('collapsed');
    map.getContainer().style.cursor = 'crosshair';
  }
  function stopPicking() {
    state.picking = false;
    $('pick-banner').hidden = true;
    $('sheet').classList.remove('collapsed');
    map.getContainer().style.cursor = '';
  }

  $('btn-start-edit').addEventListener('click', function () { openStartPanel(); });
  $('btn-pick-cancel').addEventListener('click', stopPicking);

  document.querySelectorAll('[data-start]').forEach(function (b) {
    b.addEventListener('click', function () {
      var kind = b.getAttribute('data-start');
      if (kind === 'gps') { useGps(); openStartPanel(false); }
      else if (kind === 'home' && settings.home) { setStart(settings.home.latlng, 'Domicile', 'home'); openStartPanel(false); }
      else if (kind === 'pick') startPicking();
    });
  });

  $('btn-set-home').addEventListener('click', function () {
    if (!state.start) return;
    settings.home = { latlng: state.start.latlng };
    saveSettings();
    setStart(state.start.latlng, 'Domicile', 'home', { fit: false });
    toast('Domicile enregistré : tes prochains parcours partiront d’ici.');
  });

  map.on('click', function (e) {
    if (!state.picking) return;
    stopPicking();
    openStartPanel(false);
    setStart([e.latlng.lat, e.latlng.lng], null, 'pick');
  });
  // appui long (mobile) ou clic droit : déplacer le départ
  map.on('contextmenu', function (e) {
    if (state.view !== 'plan') return;
    if (state.picking) stopPicking();
    setStart([e.latlng.lat, e.latlng.lng], null, 'pick', { fit: false });
    toast('Départ déplacé ici.');
  });

  /* ---------- Recherche d'adresse (Photon / OpenStreetMap) ---------- */
  var searchTimer = null, searchToken = 0, searchHits = [];
  var searchInput = $('search-input');

  function closeSearchResults() { $('search-results').hidden = true; }

  searchInput.addEventListener('input', function () {
    clearTimeout(searchTimer);
    var q = searchInput.value.trim();
    if (q.length < 3) { closeSearchResults(); return; }
    searchTimer = setTimeout(function () { runSearch(q); }, 350);
  });
  searchInput.addEventListener('keydown', function (e) {
    if (e.key === 'Enter') {
      e.preventDefault();
      if (searchHits.length) chooseHit(searchHits[0]);
      else if (searchInput.value.trim().length >= 3) runSearch(searchInput.value.trim());
    } else if (e.key === 'Escape') closeSearchResults();
  });

  function runSearch(q) {
    var token = ++searchToken;
    var c = state.start ? state.start.latlng : [map.getCenter().lat, map.getCenter().lng];
    var url = PHOTON + '/api/?q=' + encodeURIComponent(q) + '&limit=6&lang=fr&lat=' + c[0].toFixed(4) + '&lon=' + c[1].toFixed(4);
    fetch(url).then(function (r) { if (!r.ok) throw new Error(r.status); return r.json(); }).then(function (d) {
      if (token !== searchToken) return;
      var seen = {};
      searchHits = (d.features || []).map(function (f) {
        var p = f.properties;
        var sub = [p.postcode, p.city || p.town || p.village, p.country].filter(Boolean).join(' · ');
        var main = p.housenumber && p.street ? p.housenumber + ' ' + p.street : (p.name || p.street || p.city || q);
        return { latlng: [f.geometry.coordinates[1], f.geometry.coordinates[0]], main: main, sub: sub, label: placeLabel(p) };
      }).filter(function (h) {
        // Photon renvoie parfois le même lieu plusieurs fois (nœud, voie, zone…)
        var key = h.main + '|' + h.sub;
        if (seen[key]) return false;
        seen[key] = true;
        return true;
      });
      renderHits();
    }).catch(function () {
      if (token !== searchToken) return;
      searchHits = [];
      renderHits('Recherche indisponible pour le moment.');
    });
  }

  function renderHits(errorText) {
    var ul = $('search-results');
    ul.textContent = '';
    if (!searchHits.length) {
      var li = document.createElement('li');
      li.className = 'empty';
      li.textContent = errorText || 'Aucun résultat.';
      ul.appendChild(li);
    }
    searchHits.forEach(function (h) {
      var li = document.createElement('li');
      var b = document.createElement('button');
      b.type = 'button';
      b.setAttribute('role', 'option');
      var strong = document.createElement('span');
      strong.textContent = h.main;
      var small = document.createElement('small');
      small.textContent = h.sub;
      b.appendChild(strong);
      b.appendChild(small);
      b.addEventListener('click', function () { chooseHit(h); });
      li.appendChild(b);
      ul.appendChild(li);
    });
    ul.hidden = false;
  }

  function chooseHit(h) {
    searchInput.value = '';
    searchHits = [];
    closeSearchResults();
    openStartPanel(false);
    searchInput.blur();
    setStart(h.latlng, h.label, 'search');
  }

  /* =========================================================
     Objectif : sport, distance, durée, allure
     ========================================================= */
  var inputs = {
    distance: $('in-distance'),
    durH: $('in-dur-h'),
    durM: $('in-dur-m'),
    paceMin: $('in-pace-min'),
    paceSec: $('in-pace-sec'),
    speed: $('in-speed')
  };
  var FIELD_OF = {
    'in-distance': 'distance', 'in-dur-h': 'duration', 'in-dur-m': 'duration',
    'in-pace-min': 'pace', 'in-pace-sec': 'pace', 'in-speed': 'pace'
  };

  function pad2(n) { return (n < 10 ? '0' : '') + n; }

  /** Ajuste la largeur d'un champ à son contenu (chiffres à chasse fixe). */
  function autosize(el) {
    var commas = (el.value.match(/[,.]/g) || []).length;
    var digits = Math.max(1, el.value.length - commas);
    el.style.width = (digits + commas * 0.45 + 0.3) + 'ch';
  }

  function computedField() {
    return ['distance', 'duration', 'pace'].filter(function (f) { return state.recent.indexOf(f) < 0; })[0];
  }

  function readField(field) {
    var sp = SPORTS[state.sport];
    if (field === 'distance') return calc.parseNumber(inputs.distance.value);
    if (field === 'duration') {
      var h = calc.parseNumber(inputs.durH.value), m = calc.parseNumber(inputs.durM.value);
      if (isNaN(h) && isNaN(m)) return NaN;
      return (h || 0) * 3600 + (m || 0) * 60;
    }
    if (sp.unit === 'pace') {
      var pm = calc.parseNumber(inputs.paceMin.value), ps = calc.parseNumber(inputs.paceSec.value);
      if (isNaN(pm) && isNaN(ps)) return NaN;
      var spk = (pm || 0) * 60 + (ps || 0);
      return spk > 0 ? calc.speedFromPace(spk) : NaN;
    }
    return calc.parseNumber(inputs.speed.value);
  }

  function recompute() {
    var r = calc.solve({ distanceKm: state.distanceKm, durationSec: state.durationSec, speedKmh: state.speedKmh }, computedField());
    state.distanceKm = r.distanceKm;
    state.durationSec = r.durationSec;
    state.speedKmh = r.speedKmh;
  }

  function formatKmInput(km) {
    if (!isFinite(km) || km <= 0) return '';
    var r = km >= 20 ? Math.round(km * 10) / 10 : Math.round(km * 100) / 100;
    return String(r).replace('.', ',');
  }

  /** Affiche les valeurs ; `skip` = champ en cours de saisie, qu'on ne réécrit pas. */
  function renderTargets(skip) {
    var sp = SPORTS[state.sport];
    var computed = computedField();
    document.querySelectorAll('.target').forEach(function (el) {
      el.classList.toggle('is-auto', el.getAttribute('data-field') === computed);
    });

    if (skip !== 'distance') inputs.distance.value = formatKmInput(state.distanceKm);
    if (skip !== 'duration') {
      if (isFinite(state.durationSec) && state.durationSec > 0) {
        var totalMin = Math.round(state.durationSec / 60);
        inputs.durH.value = String(Math.floor(totalMin / 60));
        inputs.durM.value = pad2(totalMin % 60);
      } else { inputs.durH.value = ''; inputs.durM.value = ''; }
    }
    var paceMode = sp.unit === 'pace';
    $('pace-pace').hidden = !paceMode;
    $('pace-speed').hidden = paceMode;
    $('pace-label').textContent = paceMode ? 'Allure' : 'Vitesse';
    $('pace-label').parentNode.setAttribute('for', paceMode ? 'in-pace-min' : 'in-speed');
    if (skip !== 'pace') {
      if (isFinite(state.speedKmh) && state.speedKmh > 0) {
        var spk = Math.round(calc.paceFromSpeed(state.speedKmh));
        inputs.paceMin.value = String(Math.floor(spk / 60));
        inputs.paceSec.value = pad2(spk % 60);
        inputs.speed.value = calc.formatSpeed(state.speedKmh);
      } else { inputs.paceMin.value = ''; inputs.paceSec.value = ''; inputs.speed.value = ''; }
    }
    $('pace-alt').textContent = isFinite(state.speedKmh) && state.speedKmh > 0
      ? (paceMode ? '≈ ' + calc.formatSpeed(state.speedKmh) + ' km/h' : '≈ ' + calc.formatPace(calc.paceFromSpeed(state.speedKmh)) + ' /km')
      : '';

    var warn = '';
    if (!(state.distanceKm > 0) || !(state.durationSec > 0) || !(state.speedKmh > 0)) {
      warn = computed === 'distance' ? 'Indique une durée et une allure.' : computed === 'duration' ? 'Indique une distance et une allure.' : 'Indique une distance et une durée.';
    } else {
      warn = calc.plausibility(state.sport, state.speedKmh);
    }
    $('targets-warn').textContent = warn;
    $('targets-warn').hidden = !warn;

    Object.keys(inputs).forEach(function (k) { autosize(inputs[k]); });

    if (state.distanceKm > 0) settings.distanceKm = Math.round(state.distanceKm * 100) / 100;
    if (state.speedKmh > 0 && computed !== 'pace') settings.speeds[state.sport] = state.speedKmh;
    saveSettings();
  }

  Object.keys(inputs).forEach(function (k) {
    var el = inputs[k];
    var decimal = el.getAttribute('inputmode') === 'decimal';
    el.addEventListener('input', function () {
      var clean = decimal ? el.value.replace(/[^\d.,]/g, '').replace('.', ',') : el.value.replace(/\D/g, '');
      if (clean !== el.value) el.value = clean;
      autosize(el);
      var field = FIELD_OF[el.id];
      var v = readField(field);
      if (field === 'distance') state.distanceKm = v;
      else if (field === 'duration') state.durationSec = v;
      else state.speedKmh = v;
      if (state.recent[0] !== field) state.recent = [field, state.recent[0]];
      recompute();
      renderTargets(field);
    });
    el.addEventListener('focus', function () { el.select(); });
    el.addEventListener('blur', function () { renderTargets(); });
  });

  function setSport(id) {
    state.sport = id;
    settings.sport = id;
    state.speedKmh = settings.speeds[id] || SPORTS[id].speedKmh;
    var keep = state.recent.filter(function (f) { return f !== 'pace'; })[0] || 'distance';
    state.recent = ['pace', keep];
    recompute();
    document.querySelectorAll('#sport-seg [data-sport]').forEach(function (b) {
      b.setAttribute('aria-checked', String(b.getAttribute('data-sport') === id));
    });
    renderTargets();
  }

  function setType(t) {
    state.type = t;
    settings.type = t;
    saveSettings();
    document.querySelectorAll('#type-seg [data-type]').forEach(function (b) {
      b.setAttribute('aria-checked', String(b.getAttribute('data-type') === t));
    });
  }

  document.querySelectorAll('#sport-seg [data-sport]').forEach(function (b) {
    b.addEventListener('click', function () { setSport(b.getAttribute('data-sport')); });
  });
  document.querySelectorAll('#type-seg [data-type]').forEach(function (b) {
    b.addEventListener('click', function () { setType(b.getAttribute('data-type')); });
  });

  /* =========================================================
     Génération des parcours
     ========================================================= */
  function setGenerating(on, p) {
    var btn = $('btn-generate');
    btn.classList.toggle('loading', on);
    btn.disabled = on;
    btn.querySelector('.btn-label').textContent = on ? 'Calcul des parcours…' : 'Tracer mes parcours';
    btn.style.setProperty('--p', on ? String(p || 0.05) : '0');
  }

  function generate() {
    if (!state.start) {
      toast('Choisis d’abord un point de départ.', { type: 'error' });
      openStartPanel(true);
      return;
    }
    var km = state.distanceKm;
    var maxKm = state.sport === 'bike' ? 200 : 60;
    if (!(state.speedKmh > 0) || !(km > 0)) { toast($('targets-warn').textContent || 'Objectif incomplet.', { type: 'error' }); return; }
    if (km < 0.5) { toast('Distance trop courte : 500 m minimum.', { type: 'error' }); return; }
    if (km > maxKm) { toast('Distance trop longue : ' + maxKm + ' km maximum pour ce sport.', { type: 'error' }); return; }

    if (state.generating) state.generating.abort();
    var ctrl = new AbortController();
    state.generating = ctrl;
    state.plan = { sport: state.sport, type: state.type, distanceKm: km, speedKmh: state.speedKmh };
    setGenerating(true, 0.05);

    routing.generate({
      start: state.start.latlng,
      target: km * 1000,
      profile: SPORTS[state.sport].profile,
      type: state.type,
      count: 3,
      signal: ctrl.signal,
      onProgress: function (p) { if (state.generating === ctrl) setGenerating(true, p); }
    }).then(function (variants) {
      if (state.generating !== ctrl) return;
      setGenerating(true, 1);
      showVariants(variants, { title: state.type === 'loop' ? 'Boucles proposées' : 'Allers-retours proposés' });
    }).catch(function (err) {
      if (err && err.name === 'AbortError') return;
      toast((err && err.message) || 'Impossible de calculer un parcours.', { type: 'error' });
    }).then(function () {
      if (state.generating === ctrl) { state.generating = null; setGenerating(false); }
    });
  }

  $('btn-generate').addEventListener('click', generate);
  $('btn-regen').addEventListener('click', function () {
    setView('plan');
    clearRoutes();
    generate();
  });
  $('btn-back').addEventListener('click', function () {
    clearRoutes();
    setView('plan');
    fitAroundStart();
  });

  function showVariants(variants, opts) {
    state.variants = variants.map(function (v, i) {
      v.letter = String.fromCharCode(65 + i);
      if (v.elevation === undefined) v.elevation = null;
      return v;
    });
    state.selected = 0;
    var plan = state.plan;
    var sp = SPORTS[plan.sport];
    $('results-title').textContent = opts.title;
    $('results-sub').textContent = sp.icon + ' ' + sp.label + ' · objectif ' + calc.formatDistance(plan.distanceKm * 1000, 1) + ' · ' +
      (sp.unit === 'pace' ? calc.formatPace(calc.paceFromSpeed(plan.speedKmh)) + ' /km' : calc.formatSpeed(plan.speedKmh) + ' km/h');
    $('btn-regen').hidden = !!opts.saved;
    setView('results');
    renderVariants();
    renderElevation();
    drawRoutes();
    requestAnimationFrame(function () {
      var b = L.latLngBounds([]);
      state.variants.forEach(function (v) { b.extend(v.coords); });
      fitTo(b);
    });
    loadElevations();
  }

  function selectedVariant() { return state.variants[state.selected]; }

  function estDuration(v) { return v.distance / 1000 / state.plan.speedKmh * 3600; }

  function renderVariants() {
    var box = $('variants');
    box.textContent = '';
    state.variants.forEach(function (v, i) {
      var b = document.createElement('button');
      b.type = 'button';
      b.className = 'variant';
      b.setAttribute('role', 'radio');
      b.setAttribute('aria-checked', String(i === state.selected));
      var gain = v.elevation ? '↗ ' + v.elevation.gain + ' m' : v.elevation === null ? '↗ …' : '';
      var dir = v.type === 'outback' ? 'aller-retour vers ' + geo.compassName(v.heading) : 'boucle vers ' + geo.compassName(v.heading);
      b.innerHTML =
        '<span class="variant-head"><span class="variant-letter"></span><span class="variant-name"></span></span>' +
        '<strong class="variant-dist"></strong>' +
        '<span class="variant-meta"><span class="v-time"></span><span class="v-gain"></span></span>' +
        '<span class="variant-dir"></span>';
      b.querySelector('.variant-letter').textContent = v.letter;
      b.querySelector('.variant-name').textContent = v.name || 'Parcours ' + v.letter;
      b.querySelector('.variant-dist').textContent = calc.formatDistance(v.distance, 1);
      b.querySelector('.v-time').textContent = '⏱ ' + calc.formatDuration(estDuration(v));
      b.querySelector('.v-gain').textContent = gain;
      b.querySelector('.variant-dir').textContent = dir;
      b.addEventListener('click', function () { selectVariant(i); });
      box.appendChild(b);
    });
  }

  function selectVariant(i) {
    if (i === state.selected) return;
    state.selected = i;
    renderVariants();
    renderElevation();
    drawRoutes();
    var card = $('variants').children[i];
    if (card && card.scrollIntoView) card.scrollIntoView({ behavior: 'smooth', inline: 'nearest', block: 'nearest' });
  }

  function clearRoutes() {
    layers.routes.clearLayers();
    layers.marks.clearLayers();
    hideHover();
  }

  map.on('zoomend', function () {
    var v = selectedVariant();
    if (v && (state.view === 'results' || state.view === 'live')) drawMarks(v);
  });

  function drawRoutes(onlySelected) {
    clearRoutes();
    var accent = cssVar('--accent');
    var alt = cssVar('--route-alt');
    state.variants.forEach(function (v, i) {
      if (i === state.selected || onlySelected) return;
      L.polyline(v.coords, { color: '#ffffff', weight: 8, opacity: 0.85, interactive: false }).addTo(layers.routes);
      L.polyline(v.coords, { color: alt, weight: 4.5, opacity: 0.95, interactive: false }).addTo(layers.routes);
      // zone de clic plus large que le trait
      L.polyline(v.coords, { color: '#000', weight: 22, opacity: 0, className: 'route-hit' })
        .on('click', function () { selectVariant(i); })
        .addTo(layers.routes);
    });
    var v = selectedVariant();
    if (!v) return;
    L.polyline(v.coords, { color: '#ffffff', weight: 10, opacity: 0.95, interactive: false }).addTo(layers.routes);
    L.polyline(v.coords, { color: accent, weight: 6, opacity: 1, interactive: false }).addTo(layers.routes);
    drawMarks(v);
  }

  /** Espacement des bornes kilométriques : au moins ~48 px entre deux bornes à l'écran. */
  function markStep(lat) {
    var mpp = 40075016.686 * Math.cos(lat * Math.PI / 180) / Math.pow(2, map.getZoom() + 8);
    var steps = [1, 2, 5, 10, 20, 50];
    for (var i = 0; i < steps.length; i++) if (steps[i] * 1000 / mpp >= 48) return steps[i] * 1000;
    return 100000;
  }

  /** Bornes kilométriques et flèches de sens sur le parcours sélectionné. */
  function drawMarks(v) {
    layers.marks.clearLayers();
    var cum = geo.cumulative(v.coords);
    var total = cum[cum.length - 1];
    var step = markStep(v.coords[0][0]);
    for (var d = step; d < total - step * 0.15; d += step) {
      var p = geo.pointAt(v.coords, cum, d);
      L.marker(p, {
        icon: icon('<div class="mk-km">' + Math.round(d / 1000) + '</div>', 22),
        interactive: false, keyboard: false, zIndexOffset: 500
      }).addTo(layers.marks);
    }
    var arrowsAt = [Math.min(250, total * 0.06)];
    for (var a = step / 2; a < total - step * 0.3; a += step) arrowsAt.push(a);
    arrowsAt.forEach(function (along) {
      var p1 = geo.pointAt(v.coords, cum, along);
      var p2 = geo.pointAt(v.coords, cum, Math.min(total, along + 25));
      if (geo.distance(p1, p2) < 2) return;
      var deg = geo.bearing(p1, p2);
      L.marker(p1, {
        icon: icon('<div class="mk-arrow" style="transform:rotate(' + deg.toFixed(0) + 'deg)"><svg><use href="#i-chev"/></svg></div>', 22),
        interactive: false, keyboard: false, zIndexOffset: 400
      }).addTo(layers.marks);
    });
  }

  /* ---------- Dénivelé ---------- */
  function loadElevations() {
    var batch = state.variants;
    batch.forEach(function (v, i) {
      if (v.elevation) return;
      setTimeout(function () {
        if (state.variants !== batch) return;
        routing.elevation(v.coords).then(function (e) {
          v.elevation = e;
        }, function () {
          v.elevation = false;
        }).then(function () {
          if (state.variants !== batch || state.view !== 'results') return;
          renderVariants();
          if (i === state.selected) renderElevation();
        });
      }, i * 350);
    });
  }

  var elevGeom = null;
  function renderElevation() {
    var v = selectedVariant();
    var box = $('elev-chart');
    var info = $('elev-info');
    elevGeom = null;
    if (!v || v.elevation === null) { box.innerHTML = '<div class="skeleton"></div>'; info.textContent = ''; return; }
    if (v.elevation === false) { box.innerHTML = '<div class="elev-empty">Profil indisponible</div>'; info.textContent = ''; return; }
    var e = v.elevation;
    info.textContent = 'D+ ' + e.gain + ' m · D− ' + e.loss + ' m · ' + Math.round(e.min) + '–' + Math.round(e.max) + ' m';
    var w = box.clientWidth || 320, h = box.clientHeight || 84;
    var top = 16, bottom = 4;
    var range = Math.max(30, e.max - e.min);
    var lo = (e.min + e.max) / 2 - range / 2 - range * 0.08;
    var hi = lo + range * 1.16;
    var total = e.samples[e.samples.length - 1].along || 1;
    function x(along) { return along / total * w; }
    function y(ele) { return top + (1 - (ele - lo) / (hi - lo)) * (h - top - bottom); }
    var line = e.samples.map(function (s, i) { return (i ? 'L' : 'M') + x(s.along).toFixed(1) + ' ' + y(s.ele).toFixed(1); }).join('');
    var area = line + 'L' + w + ' ' + h + 'L0 ' + h + 'Z';
    box.innerHTML = '<svg viewBox="0 0 ' + w + ' ' + h + '" preserveAspectRatio="none" role="img" aria-label="Profil altimétrique">' +
      '<path class="area" d="' + area + '"/><path class="line" d="' + line + '"/>' +
      '<line class="cursor" x1="0" x2="0" y1="0" y2="' + h + '" visibility="hidden"/></svg>' +
      '<div class="elev-tip" hidden></div>';
    elevGeom = { w: w, total: total, samples: e.samples, v: v, cum: geo.cumulative(v.coords) };
  }

  function elevPointer(ev) {
    if (!elevGeom) return;
    var box = $('elev-chart');
    var rect = box.getBoundingClientRect();
    var px = Math.max(0, Math.min(rect.width, ev.clientX - rect.left));
    var along = px / rect.width * elevGeom.total;
    var s = elevGeom.samples;
    var k = Math.min(s.length - 1, Math.round(along / elevGeom.total * (s.length - 1)));
    var cursor = box.querySelector('.cursor');
    var tip = box.querySelector('.elev-tip');
    var sx = px / rect.width * elevGeom.w;
    cursor.setAttribute('x1', sx);
    cursor.setAttribute('x2', sx);
    cursor.setAttribute('visibility', 'visible');
    tip.hidden = false;
    tip.textContent = calc.formatDistance(along, 1) + ' · ' + Math.round(s[k].ele) + ' m';
    tip.style.left = Math.max(40, Math.min(rect.width - 40, px)) + 'px';
    var p = geo.pointAt(elevGeom.v.coords, elevGeom.cum, along);
    if (!layers.hover) layers.hover = L.marker(p, { icon: ICONS.hover, interactive: false, keyboard: false, zIndexOffset: 1200 }).addTo(map);
    else layers.hover.setLatLng(p);
  }
  function hideHover() {
    if (layers.hover) { map.removeLayer(layers.hover); layers.hover = null; }
    var box = $('elev-chart');
    var c = box.querySelector('.cursor');
    if (c) c.setAttribute('visibility', 'hidden');
    var tip = box.querySelector('.elev-tip');
    if (tip) tip.hidden = true;
  }
  $('elev-chart').addEventListener('pointermove', elevPointer);
  $('elev-chart').addEventListener('pointerdown', elevPointer);
  $('elev-chart').addEventListener('pointerleave', hideHover);
  $('elev-chart').addEventListener('pointercancel', hideHover);

  var resizeTimer = null;
  window.addEventListener('resize', function () {
    clearTimeout(resizeTimer);
    resizeTimer = setTimeout(function () { if (state.view === 'results') renderElevation(); }, 150);
  });

  /* ---------- Enregistrer / exporter ---------- */
  function routeName(v) {
    var sp = SPORTS[state.plan.sport];
    return sp.label + ' ' + calc.formatDistance(v.distance, 1) + ' vers ' + geo.compassName(v.heading);
  }

  $('btn-save').addEventListener('click', function () {
    var v = selectedVariant();
    if (!v) return;
    if (v.savedId) { toast('Ce parcours est déjà dans « Mes parcours ».'); return; }
    var item = {
      id: store.uid(),
      name: routeName(v),
      sport: state.plan.sport,
      type: v.type || state.plan.type,
      speedKmh: state.plan.speedKmh,
      distance: v.distance,
      heading: v.heading,
      coords: store.compact(geo.simplify(v.coords, 1.5)),
      elevation: v.elevation ? { gain: v.elevation.gain, loss: v.elevation.loss, min: v.elevation.min, max: v.elevation.max, samples: v.elevation.samples } : null,
      createdAt: Date.now()
    };
    if (!store.add('routes', item)) { toast('Stockage plein : supprime d’anciens parcours.', { type: 'error' }); return; }
    v.savedId = item.id;
    toast('Parcours enregistré dans « Mes parcours ».', { actions: [{ label: 'Voir', fn: function () { openLibrary('routes'); } }] });
  });

  $('btn-gpx').addEventListener('click', function () {
    var v = selectedVariant();
    if (!v) return;
    var name = routeName(v);
    shareFile(gpx.filename(name), gpx.fromRoute(name, v.coords));
  });

  function shareFile(filename, text) {
    var type = 'application/gpx+xml';
    var blob = new Blob([text], { type: type });
    var coarse = matchMedia('(pointer: coarse)').matches;
    try {
      var file = new File([blob], filename, { type: type });
      if (coarse && navigator.canShare && navigator.canShare({ files: [file] })) {
        navigator.share({ files: [file], title: filename }).catch(function () {});
        return;
      }
    } catch (e) { /* repli : téléchargement */ }
    var a = document.createElement('a');
    a.href = URL.createObjectURL(blob);
    a.download = filename;
    document.body.appendChild(a);
    a.click();
    setTimeout(function () { URL.revokeObjectURL(a.href); a.remove(); }, 1500);
  }

  /* =========================================================
     Suivi en direct
     ========================================================= */
  var TRACK_COLOR = '#ff6b2c';

  function speak(text) {
    if (!settings.voice || !('speechSynthesis' in window)) return;
    try {
      var u = new SpeechSynthesisUtterance(text);
      u.lang = 'fr-FR';
      u.rate = 1.03;
      window.speechSynthesis.cancel();
      window.speechSynthesis.speak(u);
    } catch (e) { /* synthèse vocale indisponible */ }
  }

  function vibrate(pattern) { if (navigator.vibrate) try { navigator.vibrate(pattern); } catch (e) { /* rien */ } }

  function requestWakeLock() {
    var live = state.live;
    if (!live || !('wakeLock' in navigator)) return;
    navigator.wakeLock.request('screen').then(function (lock) { live.wakeLock = lock; }).catch(function () {});
  }
  document.addEventListener('visibilitychange', function () {
    if (document.visibilityState === 'visible' && state.live && (!state.live.wakeLock || state.live.wakeLock.released)) requestWakeLock();
    if (document.visibilityState === 'hidden' && state.live) persistLive(true);
  });

  function startLive() {
    var v = selectedVariant();
    if (!v || !state.plan) return;
    if (!navigator.geolocation) { toast('La géolocalisation n’est pas disponible sur cet appareil.', { type: 'error' }); return; }
    var sp = SPORTS[state.plan.sport];
    var tracker = new Tracker({ route: v, targetSpeedKmh: state.plan.speedKmh, splitKm: sp.splitKm });
    tracker.start(Date.now());
    beginLive(tracker, { sport: state.plan.sport, plan: state.plan, route: { coords: v.coords, distance: v.distance, heading: v.heading, type: v.type } });
    speak('C’est parti ! ' + calc.formatDistance(v.distance, 1).replace(',', ' virgule ') + ' à parcourir.');
  }

  function beginLive(tracker, info) {
    var live = state.live = {
      tracker: tracker,
      sport: info.sport,
      plan: info.plan,
      route: info.route,
      watchId: null,
      timer: null,
      wakeLock: null,
      follow: true,
      offAlerted: false,
      finishAlerted: false,
      lastPersist: 0,
      stopArmed: null
    };
    state.variants = [{ coords: info.route.coords, distance: info.route.distance, heading: info.route.heading, type: info.route.type, letter: 'A' }];
    state.selected = 0;
    state.plan = info.plan;
    drawRoutes(true);
    if (layers.track) map.removeLayer(layers.track);
    layers.track = L.polyline(tracker.points.map(function (p) { return [p.lat, p.lng]; }), { color: TRACK_COLOR, weight: 5, opacity: 0.95, interactive: false }).addTo(map);

    $('voice-toggle').checked = !!settings.voice;
    $('live-pace-label').textContent = SPORTS[live.sport].unit === 'pace' ? 'allure moy. /km' : 'km/h moy.';
    setView('live');
    renderLive();
    live.watchId = navigator.geolocation.watchPosition(onFix, onFixError, { enableHighAccuracy: true, maximumAge: 0, timeout: 30000 });
    live.timer = setInterval(renderLive, 1000);
    requestWakeLock();
    persistLive(true);
    if (state.user) panToVisible(state.user.latlng, 17);
    else fitTo(L.latLngBounds(info.route.coords));
  }

  function onFix(pos) {
    var live = state.live;
    if (!live) return;
    var c = pos.coords;
    var latlng = [c.latitude, c.longitude];
    live.lastFixAt = Date.now();
    showUser(latlng, c.accuracy);
    var events = live.tracker.addFix({ lat: c.latitude, lng: c.longitude, accuracy: c.accuracy, altitude: c.altitude, time: Date.now() });
    layers.track.setLatLngs(live.tracker.points.map(function (p) { return [p.lat, p.lng]; }));
    if (live.follow) panToVisible(latlng, Math.max(map.getZoom(), 16));
    events.forEach(announceSplit);

    var off = live.tracker.isOffRoute();
    if (off && !live.offAlerted) {
      live.offAlerted = true;
      vibrate([200, 100, 200]);
      speak('Attention, tu t’éloignes du parcours.');
    } else if (!off && live.offAlerted && live.tracker.offRoute < Tracker.OFF_ROUTE * 0.6) {
      live.offAlerted = false;
    }
    var s = live.tracker.stats(Date.now());
    if (!live.finishAlerted && s.progress != null && s.progress > 0.985 && s.distance > live.route.distance * 0.8) {
      live.finishAlerted = true;
      vibrate([300, 120, 300, 120, 300]);
      speak('Parcours terminé, bravo ! Tu peux arrêter l’enregistrement.');
      toast('Parcours bouclé ! Appuie sur « Terminer » pour enregistrer.', { duration: 8000 });
    }
    renderLive();
    persistLive();
  }

  function onFixError(err) {
    var live = state.live;
    if (!live) return;
    if (err.code === 1) {
      toast('Sans accès à ta position, impossible de suivre l’activité. Autorise la localisation pour ce site.', { type: 'error', duration: 8000 });
      return;
    }
    // on ne prévient qu'après 20 s sans position, et pas plus d'une fois par minute
    var now = Date.now();
    if (live.tracker.isPaused() || now - (live.lastFixAt || live.tracker.startedAt) < 20000) return;
    if (now - (live.gpsWarnedAt || 0) < 60000) return;
    live.gpsWarnedAt = now;
    toast('Signal GPS faible… reste à découvert si possible.', { type: 'error' });
  }

  function announceSplit(ev) {
    var live = state.live;
    var sp = SPORTS[live.sport];
    var s = live.tracker.stats(Date.now());
    var km = ev.km;
    var text = km + (km > 1 ? ' kilomètres. ' : ' kilomètre. ');
    if (sp.unit === 'pace') {
      var lap = Math.round(ev.seconds / (live.tracker.splitEvery / 1000));
      text += 'Dernier kilomètre en ' + Math.floor(lap / 60) + ' minutes ' + (lap % 60 ? lap % 60 : '') + '. ';
    } else {
      text += 'Vitesse moyenne ' + calc.formatSpeed(s.avgSpeed * 3.6).replace(',', ' virgule ') + ' kilomètres heure. ';
    }
    if (Math.abs(s.delta) < 5) text += 'Pile dans l’objectif.';
    else text += calc.spokenDuration(s.delta) + (s.delta > 0 ? ' de retard.' : ' d’avance.');
    speak(text);
    vibrate(120);
  }

  function renderLive() {
    var live = state.live;
    if (!live) return;
    var t = live.tracker;
    var s = t.stats(Date.now());
    var sp = SPORTS[live.sport];
    $('live-time').textContent = calc.formatClock(s.elapsed);
    $('live-dist').textContent = calc.formatDecimal(s.distance / 1000, 2);
    $('live-pace').textContent = sp.unit === 'pace'
      ? (s.avgSpeed > 0.3 ? calc.formatPace(1000 / s.avgSpeed) : '–:––')
      : (s.avgSpeed > 0.3 ? calc.formatSpeed(s.avgSpeed * 3.6) : '–');
    var deltaEl = $('live-delta');
    if (s.distance < 100) {
      deltaEl.textContent = '–';
      deltaEl.className = '';
      $('live-delta-label').textContent = 'vs objectif';
    } else {
      deltaEl.textContent = calc.formatDelta(Math.abs(s.delta)).replace(/^[+±−]/, '');
      deltaEl.className = s.delta > 0 ? 'behind' : 'ahead';
      $('live-delta-label').textContent = s.delta > 0 ? 'de retard' : 'd’avance';
    }
    $('live-progress').style.transform = 'scaleX(' + (s.progress || 0).toFixed(4) + ')';
    $('live-remaining').textContent = s.remaining != null ? 'Reste ' + calc.formatDistance(s.remaining, 1) : '';
    $('live-eta').textContent = s.projectedTotal != null && s.distance > 200
      ? 'Arrivée ≈ ' + calc.formatClock(s.projectedTotal) + ' (objectif ' + calc.formatClock(s.targetTotal) + ')'
      : s.targetTotal != null ? 'Objectif ' + calc.formatClock(s.targetTotal) : '';
    var alert = $('live-alert');
    if (s.offRoute) {
      alert.hidden = false;
      alert.textContent = '⚠︎ Tu es à ' + Math.round(s.offRoute) + ' m du parcours';
    } else alert.hidden = true;
    var paused = t.isPaused();
    $('live-state').textContent = paused ? 'En pause' : (t.points.length ? 'En cours' : 'Recherche GPS…');
    $('live-state').classList.toggle('paused', paused);
    $('btn-pause').querySelector('span').textContent = paused ? 'Reprendre' : 'Pause';
    $('btn-pause').querySelector('use').setAttribute('href', paused ? '#i-play' : '#i-pause');
  }

  /** Sauvegarde l'activité en cours (si la page est rechargée ou fermée). */
  function persistLive(force) {
    var live = state.live;
    if (!live) return;
    var now = Date.now();
    if (!force && now - live.lastPersist < 10000) return;
    live.lastPersist = now;
    store.set('live', { sport: live.sport, plan: live.plan, route: live.route, tracker: live.tracker.toJSON() });
  }

  function stopLiveSensors() {
    var live = state.live;
    if (!live) return;
    if (live.watchId != null) navigator.geolocation.clearWatch(live.watchId);
    clearInterval(live.timer);
    if (live.wakeLock && !live.wakeLock.released) live.wakeLock.release().catch(function () {});
  }

  $('btn-pause').addEventListener('click', function () {
    var live = state.live;
    if (!live) return;
    var now = Date.now();
    if (live.tracker.isPaused()) { live.tracker.resume(now); speak('Reprise.'); }
    else { live.tracker.pause(now); speak('Pause.'); }
    renderLive();
    persistLive(true);
  });

  $('btn-stop').addEventListener('click', function () {
    var live = state.live;
    if (!live) return;
    var btn = $('btn-stop');
    if (!live.stopArmed) {
      btn.lastChild.textContent = 'Confirmer ?';
      live.stopArmed = setTimeout(function () {
        if (state.live) state.live.stopArmed = null;
        btn.lastChild.textContent = 'Terminer';
      }, 3000);
      return;
    }
    clearTimeout(live.stopArmed);
    btn.lastChild.textContent = 'Terminer';
    finishLive();
  });

  $('voice-toggle').addEventListener('change', function () {
    settings.voice = $('voice-toggle').checked;
    saveSettings();
    if (settings.voice) speak('Annonces vocales activées.');
  });

  function finishLive() {
    var live = state.live;
    stopLiveSensors();
    state.live = null;
    store.remove('live');
    var t = live.tracker;
    var now = Date.now();
    if (t.isPaused()) t.resume(now);
    var s = t.stats(now);
    if (layers.track) { map.removeLayer(layers.track); layers.track = null; }
    if (t.distance < 50 || t.points.length < 2) {
      toast('Activité trop courte : elle n’a pas été enregistrée.');
      clearRoutes();
      setView('plan');
      fitAroundStart();
      return;
    }
    var activity = {
      id: store.uid(),
      date: t.startedAt,
      sport: live.sport,
      duration: Math.round(s.elapsed),
      distance: Math.round(t.distance),
      targetSpeedKmh: live.plan.speedKmh,
      splitKm: t.splitEvery / 1000,
      splits: t.splits.map(Math.round),
      points: t.points.map(function (p) {
        return { lat: Math.round(p.lat * 1e6) / 1e6, lng: Math.round(p.lng * 1e6) / 1e6, t: p.t, ele: p.ele != null ? Math.round(p.ele) : null };
      }),
      route: store.compact(geo.simplify(live.route.coords, 3))
    };
    if (!store.add('activities', activity)) {
      activity.route = null;
      activity.points = activity.points.filter(function (p, i) { return i % 3 === 0; });
      if (!store.add('activities', activity)) toast('Stockage plein : l’activité n’a pas pu être enregistrée. Exporte-la en GPX.', { type: 'error', duration: 8000 });
    }
    speak('Activité terminée. ' + calc.formatDistance(t.distance, 2).replace(',', ' virgule ') + ' en ' + calc.spokenDuration(s.elapsed) + '.');
    showSummary(activity);
  }

  /* ---------- Bilan ---------- */
  function activityName(a) {
    var sp = SPORTS[a.sport];
    var d = new Date(a.date);
    var h = d.getHours();
    var moment = h < 11 ? 'matinale' : h < 14 ? 'du midi' : h < 18 ? 'de l’après-midi' : 'du soir';
    return sp.label + ' ' + moment;
  }

  function showSummary(a) {
    state.summary = a;
    var sp = SPORTS[a.sport];
    var avg = a.duration > 0 ? a.distance / a.duration : 0;
    var delta = a.duration - a.distance / (a.targetSpeedKmh / 3.6);
    $('summary-title').textContent = activityName(a);
    $('summary-sub').textContent = sp.icon + ' ' + new Date(a.date).toLocaleDateString('fr-FR', { weekday: 'long', day: 'numeric', month: 'long' }) +
      ' · ' + new Date(a.date).toLocaleTimeString('fr-FR', { hour: '2-digit', minute: '2-digit' });
    var cells = [
      [calc.formatDecimal(a.distance / 1000, 2), 'km'],
      [calc.formatClock(a.duration), 'durée'],
      [sp.unit === 'pace' ? calc.formatPace(1000 / avg) : calc.formatSpeed(avg * 3.6), sp.unit === 'pace' ? 'allure moy. /km' : 'km/h moy.'],
      [calc.formatDelta(Math.abs(delta)).replace(/^[+±−]/, ''), delta > 0 ? 'de retard sur l’objectif' : 'd’avance sur l’objectif', delta > 0 ? 'behind' : 'ahead']
    ];
    var grid = $('summary-grid');
    grid.textContent = '';
    cells.forEach(function (c) {
      var d = document.createElement('div');
      d.className = 'stat';
      var st = document.createElement('strong');
      st.textContent = c[0];
      if (c[2]) st.className = c[2];
      var sm = document.createElement('small');
      sm.textContent = c[1];
      d.appendChild(st);
      d.appendChild(sm);
      grid.appendChild(d);
    });

    var splitsBox = $('summary-splits');
    splitsBox.textContent = '';
    var splitKm = a.splitKm || 1;
    if (a.splits && a.splits.length) {
      var fastest = Math.min.apply(null, a.splits);
      var target = splitKm * 1000 / (a.targetSpeedKmh / 3.6);
      a.splits.forEach(function (sec, i) {
        var row = document.createElement('div');
        row.className = 'split-row';
        var label = document.createElement('span');
        label.textContent = 'km ' + ((i + 1) * splitKm);
        var bar = document.createElement('div');
        bar.className = 'bar' + (sec > target ? ' slow' : '');
        bar.style.width = Math.max(12, Math.round(fastest / sec * 100)) + '%';
        var val = document.createElement('span');
        val.textContent = sp.unit === 'pace' ? calc.formatPace(sec / splitKm) : calc.formatSpeed(splitKm / (sec / 3600)) + ' km/h';
        row.appendChild(label);
        row.appendChild(bar);
        row.appendChild(val);
        splitsBox.appendChild(row);
      });
    }

    setView('summary');
    clearRoutes();
    if (layers.track) map.removeLayer(layers.track);
    var accent = cssVar('--accent');
    if (a.route && a.route.length > 1) L.polyline(a.route, { color: accent, weight: 5, opacity: 0.35, interactive: false }).addTo(layers.routes);
    var pts = a.points.map(function (p) { return [p.lat, p.lng]; });
    layers.track = L.polyline(pts, { color: TRACK_COLOR, weight: 5, opacity: 0.95, interactive: false }).addTo(map);
    requestAnimationFrame(function () { fitTo(L.latLngBounds(pts)); });
  }

  $('btn-summary-gpx').addEventListener('click', function () {
    var a = state.summary;
    if (!a) return;
    var name = activityName(a);
    shareFile(gpx.filename(name + ' ' + new Date(a.date).toISOString().slice(0, 10)), gpx.fromActivity(name, a.points, SPORTS[a.sport].gpx));
  });

  $('btn-summary-delete').addEventListener('click', function () {
    var a = state.summary;
    if (!a) return;
    store.del('activities', a.id);
    toast('Activité supprimée.', {
      actions: [{ label: 'Annuler', fn: function () { store.add('activities', a); toast('Activité restaurée.'); } }]
    });
    closeSummary();
  });

  $('btn-summary-close').addEventListener('click', closeSummary);

  function closeSummary() {
    state.summary = null;
    if (layers.track) { map.removeLayer(layers.track); layers.track = null; }
    clearRoutes();
    state.variants = [];
    setView('plan');
    fitAroundStart();
  }

  /* ---------- Reprise après rechargement ---------- */
  function offerResume() {
    var saved = store.get('live', null);
    if (!saved || !saved.tracker || !saved.route) return false;
    var t = Tracker.fromJSON(saved.tracker);
    var sp = SPORTS[saved.sport] || SPORTS.run;
    // au-delà de 12 h, on considère l'activité abandonnée
    if (Date.now() - t.startedAt > 12 * 3600 * 1000) { store.remove('live'); return false; }
    toast(sp.icon + ' Activité en cours (' + calc.formatDistance(t.distance, 2) + ').', {
      duration: 0,
      actions: [
        { label: 'Reprendre', fn: function () { beginLive(t, saved); } },
        { label: 'Abandonner', fn: function () { store.remove('live'); } }
      ]
    });
    return true;
  }

  /* =========================================================
     Bibliothèque : parcours enregistrés et activités
     ========================================================= */
  var libraryTab = 'routes';

  function openLibrary(tab) {
    libraryTab = tab || libraryTab;
    $('library').hidden = false;
    $('library-backdrop').hidden = false;
    renderLibrary();
  }
  function closeLibrary() {
    $('library').hidden = true;
    $('library-backdrop').hidden = true;
  }
  $('btn-library').addEventListener('click', function () { openLibrary(); });
  $('btn-library-close').addEventListener('click', closeLibrary);
  $('library-backdrop').addEventListener('click', closeLibrary);
  document.addEventListener('keydown', function (e) {
    if (e.key === 'Escape') { if (!$('library').hidden) closeLibrary(); else if (state.picking) stopPicking(); }
  });
  document.querySelectorAll('#library-tabs [data-tab]').forEach(function (b) {
    b.addEventListener('click', function () { libraryTab = b.getAttribute('data-tab'); renderLibrary(); });
  });

  function shortDate(t) {
    return new Date(t).toLocaleDateString('fr-FR', { weekday: 'short', day: 'numeric', month: 'short' });
  }

  function renderLibrary() {
    document.querySelectorAll('#library-tabs [data-tab]').forEach(function (b) {
      b.setAttribute('aria-selected', String(b.getAttribute('data-tab') === libraryTab));
    });
    var ul = $('library-list');
    ul.textContent = '';
    var items = store.list(libraryTab);
    if (!items.length) {
      var empty = document.createElement('li');
      empty.className = 'lib-empty';
      empty.textContent = libraryTab === 'routes'
        ? 'Aucun parcours enregistré. Génère un parcours puis appuie sur « Enregistrer ».'
        : 'Aucune activité pour l’instant. Lance un parcours avec « Démarrer » !';
      ul.appendChild(empty);
      return;
    }
    items.forEach(function (it) {
      var sp = SPORTS[it.sport] || SPORTS.run;
      var title, sub;
      if (libraryTab === 'routes') {
        title = it.name;
        sub = calc.formatDistance(it.distance, 1) + (it.elevation ? ' · D+ ' + it.elevation.gain + ' m' : '') + ' · ' + shortDate(it.createdAt);
      } else {
        var avg = it.duration > 0 ? it.distance / it.duration : 0;
        title = activityName(it) + ' · ' + calc.formatDistance(it.distance, 2);
        sub = shortDate(it.date) + ' · ' + calc.formatClock(it.duration) + ' · ' +
          (sp.unit === 'pace' ? calc.formatPace(1000 / avg) + ' /km' : calc.formatSpeed(avg * 3.6) + ' km/h');
      }
      var li = document.createElement('li');
      li.className = 'lib-item';
      li.innerHTML = '<button type="button" class="lib-open"><span class="lib-icon"></span><span class="lib-text"><strong></strong><small></small></span></button>' +
        '<button type="button" class="lib-del" aria-label="Supprimer"><svg><use href="#i-trash"/></svg></button>';
      li.querySelector('.lib-icon').textContent = sp.icon;
      li.querySelector('strong').textContent = title;
      li.querySelector('small').textContent = sub;
      li.querySelector('.lib-open').addEventListener('click', function () {
        closeLibrary();
        if (state.live) { toast('Termine d’abord l’activité en cours.'); return; }
        if (libraryTab === 'routes') openSavedRoute(it); else showSummary(it);
      });
      li.querySelector('.lib-del').addEventListener('click', function () {
        store.del(libraryTab, it.id);
        renderLibrary();
      });
      ul.appendChild(li);
    });
  }

  function openSavedRoute(r) {
    state.plan = { sport: r.sport, type: r.type, distanceKm: r.distance / 1000, speedKmh: r.speedKmh };
    var start = r.coords[0];
    setStart(start, null, 'pick', { fit: false });
    showVariants([{
      coords: r.coords,
      distance: r.distance,
      heading: r.heading,
      type: r.type,
      elevation: r.elevation || null,
      name: 'Enregistré',
      savedId: r.id
    }], { title: r.name, saved: true });
  }

  /* =========================================================
     Boutons de carte
     ========================================================= */
  $('btn-locate').addEventListener('click', function () {
    if (state.live) {
      state.live.follow = true;
      if (state.user) panToVisible(state.user.latlng, Math.max(map.getZoom(), 16));
      return;
    }
    locate().then(function (r) { panToVisible(r.latlng, 16); }, function (err) { toast(err.message, { type: 'error' }); });
  });
  map.on('dragstart', function () { if (state.live) state.live.follow = false; });

  $('btn-go').addEventListener('click', startLive);
  $('btn-layers').addEventListener('click', toggleBasemap);

  /* =========================================================
     Démarrage
     ========================================================= */
  setSport(state.sport);
  setType(state.type);
  setView('plan');

  var resuming = offerResume();
  if (settings.home) {
    setStart(settings.home.latlng, 'Domicile', 'home');
  } else {
    renderStart();
    useGps();
  }
  if (resuming) $('btn-generate').focus({ preventScroll: true });

  if ('serviceWorker' in navigator && /^https?:$/.test(location.protocol)) {
    window.addEventListener('load', function () { navigator.serviceWorker.register('sw.js').catch(function () {}); });
  }

  // accès pour les tests et le débogage
  window.BoucleApp = { state: state, map: map, settings: settings };
})();
