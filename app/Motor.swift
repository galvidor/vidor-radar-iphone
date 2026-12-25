import Foundation

// Regras dos avisos. Funciona sozinho, sem a tela: é o que avisa com o iPhone bloqueado.
struct Item { let id: String; let tp: String; let a: Double; let o: Double; let l: Int?; let h: Double?; let t: Double }

enum Acao: Equatable { case fala(String), bip(Int, Double), desligar }

enum Geo {
    static let k = Double.pi / 180
    static func dist(_ a1: Double, _ o1: Double, _ a2: Double, _ o2: Double) -> Double {
        let x = sin((a2 - a1) * k / 2), y = sin((o2 - o1) * k / 2)
        return 12742000 * asin(min(1, sqrt(x * x + cos(a1 * k) * cos(a2 * k) * y * y)))
    }
    static func rumo(_ a1: Double, _ o1: Double, _ a2: Double, _ o2: Double) -> Double {
        let d = (o2 - o1) * k
        let r = atan2(sin(d) * cos(a2 * k), cos(a1 * k) * sin(a2 * k) - sin(a1 * k) * cos(a2 * k) * cos(d)) / k
        return (r + 360).truncatingRemainder(dividingBy: 360)
    }
    static func dif(_ a: Double, _ b: Double) -> Double { abs((a - b + 540).truncatingRemainder(dividingBy: 360) - 180) }
}

final class Motor {
    static let nomes = ["R": "Radar", "S": "Radar de semáforo", "P": "Posto da polícia rodoviária", "T": "Pedágio", "A": "Acidente", "O": "Obras na pista", "V": "Curva perigosa", "B": "Lombada"]
    struct Via { let l: Int; let unica: Bool; let g: [Double] }

    let pasta: URL                       // pasta "dados" dentro do app
    var baixados: [Item] = []              // radares do país, baixados pela tela
    var brasil: [Item] = []              // radares e pedágios do país, vindos no app
    var regiao: [Item] = [], centro: (Double, Double)?   // lista atualizada pela tela
    var extras: [Item] = [], meus: [Item] = [], ocultos = Set<String>()
    var cfg: [String: String] = [:]
    var avisados: [String: Double] = [:], ultBip = 0.0, ultLim = 0.0, passou = 0.0, limAntes: Int?
    var ancora: (Double, Double)?, ultMov = 0.0, ultPos = 0.0
    private var perto: [Item] = [], pertoDe: (Double, Double)?, quadros: [String: [Via]] = [:]

    init(pasta: URL) { self.pasta = pasta }

    func carregarBrasil() -> [Item] {
        var r: [Item] = []
        for uf in (try? FileManager.default.contentsOfDirectory(atPath: pasta.path)) ?? [] where uf.count == 2 {
            for (arq, tipo) in [("radares", "R"), ("pedagios", "T")] {
                guard let s = try? String(contentsOf: pasta.appendingPathComponent("\(uf)/\(arq).csv"), encoding: .utf8) else { continue }
                for linha in s.split(whereSeparator: \.isNewline).dropFirst() {
                    let v = linha.split(separator: ",", omittingEmptySubsequences: false)
                    guard v.count > 2, let a = Double(v[0]), let o = Double(v[1]) else { continue }
                    if tipo == "T" { r.append(Item(id: "t\(v[0]),\(v[1])", tp: "T", a: a, o: o, l: nil, h: nil, t: 0)); continue }
                    guard v.count >= 9, v[5] == "1" else { continue }
                    r.append(Item(id: "r\(v[0]),\(v[1])", tp: v[2] == "RED_LIGHT" ? "S" : "R", a: a, o: o, l: Int(v[3]), h: Double(v[8]), t: 0))
                }
            }
        }
        return r
    }

