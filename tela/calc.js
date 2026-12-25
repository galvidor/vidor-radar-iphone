// Contas de distância e direção. Posição: {a: latitude, o: longitude}
const Calc = {
  dist(p, q) {
    const k = Math.PI / 180, x = Math.sin((q.a - p.a) * k / 2), y = Math.sin((q.o - p.o) * k / 2);
    return 12742000 * Math.asin(Math.sqrt(x * x + Math.cos(p.a * k) * Math.cos(q.a * k) * y * y));
  },
  rumo(p, q) {
    const k = Math.PI / 180, d = (q.o - p.o) * k;
    return (Math.atan2(Math.sin(d) * Math.cos(q.a * k),
      Math.cos(p.a * k) * Math.sin(q.a * k) - Math.sin(p.a * k) * Math.cos(q.a * k) * Math.cos(d)) / k + 360) % 360;
  },
  dif(a, b) { return Math.abs((a - b + 540) % 360 - 180); },
  // Avisos à frente, do mais perto ao mais longe. Aviso com sentido (h) só vale nesse sentido.
  alvos(pos, rumo, lista, limite) {
    const m = [];
    if (rumo == null) return m;
    for (const r of lista) {
      if (Math.abs(r.a - pos.a) > 0.02) continue;
      const d = this.dist(pos, r);
      if (d > limite(r) || this.dif(this.rumo(pos, r), rumo) > 40) continue;
      if (r.h != null && this.dif(r.h, rumo) > 110) continue;
      m.push({ r, d });
    }
    return m.sort((x, y) => x.d - y.d);
  },
  // Limite da rua em que o carro está: trechos a menos de 30 m e na mesma direção. Via: {l: limite, u: mão única, g: [[lat, lon], ...]}
  // Com limites diferentes lado a lado (pista e marginal), mantém o anterior se ele estiver entre eles; senão, não arrisca (null).
  limite(pos, rumo, vias, antes) {
    if (rumo == null) return null;
    const my = 111195, mx = my * Math.cos(pos.a * Math.PI / 180), s = new Set();
    for (const v of vias) for (let i = 1; i < v.g.length && !s.has(v.l); i++) {
      const ax = (v.g[i - 1][1] - pos.o) * mx, ay = (v.g[i - 1][0] - pos.a) * my, bx = (v.g[i][1] - pos.o) * mx, by = (v.g[i][0] - pos.a) * my;
      if ((ax > 30 && bx > 30) || (ax < -30 && bx < -30) || (ay > 30 && by > 30) || (ay < -30 && by < -30)) continue;
      const dx = bx - ax, dy = by - ay, q = dx * dx + dy * dy;
      if (!q) continue;
      const t = Math.max(0, Math.min(1, -(ax * dx + ay * dy) / q));
      if (Math.hypot(ax + t * dx, ay + t * dy) >= 30) continue;
      const x = this.dif(Math.atan2(dx, dy) * 180 / Math.PI, rumo);
      if (x < 30 || (!v.u && x > 150)) s.add(v.l);
    }
    return s.size === 1 ? [...s][0] : s.has(antes) ? antes : null;
  },
  // Ponto a tantos metros na direção do rumo
  adiante(p, rumo, m) {
    const k = Math.PI / 180;
    return { a: p.a + m * Math.cos(rumo * k) / 111195, o: p.o + m * Math.sin(rumo * k) / (111195 * Math.cos(p.a * k)) };
  },
  // Junta itens do mesmo tipo muito próximos (várias cabines do mesmo pedágio)
  juntar(lista, metros) {
    const s = [];
    for (const r of lista) if (!s.some(x => x.tp === r.tp && Math.abs(x.a - r.a) < 0.01 && this.dist(x, r) < metros)) s.push(r);
    return s;
  }
};
if (typeof module !== 'undefined') module.exports = Calc;
