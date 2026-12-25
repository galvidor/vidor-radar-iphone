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
print("TUDO CERTO")
