import UIKit
import WebKit
import CoreLocation
import AVFoundation

@main
final class AppDelegate: UIResponder, UIApplicationDelegate {
    func application(_ a: UIApplication, didFinishLaunchingWithOptions o: [UIApplication.LaunchOptionsKey: Any]?) -> Bool { true }
    func application(_ a: UIApplication, configurationForConnecting s: UISceneSession, options: UIScene.ConnectionOptions) -> UISceneConfiguration {
        let c = UISceneConfiguration(name: nil, sessionRole: s.role)
        c.delegateClass = SceneDelegate.self
        return c
    }
}

final class SceneDelegate: UIResponder, UIWindowSceneDelegate {
    var window: UIWindow?
    func scene(_ scene: UIScene, willConnectTo s: UISceneSession, options: UIScene.ConnectionOptions) {
        guard let ws = scene as? UIWindowScene else { return }
        let w = UIWindow(windowScene: ws)
        w.rootViewController = Tela.unica
        w.makeKeyAndVisible()
        window = w
    }
    func sceneDidEnterBackground(_ s: UIScene) { Tela.unica.foiParaTras() }
    func sceneWillEnterForeground(_ s: UIScene) { Tela.unica.voltou() }
}

// Entrega as páginas que vêm dentro do app
final class Arquivos: NSObject, WKURLSchemeHandler {
    let raiz = Bundle.main.bundleURL.appendingPathComponent("web").standardizedFileURL
    func webView(_ w: WKWebView, start t: WKURLSchemeTask) {
        guard let u = t.request.url else { return }
        let nome = u.path.isEmpty || u.path == "/" ? "index.html" : String(u.path.dropFirst())
        let f = raiz.appendingPathComponent(nome).standardizedFileURL
        let tipos = ["html": "text/html; charset=utf-8", "js": "text/javascript; charset=utf-8", "css": "text/css; charset=utf-8", "json": "application/json", "csv": "text/csv; charset=utf-8", "png": "image/png", "txt": "text/plain; charset=utf-8"]
        let d = f.path.hasPrefix(raiz.path + "/") ? try? Data(contentsOf: f) : nil
        let r = HTTPURLResponse(url: u, statusCode: d == nil ? 404 : 200, httpVersion: "HTTP/1.1", headerFields: ["Content-Type": tipos[f.pathExtension] ?? "application/octet-stream", "Content-Length": "\(d?.count ?? 0)", "Cache-Control": "no-store"])!
        t.didReceive(r)
        t.didReceive(d ?? Data())
        t.didFinish()
    }
    func webView(_ w: WKWebView, stop t: WKURLSchemeTask) {}
}

final class Som: NSObject, AVSpeechSynthesizerDelegate {
    private let voz = AVSpeechSynthesizer()
    private var bipe: AVAudioPlayer?, fila = 0
    override init() { super.init(); voz.delegate = self; voz.usesApplicationAudioSession = true }
    private func sessao() {
        let s = AVAudioSession.sharedInstance()
        try? s.setCategory(.playback, mode: .voicePrompt, options: [.duckOthers, .interruptSpokenAudioAndMixWithOthers])
        try? s.setActive(true)
    }
    private func soltar() {
        fila += 1
        let n = fila
        DispatchQueue.main.asyncAfter(deadline: .now() + 1.2) {
            guard n == self.fila, !self.voz.isSpeaking, self.bipe?.isPlaying != true else { return }
            try? AVAudioSession.sharedInstance().setActive(false, options: .notifyOthersOnDeactivation)
        }
    }
    func falar(_ t: String, espera: Double) {
        sessao()
        let u = AVSpeechUtterance(string: t)
        u.voice = AVSpeechSynthesisVoice(language: "pt-BR")
        u.preUtteranceDelay = espera
        voz.speak(u)
    }
    func bip(_ n: Int, _ f: Double) {
        sessao()
        let taxa = 22050.0, total = Int(Double(n) * 0.22 * taxa)
        var pcm = Data(capacity: total * 2)
        for i in 0..<total {
            let t = Double(i) / taxa, d = t.truncatingRemainder(dividingBy: 0.22)
            let v = d < 0.13 ? (sin(2 * .pi * f * t) > 0 ? 0.35 : -0.35) : 0
            withUnsafeBytes(of: Int16(v * 32767).littleEndian) { pcm.append(contentsOf: $0) }
        }
        var w = Data()
        func n32(_ x: Int) { withUnsafeBytes(of: UInt32(x).littleEndian) { w.append(contentsOf: $0) } }
        func n16(_ x: Int) { withUnsafeBytes(of: UInt16(x).littleEndian) { w.append(contentsOf: $0) } }
        w.append(Data("RIFF".utf8)); n32(36 + pcm.count); w.append(Data("WAVEfmt ".utf8)); n32(16); n16(1); n16(1)
        n32(Int(taxa)); n32(Int(taxa) * 2); n16(2); n16(16); w.append(Data("data".utf8)); n32(pcm.count); w.append(pcm)
        bipe = try? AVAudioPlayer(data: w)
        bipe?.play()
        DispatchQueue.main.asyncAfter(deadline: .now() + Double(n) * 0.22) { self.soltar() }
    }
    func speechSynthesizer(_ s: AVSpeechSynthesizer, didFinish u: AVSpeechUtterance) { soltar() }
}