    // Recebe o que a tela guarda (vradar_base, vradar_meus...)
    func receber(_ chave: String, _ json: String) {
        guard let j = try? JSONSerialization.jsonObject(with: Data(json.utf8), options: [.fragmentsAllowed]) else { return }
        func itens(_ x: Any?) -> [Item] {
            (x as? [[String: Any]] ?? []).compactMap { r in
                guard let a = (r["a"] as? NSNumber)?.doubleValue, let o = (r["o"] as? NSNumber)?.doubleValue else { return nil }
                let l = (r["l"] as? NSNumber)?.intValue ?? 0
                return Item(id: "\(r["id"] ?? "")", tp: r["tp"] as? String ?? "R", a: a, o: o, l: l > 0 ? l : nil, h: (r["h"] as? NSNumber)?.doubleValue, t: (r["t"] as? NSNumber)?.doubleValue ?? 0)
            }
        }
        switch chave {
        case "vradar_base":
            guard let d = j as? [String: Any], let c = d["c"] as? [String: Any], let a = (c["a"] as? NSNumber)?.doubleValue, let o = (c["o"] as? NSNumber)?.doubleValue else { return }
            regiao = itens(d["r"]); centro = (a, o)
        case "vradar_extra": extras = itens((j as? [String: Any])?["r"]).filter { $0.tp == "P" }
        case "vradar_meus": meus = itens(j)
        case "vradar_ocultos": ocultos = Set((j as? [Any] ?? []).map { "\($0)" })
        case "vradar_br":   // Brasil inteiro, baixado ao abrir o app: [lat, lng, limite, semáforo, direção]
            let L = ((j as? [String: Any])?["r"] as? [[NSNumber]] ?? []).compactMap { v -> Item? in
                guard v.count >= 5 else { return nil }
                let l = v[2].intValue, h = v[4].doubleValue
                return Item(id: "b\(v[0]),\(v[1])", tp: v[3].intValue == 1 ? "S" : "R", a: v[0].doubleValue / 1e5, o: v[1].doubleValue / 1e5, l: l > 0 ? l : nil, h: h >= 0 ? h : nil, t: 0)
            }
            guard L.count > 10000 else { return }
            baixados = L
        case "vradar_cfg": cfg = (j as? [String: Any] ?? [:]).mapValues { "\($0)" }
        default: return
        }
        pertoDe = nil
    }

    func iniciar(agora: Double) { ultMov = agora; ultPos = agora; ancora = nil; limAntes = nil; passou = 0 }

    private func ligado(_ k: String) -> Bool { (cfg[k] ?? "1") == "1" }

    private func lista(_ a: Double, _ o: Double, _ agora: Double) -> [Item] {
        if let p = pertoDe, Geo.dist(p.0, p.1, a, o) < 3000 { return perto }
        let usaRegiao = centro.map { !regiao.isEmpty && Geo.dist($0.0, $0.1, a, o) < 200_000 } ?? false
        let base = (usaRegiao ? regiao : baixados.isEmpty ? brasil : baixados + brasil.filter { $0.tp == "T" }) + extras + meus.filter {
            $0.tp == "A" ? agora * 1000 - $0.t < 3 * 36e5 : $0.tp == "O" ? agora * 1000 - $0.t < 720 * 36e5 : true
        }
        perto = base.filter { abs($0.a - a) < 0.07 && abs($0.o - o) < 0.09 && !ocultos.contains($0.id) }
        pertoDe = (a, o)
        return perto
    }

    private func quadro(_ k: String) -> [Via] {
        if let q = quadros[k] { return q }
        if quadros.count > 8 { quadros.removeAll() }
        var r: [Via] = []
        if let d = try? Data(contentsOf: pasta.appendingPathComponent("v/\(k).json")), let j = try? JSONSerialization.jsonObject(with: d) as? [[NSNumber]] {
            r = j.compactMap { v in v.count < 6 ? nil : Via(l: v[0].intValue, unica: v[1].intValue == 1, g: v.dropFirst(2).map { $0.doubleValue / 1e5 }) }
        }
        quadros[k] = r
        return r
    }

