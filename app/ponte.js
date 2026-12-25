// Liga a tela (a mesma do site) à parte nativa do iPhone.
(() => {
  const P = o => webkit.messageHandlers.v.postMessage(o), D = (o, k, v) => Object.defineProperty(o, k, { value: v, configurable: true });
  const guardado = /*GUARDADO*/{};
  try { for (const k in guardado) if (localStorage.getItem(k) === null) localStorage.setItem(k, guardado[k]); } catch {}
  const s = Storage.prototype.setItem;
  Storage.prototype.setItem = function (k, v) { s.call(this, k, v); if (String(k).startsWith('vradar_')) P({ t: 'g', k: String(k), v: String(v) }); };
  for (let i = 0; i < localStorage.length; i++) { const k = localStorage.key(i); if (k.startsWith('vradar_')) P({ t: 'g', k, v: localStorage.getItem(k) }); }

  let ok = null, er = null, uma = [];
  const c = x => ({ coords: { latitude: x[0], longitude: x[1], speed: x[2] < 0 ? null : x[2], heading: x[3] < 0 ? null : x[3], accuracy: x[4] }, timestamp: x[5] });
  D(navigator, 'geolocation', {
    watchPosition(f, e) { ok = f; er = e; P({ t: 'ini' }); return 1; },
    clearWatch() { ok = null; P({ t: 'par' }); },
    getCurrentPosition(f, e) { uma.push([f, e]); P({ t: 'uma' }); }
  });
  window.__pos = L => L.forEach(x => { const p = c(x); uma.splice(0).forEach(u => u[0](p)); if (ok) ok(p); });
  window.__erro = n => { const e = { code: n }; uma.splice(0).forEach(u => u[1] && u[1](e)); if (er && ok) er(e); };

  // Com o app em segundo plano a tela fica pausada; as contas dela esperam as posições guardadas
  window.__pausa = false;
  const si = window.setInterval, ae = document.addEventListener;
  window.setInterval = (f, ms, ...a) => si(ms === 15000 ? () => { if (!window.__pausa) f(); } : f, ms, ...a);
  document.addEventListener = function (n, f, o) { return ae.call(this, n, n === 'visibilitychange' ? e => { if (!window.__pausa) f(e); } : f, o); };

  // O som sai pela parte nativa
  class Mudo { constructor() { this.state = 'running'; this.currentTime = 0; } resume() {} get destination() { return {}; }
    createOscillator() { return { frequency: {}, connect: x => x, start() {}, stop() {} }; } createGain() { return { gain: { setValueAtTime() {} }, connect: x => x }; } }
  D(window, 'AudioContext', Mudo);
  D(window, 'SpeechSynthesisUtterance', class { constructor(t) { this.text = t; } });
  D(window, 'speechSynthesis', { cancel() {}, speak(u) { if (!/ a \d+ metros\./.test(u.text)) P({ t: 'fala', x: String(u.text) }); } });
  D(navigator, 'clipboard', { writeText(t) { P({ t: 'copia', x: String(t) }); return Promise.resolve(); } });
  ae.call(document, 'click', e => { if (e.target && e.target.id === 'teste') P({ t: 'teste' }); }, true);
})();
