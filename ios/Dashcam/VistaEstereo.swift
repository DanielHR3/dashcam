import SwiftUI
import AVFoundation
import MediaPlayer
import ExternalAccessory

/// Mira por dónde sale el audio del iPhone. Solo anota mientras la app está abierta o la cámara va en la ventanita.
@MainActor final class ModeloEstereo: ObservableObject {
    @Published private(set) var salida = ""
    @Published private(set) var conectado = false
    @Published private(set) var esInalambrica = false
    @Published private(set) var historial: Historial
    @AppStorage("estereoNombre") private var elegido = ""

    private var sonando: AVAudioPlayer?
    func tocar(_ t: Tono) { sonando = try? AVAudioPlayer(data: t.wav()); sonando?.play() }

    init() {
        historial = UserDefaults.standard.data(forKey: "estereoHistorial").flatMap { try? JSONDecoder().decode(Historial.self, from: $0) } ?? Historial()
        NotificationCenter.default.addObserver(forName: AVAudioSession.routeChangeNotification, object: nil, queue: .main) { [weak self] _ in
            MainActor.assumeIsolated { self?.revisar() }
        }
        revisar()
    }

    func revisar() {
        let p = AVAudioSession.sharedInstance().currentRoute.outputs.first
        salida = p?.portName ?? ""
        esInalambrica = [.bluetoothA2DP, .bluetoothHFP, .bluetoothLE].contains(p?.portType)
        let si = esEstereo(salida)
        // Antes del primer enlace no hay nada que anotar.
        if si || conectado { historial.cambio(conectado: si, .now); guardar() }
        conectado = si
    }
    private func esEstereo(_ n: String) -> Bool {
        !n.isEmpty && (n == elegido || n.localizedCaseInsensitiveContains("pioneer") || n.localizedCaseInsensitiveContains("MVH"))
    }
    /// Si el estéreo tiene otro nombre, se elige una vez.
    func elegir() { elegido = salida; revisar() }
    func borrar() { historial.borrar(); guardar() }
    private func guardar() { UserDefaults.standard.set(try? JSONEncoder().encode(historial), forKey: "estereoHistorial") }
}

struct VistaEstereo: View {
    @ObservedObject var modelo: ModeloEstereo
    @AppStorage("estereoHechos") private var hechos = ""
    @Environment(\.dismiss) private var cerrar
    @Environment(\.openURL) private var abrir

