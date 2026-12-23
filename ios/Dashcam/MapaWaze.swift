import CoreLocation
import SwiftUI
import WebKit

/// Mapa público de Waze con tráfico. No da indicaciones de voz: para eso está el botón que abre Waze.
struct MapaWaze: View {
    @StateObject private var lugar = Lugar()
    @State private var falla = false
    @State private var intento = 0
    @Environment(\.scenePhase) private var fase

    var body: some View {
        ZStack {
            Color(red: 40/255, green: 48/255, blue: 54/255)
            if let c = lugar.centro {
                Pagina(centro: c, intento: intento, falla: $falla)
                if falla { mensaje("wifi.slash", "El mapa necesita internet", "Reintentar") { falla = false; intento += 1 } }
            } else if lugar.negado {
                mensaje("location.slash.fill", "Permite tu ubicación para ver el mapa", "Abrir Ajustes") {
                    if let u = URL(string: UIApplication.openSettingsURLString) { UIApplication.shared.open(u) }
                }
            } else {
                VStack(spacing: 10) { ProgressView().tint(.white); Text("Buscando tu ubicación…").font(.subheadline.weight(.medium)) }.foregroundStyle(.white)
            }
        }
        .modifier(Parabrisas(radio: 26))
        .onChange(of: fase, initial: true) { _, f in if f == .active { lugar.iniciar() } else if f == .background { lugar.detener() } }
        .accessibilityLabel("Mapa de Waze")
    }

    private func mensaje(_ icono: String, _ t: String, _ boton: String, _ accion: @escaping () -> Void) -> some View {
        VStack(spacing: 12) {
            Image(systemName: icono).font(.title).accessibilityHidden(true)
            Text(t).font(.headline).multilineTextAlignment(.center)
            Button(boton, action: accion).font(.headline).foregroundStyle(.black).padding(.horizontal, 20).frame(minHeight: 44)
                .background(Color.ambar, in: .capsule)
        }
        .foregroundStyle(.white).padding(16).frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(Color(red: 40/255, green: 48/255, blue: 54/255))
    }
}

/// Ubicación aproximada, solo con la app abierta. Se avisa cada 500 m para no recargar el mapa a cada rato.
@MainActor
final class Lugar: NSObject, ObservableObject, CLLocationManagerDelegate {
    @Published private(set) var centro: CLLocationCoordinate2D?
    @Published private(set) var negado = false
    private let gps = CLLocationManager()

    override init() {
        super.init()
        gps.delegate = self
        gps.desiredAccuracy = kCLLocationAccuracyHundredMeters
        gps.distanceFilter = 500
    }
    func iniciar() {
        revisar()
    }
    func detener() { gps.stopUpdatingLocation() }
    private func revisar() {
        switch gps.authorizationStatus {
        case .notDetermined: gps.requestWhenInUseAuthorization()
        case .denied, .restricted: negado = true; centro = nil
        default: negado = false; gps.startUpdatingLocation()
        }
    }
    nonisolated func locationManagerDidChangeAuthorization(_ m: CLLocationManager) {
        Task { @MainActor in if UIApplication.shared.applicationState != .background { self.iniciar() } }
    }
    nonisolated func locationManager(_ m: CLLocationManager, didUpdateLocations l: [CLLocation]) {
        guard let c = l.last?.coordinate else { return }
        Task { @MainActor in self.centro = c }
    }
    nonisolated func locationManager(_ m: CLLocationManager, didFailWithError e: Error) {}
}

private struct Pagina: UIViewRepresentable {
    let centro: CLLocationCoordinate2D
    let intento: Int
    @Binding var falla: Bool

    func makeCoordinator() -> Guia { Guia(falla: $falla) }
    func makeUIView(context: Context) -> WKWebView {
        let c = WKWebViewConfiguration()
        c.websiteDataStore = .nonPersistent()
        let w = WKWebView(frame: .zero, configuration: c)
        w.isOpaque = false; w.backgroundColor = .clear
        w.navigationDelegate = context.coordinator
        return w
    }
    func updateUIView(_ w: WKWebView, context: Context) {
        // Tres decimales (unos 100 m) bastan para centrar el mapa.
        let u = String(format: "https://embed.waze.com/es-419/iframe?zoom=15&lat=%.3f&lon=%.3f&pin=1", locale: Locale(identifier: "en_US_POSIX"), centro.latitude, centro.longitude)
        let clave = u + "#\(intento)"
        guard context.coordinator.clave != clave, let url = URL(string: u) else { return }
        context.coordinator.clave = clave
        w.load(URLRequest(url: url, timeoutInterval: 15))
    }

    final class Guia: NSObject, WKNavigationDelegate {
        var clave = ""
        private let falla: Binding<Bool>
        init(falla: Binding<Bool>) { self.falla = falla }
        func webView(_ w: WKWebView, didFinish n: WKNavigation!) { falla.wrappedValue = false }
        func webView(_ w: WKWebView, didFail n: WKNavigation!, withError e: Error) { avisar(e) }
        func webView(_ w: WKWebView, didFailProvisionalNavigation n: WKNavigation!, withError e: Error) { avisar(e) }
        private func avisar(_ e: Error) { if (e as NSError).code != NSURLErrorCancelled { falla.wrappedValue = true } }
        // Los toques en enlaces no sacan al mapa de su lugar.
        func webView(_ w: WKWebView, decidePolicyFor a: WKNavigationAction, decisionHandler d: @escaping @MainActor (WKNavigationActionPolicy) -> Void) {
            d(a.navigationType == .linkActivated ? .cancel : .allow)
        }
    }
}
