import CoreLocation
import Foundation

/// Convierte lo que da el GPS en km/h. Si el dato es malo o viejo no muestra nada: mejor vacío que equivocado.
struct Velocidad {
    static func kmh(metrosPorSegundo v: Double, margen: Double, hace: TimeInterval) -> Int? {
        guard v >= 0, margen >= 0, margen <= 3, hace < 5 else { return nil }
        return v < 0.8 ? 0 : Int((v * 3.6).rounded())   // parado, el GPS baila un poco
    }
}

/// Velocidad por GPS. No guarda ni manda la ubicación. Se prende la primera vez que la tocas.
@MainActor final class Velocimetro: NSObject, ObservableObject, CLLocationManagerDelegate {
    @Published private(set) var kmh: Int?
    @Published private(set) var prendido = UserDefaults.standard.bool(forKey: "velocimetro")
    @Published private(set) var sinPermiso = false
    private let gps = CLLocationManager()
    private var reloj: Timer?, ultimo = Date.distantPast

    override init() {
        super.init()
        gps.delegate = self
        gps.desiredAccuracy = kCLLocationAccuracyBestForNavigation
        gps.activityType = .automotiveNavigation
        gps.pausesLocationUpdatesAutomatically = false
    }
    func alternar() {
        prendido.toggle(); UserDefaults.standard.set(prendido, forKey: "velocimetro")
        if prendido { iniciar() } else { detener() }
    }
    func iniciar() {
        guard prendido, reloj == nil else { return }
        if gps.authorizationStatus == .notDetermined { gps.requestWhenInUseAuthorization() }
        gps.allowsBackgroundLocationUpdates = true   // para que siga en la ventanita, encima de otra app
        gps.startUpdatingLocation()
        reloj = Timer.scheduledTimer(withTimeInterval: 1, repeats: true) { [weak self] _ in
            MainActor.assumeIsolated { if let self, Date().timeIntervalSince(self.ultimo) >= 5 { self.kmh = nil } }
        }
    }
    func detener() { gps.stopUpdatingLocation(); reloj?.invalidate(); reloj = nil; kmh = nil }

    nonisolated func locationManager(_ m: CLLocationManager, didUpdateLocations l: [CLLocation]) {
        guard let p = l.last else { return }
        let v = Velocidad.kmh(metrosPorSegundo: p.speed, margen: p.speedAccuracy, hace: -p.timestamp.timeIntervalSinceNow), f = p.timestamp
        Task { @MainActor in if self.reloj != nil, let v { self.kmh = v; self.ultimo = f } }
    }
    nonisolated func locationManager(_ m: CLLocationManager, didFailWithError e: Error) {}
    nonisolated func locationManagerDidChangeAuthorization(_ m: CLLocationManager) {
        let no = [.denied, .restricted].contains(m.authorizationStatus)
        Task { @MainActor in self.sinPermiso = no }
    }
}
