import Foundation
// Confere as regras com radares reais, sem iPhone
setvbuf(stdout, nil, _IONBF, 0)
let m = Motor(pasta: URL(fileURLWithPath: CommandLine.arguments[1]))
let t0 = Date(); m.brasil = m.carregarBrasil()
print("brasil", m.brasil.count, "itens em", Date().timeIntervalSince(t0), "s")
precondition(m.brasil.count > 20000)
var relogio = 1e9
func passar(_ r: Item, _ rumo: Double, _ vel: Double) -> [Acao] {
    relogio += 100_000; var L: [Acao] = [], t = relogio
    let k = Geo.k; m.iniciar(agora: t)
    for d in stride(from: 900.0, through: -300, by: -vel / 3.6) {
        L += m.posicao(a: r.a - d * cos(rumo * k) / 111195, o: r.o - d * sin(rumo * k) / (111195 * cos(r.a * k)), vel: vel, rumo: rumo, precisao: 5, agora: t); t += 1
    }
    return L
}
var ok = 0, falhou = 0, contra = 0, n = 0
let R = m.brasil.filter { $0.tp == "R" && $0.h != nil }
for r in stride(from: 0, to: R.count, by: 7).map({ R[$0] }) {
    n += 1
    let f = passar(r, r.h!, 60).contains { if case .fala(let s) = $0 { return s.contains("Radar a") }; return false }
    f ? (ok += 1) : (falhou += 1)
}
print("com sentido:", n, "avisou", ok, "falhou", falhou)
precondition(falhou == 0)
let tub = m.brasil.first { $0.id == "r-28.473194,-49.024667" }
if let r = tub { print("Tubarão no sentido:", passar(r, r.h!, 100)); print("Tubarão contra:", passar(r, (r.h! + 180).truncatingRemainder(dividingBy: 360), 100)); print("Tubarão acima:", passar(r, r.h!, 125).count, "ações") }
m.iniciar(agora: 1000)
_ = m.posicao(a: -28.4, o: -49, vel: 0, rumo: nil, precisao: 5, agora: 1000)
for i in 1...29 { _ = m.posicao(a: -28.4, o: -49, vel: 0, rumo: nil, precisao: 5, agora: 1000 + Double(i) * 60) }
precondition(!m.deveDesligar(agora: 1000 + 29 * 60 + 5))
_ = m.posicao(a: -28.4, o: -49, vel: 0, rumo: nil, precisao: 5, agora: 1000 + 1801)
precondition(m.deveDesligar(agora: 1000 + 1802))
m.receber("vradar_cfg", "{\"auto\":\"0\"}"); precondition(!m.deveDesligar(agora: 1e6))
// Lista baixada ao abrir: avisa em outro estado, só com ela
let n2 = Motor(pasta: URL(fileURLWithPath: "/nada"))
let alvoSP = m.brasil.first { $0.tp == "R" && $0.h != nil && abs($0.a + 23.5) < 0.3 && abs($0.o + 46.6) < 0.3 }!
n2.receber("vradar_br", "{\"t\":1,\"r\":[" + m.brasil.filter { $0.tp != "T" }.map { "[\(Int(($0.a * 1e5).rounded())),\(Int(($0.o * 1e5).rounded())),\($0.l ?? 0),0,\(Int($0.h ?? -1))]" }.joined(separator: ",") + "]}")
precondition(n2.baixados.count > 20000)
let m1 = m; _ = m1
var f2: [Acao] = []; n2.iniciar(agora: 5e9)
for (i, d) in stride(from: 900.0, through: -100, by: -16).enumerated() { f2 += n2.posicao(a: alvoSP.a - d * cos(alvoSP.h! * Geo.k) / 111195, o: alvoSP.o - d * sin(alvoSP.h! * Geo.k) / (111195 * cos(alvoSP.a * Geo.k)), vel: 58, rumo: alvoSP.h!, precisao: 5, agora: 5e9 + Double(i)) }
print("São Paulo, lista baixada:", f2)
precondition(f2.contains { if case .fala = $0 { return true }; return false })
print("TUDO CERTO")
