/* SHILV bridge shim: mirror window.localStorage to the local bridge service.
   Served from the same origin (http://127.0.0.1:PORT/), so all calls are relative.
   Must run before any page script touches localStorage. */
(function () {
  'use strict';
  if (window.__DSH_BRIDGE__) return;

  var map = Object.create(null);
  var rev = 0;
  var offline = false;
  var pushing = {};
  var api = window.__DSH_BRIDGE__ = { port: location.port, rev: 0, offline: false, ready: false };

  function keysOf() { return Object.keys(map); }

  function fire(key, value) {
    try {
      var ev;
      try { ev = new StorageEvent('storage', { key: key, newValue: value, storageArea: null }); }
      catch (e) { ev = document.createEvent('Event'); ev.initEvent('storage', false, false); ev.key = key; ev.newValue = value; }
      window.dispatchEvent(ev);
    } catch (e) { }
  }

  function refresh() {
    try { if (typeof window.__SHILV_REFRESH_YARD__ === 'function') window.__SHILV_REFRESH_YARD__(); } catch (e) { }
    try { if (typeof window.__SHILV_REFRESH__ === 'function') window.__SHILV_REFRESH__(); } catch (e) { }
  }

  function applyStore(data, silent) {
    if (!data || typeof data !== 'object') return false;
    var next = Object.create(null);
    var src = data.keys || {};
    for (var k in src) next[k] = src[k];
    var changed = false;
    var all = Object.create(null);
    for (var k1 in map) all[k1] = 1;
    for (var k2 in next) all[k2] = 1;
    for (var kk in all) {
      var a = (kk in map) ? map[kk] : undefined;
      var b = (kk in next) ? next[kk] : undefined;
      if (a !== b) changed = true;
    }
    map = next;
    rev = data.rev || 0;
    api.rev = rev;
    api.offline = false;
    offline = false;
    api.ready = true;
    if (changed && !silent) { fire(null, null); refresh(); }
    return changed;
  }

  /* ---- boot: synchronous snapshot before page scripts run ---- */
  try {
    var x = new XMLHttpRequest();
    x.open('GET', '/api/store?full=1', false);
    x.send(null);
    if (x.status === 200) applyStore(JSON.parse(x.responseText), true);
    else offline = true;
  } catch (e) { offline = true; }
  api.offline = offline;

  function post(path, payload, onDone) {
    try {
      var req = new XMLHttpRequest();
      req.open('POST', path, true);
      req.setRequestHeader('Content-Type', 'text/plain');
      req.onload = function () {
        if (req.status === 200) {
          try { onDone(JSON.parse(req.responseText)); } catch (e) { }
        }
      };
      req.send(JSON.stringify(payload));
    } catch (e) { }
  }

  function pushSet(k, v) {
    if (offline) return;
    pushing[k] = v;
    post('/api/set', { key: k, value: v }, function (res) {
      if (!res) return;
      if (typeof res.rev === 'number') { rev = res.rev; api.rev = res.rev; }
      if (res.changed && typeof res.value === 'string' && map[k] !== res.value) {
        map[k] = res.value;
        fire(k, res.value);
        refresh();
      }
    });
  }

  function pushRemove(k) {
    if (offline) return;
    post('/api/set', { key: k, value: null }, function (res) {
      if (res && typeof res.rev === 'number') { rev = res.rev; api.rev = res.rev; }
    });
  }

  function pushClear() {
    if (offline) return;
    post('/api/clear', {}, function (res) {
      if (res && typeof res.rev === 'number') { rev = res.rev; api.rev = res.rev; }
    });
  }

  var shim = {
    getItem: function (k) { k = String(k); return (k in map) ? map[k] : null; },
    setItem: function (k, v) { k = String(k); v = String(v); map[k] = v; pushSet(k, v); },
    removeItem: function (k) { k = String(k); if (k in map) { delete map[k]; pushRemove(k); } },
    clear: function () { for (var k in map) delete map[k]; pushClear(); },
    key: function (i) { var ks = keysOf(); i = i | 0; return (i >= 0 && i < ks.length) ? ks[i] : null; }
  };
  Object.defineProperty(shim, 'length', { get: function () { return keysOf().length; } });

  var installed = false;
  try {
    Object.defineProperty(window, 'localStorage', { configurable: true, get: function () { return shim; } });
    installed = (window.localStorage === shim);
  } catch (e) { installed = false; }

  if (!installed) {
    /* fallback: route Storage.prototype calls into the shim */
    try {
      var P = window.Storage && window.Storage.prototype;
      if (P) {
        P.getItem = function (k) { return shim.getItem(k); };
        P.setItem = function (k, v) { shim.setItem(k, v); };
        P.removeItem = function (k) { shim.removeItem(k); };
        P.clear = function () { shim.clear(); };
        P.key = function (i) { return shim.key(i); };
        try { Object.defineProperty(P, 'length', { configurable: true, get: function () { return shim.length; } }); } catch (e2) { }
      }
      installed = true;
    } catch (e3) { }
  }
  api.shimInstalled = installed;

  /* ---- poll for changes made by the desktop pet / another tab ---- */
  if (!offline) {
    setInterval(function () {
      try {
        var req = new XMLHttpRequest();
        req.open('GET', '/api/store?since=' + rev, true);
        req.onload = function () {
          if (req.status !== 200) return;
          try { applyStore(JSON.parse(req.responseText)); } catch (e) { }
        };
        req.send(null);
      } catch (e) { }
    }, 2000);
  }

  console.log('[shilv-bridge] ready', { port: api.port, rev: rev, keys: keysOf().length, offline: offline, shim: installed });
})();