    var body: some View {
        NavigationStack {
            List {
                Section {
                    HStack(spacing: 14) {
                        Image(systemName: modelo.conectado ? "hifispeaker.fill" : "hifispeaker").font(.title2)
                            .foregroundStyle(modelo.conectado ? Color.acento : .secondary).frame(width: 32).accessibilityHidden(true)
                        VStack(alignment: .leading, spacing: 2) {
                            Text(titulo).font(.headline)
                            Text(detalle).font(.subheadline).foregroundStyle(.secondary)
                        }
                    }
                    if !modelo.conectado, modelo.esInalambrica { Button("\(modelo.salida) es mi estéreo") { modelo.elegir() } }
                    Volumen().frame(height: 34).accessibilityLabel("Volumen")
                } footer: {
                    if esIPad { Text("Aquí solo se ve el audio de este iPad. Si el Pioneer está enlazado con el iPhone, su conexión y sus cortes se ven en la app del iPhone.") }
                }
                Section {
                    Button { abrir(URL(string: "https://open.spotify.com/")!) } label: { Label("Abrir Spotify", systemImage: "music.note") }
                    Button { abrir(URL(string: "https://apps.apple.com/app/id1343699460")!) } label: { Label("App de Pioneer en App Store", systemImage: "slider.horizontal.3") }
                }
                Section {
                    if modelo.historial.cortes.isEmpty { Text("Ninguno anotado").foregroundStyle(.secondary) }
                    ForEach(modelo.historial.cortes.prefix(10)) { c in
                        LabeledContent(c.inicio.formatted(.dateTime.day().month(.abbreviated).hour().minute().locale(Locale(identifier: "es_MX"))), value: "\(c.segundos) s")
                    }
                    if !modelo.historial.cortes.isEmpty { Button("Borrar historial", role: .destructive) { modelo.borrar() } }
                } header: { Text("Cortes, hoy \(modelo.historial.deHoy())") } footer: {
                    Text((modelo.historial.deHoy() >= 3 ? "Hoy ya van varios. Empareja de nuevo; si sigue, usa el cable USB. " : "") + "Se anotan con esta app abierta o con la cámara flotando sobre Waze.")
                }
                Section {
                    HStack(spacing: 8) {
                        ForEach(Tono.allCases) { t in
                            Button { modelo.tocar(t) } label: { Text(t.rawValue).font(.subheadline.weight(.semibold)).lineLimit(1).minimumScaleFactor(0.7).frame(maxWidth: .infinity, minHeight: 36) }
                                .buttonStyle(.bordered)
                        }
                    }
                } header: { Text("Probar bocinas") } footer: {
                    Text(modelo.conectado ? "Pausa la música y empieza con el volumen bajo." : "Ahora sonarían en este aparato, no en el estéreo.")
                }
                lista("Para que no se corte", Ajuste.conexion, "Hazlo estacionado. Los menús se abren con la perilla del estéreo.")
                lista("Música sin Bluetooth", Ajuste.cable, "Con el iPhone en el USB del estéreo. Spotify puede seguir usando Bluetooth; las llamadas siempre.")
                lista("Para que suene mejor", Ajuste.sonido, "Si alguno no aparece con ese nombre, tu modelo puede llamarlo distinto.")
                ForEach(EAAccessoryManager.shared().connectedAccessories, id: \.connectionID) { a in
                    Section("Datos del estéreo") {
                        LabeledContent("Modelo", value: "\(a.manufacturer) \(a.modelNumber)")
                        LabeledContent("Versión", value: a.firmwareRevision)
                        ForEach(a.protocolStrings, id: \.self) { Text($0).font(.footnote.monospaced()).textSelection(.enabled) }
                    }
                }
            }
            .navigationTitle("Estéreo").navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .confirmationAction) { Button("Listo") { cerrar() } } }
        }
        .tint(.acento).preferredColorScheme(.dark)
        .onAppear { modelo.revisar() }
    }

    private var esIPad: Bool { UIDevice.current.userInterfaceIdiom == .pad }
    private var titulo: String {
        if modelo.conectado { return "Conectado al estéreo" }
        return esIPad ? "Este iPad no está en el estéreo" : "Sin conexión con el estéreo"
    }
    private var detalle: String {
        if modelo.salida.isEmpty { return "Sin salida de audio" }
        return modelo.conectado ? "\(modelo.salida), \(modelo.esInalambrica ? "por Bluetooth" : "por cable")" : "El audio sale por: \(modelo.salida)"
    }
    private var marcados: Set<String> { Set(hechos.split(separator: ",").map(String.init)) }
    private func lista(_ t: String, _ a: [Ajuste], _ pie: String) -> some View {
        Section {
            ForEach(a) { x in
                let si = marcados.contains(x.id)
                Button { hechos = marcados.symmetricDifference([x.id]).sorted().joined(separator: ",") } label: {
                    HStack(alignment: .top, spacing: 12) {
                        Image(systemName: si ? "checkmark.circle.fill" : "circle").font(.title3).foregroundStyle(si ? Color.acento : .secondary)
                        VStack(alignment: .leading, spacing: 3) {
                            Text(x.titulo).font(.body.weight(.medium)).foregroundStyle(.white)
                            Text(x.camino).font(.subheadline).foregroundStyle(.white.opacity(0.75))
                            Text(x.valor).font(.subheadline.weight(.bold)).foregroundStyle(Color.acento)
                        }
                    }
                }
                .accessibilityAddTraits(si ? .isSelected : [])
            }
        } header: { Text(t) } footer: { Text(pie) }
    }
}

private struct Volumen: UIViewRepresentable {
    func makeUIView(context: Context) -> MPVolumeView { MPVolumeView() }
    func updateUIView(_ v: MPVolumeView, context: Context) {}
}