    func limite(_ a: Double, _ o: Double, _ rumo: Double) -> Int? {
        let my = 111195.0, mx = my * cos(a * Geo.k)
        var s = Set<Int>()
        for v in quadro("\(Int(((a + 90) * 5).rounded(.down)))_\(Int(((o + 180) * 5).rounded(.down)))") where !s.contains(v.l) {
            var i = 2
            while i + 1 < v.g.count {
                let ay = (v.g[i - 2] - a) * my, ax = (v.g[i - 1] - o) * mx, by = (v.g[i] - a) * my, bx = (v.g[i + 1] - o) * mx
                i += 2
                if (ax > 30 && bx > 30) || (ax < -30 && bx < -30) || (ay > 30 && by > 30) || (ay < -30 && by < -30) { continue }
                let dx = bx - ax, dy = by - ay, q = dx * dx + dy * dy
                if q == 0 { continue }
                let t = max(0, min(1, -(ax * dx + ay * dy) / q))
                if hypot(ax + t * dx, ay + t * dy) >= 30 { continue }
                let x = Geo.dif(atan2(dx, dy) / Geo.k, rumo)
                if x < 30 || (!v.unica && x > 150) { s.insert(v.l); break }
            }
        }
        if s.count == 1 { return s.first }
        if let l = limAntes, s.contains(l) { return l }
        return nil
    }

    // vel em km/h; agora em segundos
    func posicao(a: Double, o: Double, vel: Double, rumo: Double?, precisao: Double, agora: Double) -> [Acao] {
        ultPos = agora
        if ancora == nil || Geo.dist(ancora!.0, ancora!.1, a, o) > 100 + min(100, max(0, precisao)) { ancora = (a, o); ultMov = agora }
        guard vel >= 8, let rumo = rumo, precisao <= 100 else { passou = 0; return [] }
        var r: [Acao] = []
        let base = Double(cfg["dist"] ?? "500") ?? 500, lombadas = ligado("lomb")
        var frente: [(Item, Double)] = []
        for i in lista(a, o, agora) where i.tp != "G" && (lombadas || (i.tp != "B" && i.tp != "V")) {
            if abs(i.a - a) > 0.02 { continue }
            let radar = i.tp == "R" || i.tp == "S"
            let d = Geo.dist(a, o, i.a, i.o)
            if d > (radar ? base : i.tp == "B" ? 150 : i.tp == "V" ? 400 : max(base, 1000)) { continue }
            if Geo.dif(Geo.rumo(a, o, i.a, i.o), rumo) > 40 { continue }
            if let h = i.h, Geo.dif(h, rumo) > 110 { continue }
            frente.append((i, d))
        }
        frente.sort { $0.1 < $1.1 }
        var falas: [String] = [], lombada = false
        for (i, d) in frente {
            if agora - (avisados[i.id] ?? -1e9) > 180 {
                if i.tp == "B" { lombada = true }
                else { falas.append("\(Motor.nomes[i.tp] ?? "Atenção") a \(Int((d / 10).rounded()) * 10) metros." + (i.l.map { " Limite \($0)." } ?? "")) }
            }
            avisados[i.id] = agora
        }
        if avisados.count > 3000 { avisados = avisados.filter { agora - $0.value < 600 } }
        if !falas.isEmpty { ultBip = agora; r.append(.bip(3, 1500)); r.append(.fala(falas.joined(separator: " "))) }
        else if lombada { r.append(.bip(1, 900)) }

        let alvo = frente.first { $0.0.tp == "R" || $0.0.tp == "S" }
        if let l = alvo?.0.l {
            if vel > Double(l), agora - ultBip > 1.8 { ultBip = agora; r.append(.bip(2, 1900)) }
            passou = 0
        } else if ligado("limrua") {
            limAntes = limite(a, o, rumo)
            if let l = limAntes, vel > Double(l) + 5 {
                if passou == 0 { passou = agora }
                if agora - passou > 3, agora - ultLim > 15 { ultLim = agora; r.append(.bip(2, 1100)) }
            } else { passou = 0 }
        }
        return r
    }

    // Parado há 30 minutos. Sem GPS não dá para saber se parou, então espera 2 horas.
    func deveDesligar(agora: Double) -> Bool {
        let m = Double(cfg["auto"] ?? "30") ?? 30
        if m == 0 { return false }
        return agora - ultMov >= (agora - ultPos > 60 ? max(120, m) : m) * 60
    }
}