final class Tela: UIViewController, WKScriptMessageHandler, WKUIDelegate, WKNavigationDelegate, CLLocationManagerDelegate {
    static let unica = Tela()
    private var web: WKWebView!
    private let gps = CLLocationManager(), som = Som(), motor = Motor(pasta: Bundle.main.bundleURL.appendingPathComponent("web/dados"))
    private var ligado = false, atras = false, querUma = false, recomecar = false
    private var espera: [[Double]] = [], ultima: CLLocation?, relogio: Timer?
    private var guardado: [String: String] = [:]
    private let arquivo = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0].appendingPathComponent("vidor-radar.json")
    private let diario = ProcessInfo.processInfo.environment["VIDOR_TESTE"] != nil

    private func anota(_ s: String) {
        guard diario else { return }
        let f = FileManager.default.urls(for: .documentDirectory, in: .userDomainMask)[0].appendingPathComponent("diario.txt")
        let l = Data("\(Date()) \(atras ? "ATRAS" : "FRENTE") \(s)\n".utf8)
        if let h = try? FileHandle(forWritingTo: f) { h.seekToEndOfFile(); h.write(l); try? h.close() } else { try? l.write(to: f) }
    }

    override func viewDidLoad() {
        super.viewDidLoad()
        view.backgroundColor = UIColor { $0.userInterfaceStyle == .dark ? UIColor(red: 10/255, green: 13/255, blue: 20/255, alpha: 1) : .white }
        try? FileManager.default.createDirectory(at: arquivo.deletingLastPathComponent(), withIntermediateDirectories: true)
        if let d = try? Data(contentsOf: arquivo), let j = try? JSONDecoder().decode([String: String].self, from: d) { guardado = j; j.forEach { motor.receber($0, $1) } }
        if let s = try? String(contentsOf: arquivo.deletingLastPathComponent().appendingPathComponent("brasil.json"), encoding: .utf8) { motor.receber("vradar_br", s) }
        DispatchQueue.global(qos: .userInitiated).async {
            let b = self.motor.carregarBrasil()
            DispatchQueue.main.async { self.motor.brasil = b; self.anota("brasil \(b.count)") }
        }
        gps.delegate = self
        gps.desiredAccuracy = kCLLocationAccuracyBestForNavigation
        gps.activityType = .automotiveNavigation
        gps.pausesLocationUpdatesAutomatically = false

        let c = WKWebViewConfiguration()
        c.setURLSchemeHandler(Arquivos(), forURLScheme: "vidor")
        let g = (try? JSONEncoder().encode(guardado)).flatMap { String(data: $0, encoding: .utf8) } ?? "{}"
        let ponte = ((try? String(contentsOf: Bundle.main.bundleURL.appendingPathComponent("ponte.js"), encoding: .utf8)) ?? "").replacingOccurrences(of: "/*GUARDADO*/{}", with: g)
        c.userContentController.addUserScript(WKUserScript(source: ponte, injectionTime: .atDocumentStart, forMainFrameOnly: true))
        c.userContentController.add(self, name: "v")
        web = WKWebView(frame: .zero, configuration: c)
        web.uiDelegate = self
        web.navigationDelegate = self
        web.isOpaque = false
        web.backgroundColor = .clear
        web.scrollView.contentInsetAdjustmentBehavior = .never
        web.translatesAutoresizingMaskIntoConstraints = false
        view.addSubview(web)
        NSLayoutConstraint.activate([web.topAnchor.constraint(equalTo: view.topAnchor), web.bottomAnchor.constraint(equalTo: view.bottomAnchor), web.leadingAnchor.constraint(equalTo: view.leadingAnchor), web.trailingAnchor.constraint(equalTo: view.trailingAnchor)])
        web.load(URLRequest(url: URL(string: "vidor://app/")!))
    }

    func userContentController(_ u: WKUserContentController, didReceive m: WKScriptMessage) {
        guard let d = m.body as? [String: Any], let t = d["t"] as? String else { return }
        switch t {
        case "g":
            guard let k = d["k"] as? String, let v = d["v"] as? String, guardado[k] != v else { return }
            if k == "vradar_br" {   // lista grande: arquivo próprio
                let f = arquivo.deletingLastPathComponent().appendingPathComponent("brasil.json")
                DispatchQueue.main.async { self.motor.receber(k, v); self.anota("baixados \(self.motor.baixados.count)") }
                DispatchQueue.global(qos: .utility).async { try? Data(v.utf8).write(to: f, options: .atomic) }
                return
            }
            guardado[k] = v
            motor.receber(k, v)
            if let j = try? JSONEncoder().encode(guardado) { try? j.write(to: arquivo, options: .atomic) }
        case "ini": ligar()
        case "par": desligar()
        case "uma": querUma = true; permissao(); if let l = ultima, l.timestamp.timeIntervalSinceNow > -30 { mandar(l) } else if liberada { gps.requestLocation() } else if negada { js("__erro(1)") }
        case "fala": if let x = d["x"] as? String, (motor.cfg["voz"] ?? "1") == "1" { som.falar(x, espera: 0.2) }
        case "teste": som.bip(3, 1500); if (motor.cfg["voz"] ?? "1") == "1" { som.falar("Radar a 300 metros. Limite 60.", espera: 0.8) }
        case "copia": UIPasteboard.general.string = d["x"] as? String
        default: break
        }
    }

    private var negada: Bool { gps.authorizationStatus == .denied || gps.authorizationStatus == .restricted }
    private var liberada: Bool { gps.authorizationStatus == .authorizedWhenInUse || gps.authorizationStatus == .authorizedAlways }

    private func pedirAjustes() {
        guard presentedViewController == nil else { return }
        let a = UIAlertController(title: "Localização desligada", message: "Toque em Abrir Ajustes > Localização e escolha \"Durante o Uso do App\", com Localização Precisa ligada. Depois volte e toque em Iniciar.", preferredStyle: .alert)
        a.addAction(UIAlertAction(title: "Agora não", style: .cancel))
        a.addAction(UIAlertAction(title: "Abrir Ajustes", style: .default) { _ in UIApplication.shared.open(URL(string: UIApplication.openSettingsURLString)!) })
        present(a, animated: true)
    }

    private func permissao() { if gps.authorizationStatus == .notDetermined { gps.requestWhenInUseAuthorization() } }

    private func ligar() {
        if negada { js("__erro(1)"); pedirAjustes(); return }
        permissao()
        ligado = true
        motor.iniciar(agora: Date().timeIntervalSince1970)
        gps.allowsBackgroundLocationUpdates = true
        gps.showsBackgroundLocationIndicator = true
        if liberada { gps.startUpdatingLocation() }   // senão, começa quando você responder à pergunta
        UIApplication.shared.isIdleTimerDisabled = true
        som.bip(1, 1500)
        relogio?.invalidate()
        relogio = Timer.scheduledTimer(withTimeInterval: 15, repeats: true) { _ in self.conferir() }
        anota("ligou")
    }

    private func desligar() {
        ligado = false
        gps.stopUpdatingLocation()
        gps.allowsBackgroundLocationUpdates = false
        UIApplication.shared.isIdleTimerDisabled = false
        relogio?.invalidate(); relogio = nil
        anota("desligou")
    }

    private func conferir() {
        guard ligado, motor.deveDesligar(agora: Date().timeIntervalSince1970) else { return }
        desligar()
        if !atras { pararTela() }
    }

    private func pararTela() { js("{const b=document.getElementById('ini');if(b&&b.textContent==='Parar'){b.click();document.getElementById('estado').textContent='Desligou sozinho: carro parado'}}") }

    private func js(_ s: String) { web.evaluateJavaScript(s + ";0", completionHandler: { _, e in if let e = e { self.anota("erro js \(e)") } }) }

    private func linha(_ l: CLLocation) -> [Double] { [l.coordinate.latitude, l.coordinate.longitude, l.speed, l.course, l.horizontalAccuracy, (l.timestamp.timeIntervalSince1970 * 1000).rounded()] }

    private func mandar(_ l: CLLocation) { js("__pos([\(linha(l))])") }

    func locationManager(_ m: CLLocationManager, didUpdateLocations ls: [CLLocation]) {
        guard let l = ls.last, l.horizontalAccuracy >= 0 else { return }
        if ligado {
            let r = l.course >= 0 && l.speed > 1.4 ? l.course : nil
            for a in motor.posicao(a: l.coordinate.latitude, o: l.coordinate.longitude, vel: max(0, l.speed) * 3.6, rumo: r, precisao: l.horizontalAccuracy, agora: Date().timeIntervalSince1970) {
                anota("\(a)")
                switch a {
                case .fala(let t): if (motor.cfg["voz"] ?? "1") == "1" { som.falar(t, espera: 0.75) }
                case .bip(let n, let f): som.bip(n, f)
                case .desligar: break
                }
            }
            conferir()
        }
        ultima = l
        if atras {
            if let u = espera.last, Geo.dist(u[0], u[1], l.coordinate.latitude, l.coordinate.longitude) < 200 { return }
            espera.append(linha(l))
            if espera.count > 6000 { espera.removeFirst(1000) }
        } else if ligado || querUma { querUma = false; mandar(l) }
    }

    func locationManager(_ m: CLLocationManager, didFailWithError e: Error) {
        if gps.authorizationStatus == .notDetermined { return }   // ainda não respondeu à pergunta
        let n = negada ? 1 : 2
        if !atras { js("__erro(\(n))") }
    }

    func locationManagerDidChangeAuthorization(_ m: CLLocationManager) {
        if negada, ligado || querUma { js("__erro(1)"); if ligado { desligar() }; return }
        guard liberada else { return }
        if ligado { m.startUpdatingLocation() } else if querUma { m.requestLocation() }
    }

    func foiParaTras() { atras = true; espera = []; js("window.__pausa=true"); anota("foi para tras") }

    func voltou() {
        guard atras else { return }
        if let l = ultima, ligado { espera.append(linha(l)) }
        atras = false
        anota("voltou com \(espera.count) posicoes")
        let L = "[" + espera.map { "\($0)" }.joined(separator: ",") + "]"
        espera = []
        js("__pos(\(L));window.__pausa=false;document.dispatchEvent(new Event('visibilitychange'))")
        if !ligado { pararTela() }
    }

    // Se o iPhone fechar a tela por falta de memória, os avisos continuam e a tela é refeita
    func webViewWebContentProcessDidTerminate(_ w: WKWebView) { recomecar = ligado; anota("tela caiu"); w.load(URLRequest(url: URL(string: "vidor://app/")!)) }
    func webView(_ w: WKWebView, didFinish n: WKNavigation!) {
        anota("tela pronta")
        if recomecar { recomecar = false; js("document.getElementById('ini').click()") }
        if diario { DispatchQueue.main.asyncAfter(deadline: .now() + 2) { self.js("document.getElementById('ini').click()") } }
        if ProcessInfo.processInfo.environment["VIDOR_TESTE"] == "brasil" { DispatchQueue.main.asyncAfter(deadline: .now() + 22) { self.js("document.getElementById('verbr').click()") } }
    }

    // Links e telefones abrem fora do app
    func webView(_ w: WKWebView, decidePolicyFor a: WKNavigationAction, decisionHandler: @escaping (WKNavigationActionPolicy) -> Void) {
        guard let u = a.request.url, u.scheme != "vidor", u.scheme != "about", u.scheme != "blob", a.targetFrame?.isMainFrame ?? true else { decisionHandler(.allow); return }
        if ["https", "tel"].contains(u.scheme ?? ""), a.navigationType == .linkActivated { UIApplication.shared.open(u) }
        decisionHandler(.cancel)
    }
    func webView(_ w: WKWebView, createWebViewWith c: WKWebViewConfiguration, for a: WKNavigationAction, windowFeatures f: WKWindowFeatures) -> WKWebView? {
        if let u = a.request.url, ["https", "tel"].contains(u.scheme ?? "") { UIApplication.shared.open(u) }
        return nil
    }
}
