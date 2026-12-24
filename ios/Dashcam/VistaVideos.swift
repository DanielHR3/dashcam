import AVKit
import SwiftUI

/// Video ya convertido y guardado dentro de la app.
struct Guardado: Identifiable, Hashable {
    let url: URL
    var id: String { url.lastPathComponent }
    private var partes: [String] { url.deletingPathExtension().lastPathComponent.components(separatedBy: "_") }
    var camara: String { partes.count > 2 ? partes[2] : "Video" }
    var cuando: String {
        guard partes.count > 1, let f = Self.nombre.date(from: partes[0] + "_" + partes[1]) else { return id }
        return f.formatted(.dateTime.day().month(.abbreviated).hour().minute().locale(Locale(identifier: "es_MX")))
    }

    private static let nombre: DateFormatter = {
        let f = DateFormatter(); f.locale = Locale(identifier: "en_US_POSIX"); f.dateFormat = "yyyy-MM-dd_HH-mm-ss"; return f
    }()
    private static let carpeta: URL = {
        let u = URL.documentsDirectory.appendingPathComponent("Videos")
        try? FileManager.default.createDirectory(at: u, withIntermediateDirectories: true); return u
    }()
    static func archivo(_ c: Clip) -> URL {
        carpeta.appendingPathComponent("\(c.fecha.map(nombre.string) ?? "sin-fecha_\(c.num)")_\(c.camara).mp4")
    }
    static func todos() -> [Guardado] {
        ((try? FileManager.default.contentsOfDirectory(at: carpeta, includingPropertiesForKeys: nil)) ?? [])
            .filter { $0.pathExtension == "mp4" }.map(Guardado.init).sorted { $0.id > $1.id }
    }
    static func ordenados(_ c: [Clip]) -> [Clip] {
        c.filter { $0.tipo != "J" }.sorted { ($0.fecha ?? .distantPast, $1.num) > ($1.fecha ?? .distantPast, $0.num) }
    }
}

extension Clip {
    /// La cámara numera aparte cada lente.
    var camara: String { num < 20_000 ? "Enfrente" : (40_000..<50_000).contains(num) ? "Lateral" : "Otra" }
}

struct VistaVideos: View {
    @ObservedObject var modelo: ModeloTarjeta
    let camara: CamaraVivo
    @State private var filtro = "Enfrente"
    @State private var viendo: Guardado?
    @State private var porBajar: Clip?
    @State private var porQuitar: Guardado?
    @Environment(\.dismiss) private var cerrar
    @Environment(\.openURL) private var abrir

    /// La carpeta de Drive es privada: su enlace vive en el equipo (Documents/drive.txt), no en el código.
    private static var respaldo: URL {
        let t = try? String(contentsOf: URL.documentsDirectory.appendingPathComponent("drive.txt"), encoding: .utf8)
        if let u = t.flatMap({ URL(string: $0.trimmingCharacters(in: .whitespacesAndNewlines)) }), u.host() == "drive.google.com" { return u }
        return URL(string: "https://drive.google.com/drive/search?q=Dashcam")!
    }

    private var libre: Bool { !modelo.ocupada && modelo.convirtiendo == nil }

    var body: some View {
        NavigationStack {
            ScrollView {
                LazyVStack(alignment: .leading, spacing: 12) {
                    avance
                    if let m = modelo.mensaje, libre {
                        Label(m, systemImage: modelo.falla ? "exclamationmark.triangle.fill" : "checkmark.circle.fill")
                            .font(.subheadline.weight(.semibold)).frame(maxWidth: .infinity, alignment: .leading).padding(16).modifier(Vidrio(radio: 20))
                    }
                    if !modelo.guardados.isEmpty {
                        Text("Guardados en este equipo").font(.title3.weight(.bold)).padding(.top, 6)
                        ForEach(modelo.guardados) { guardado($0) }
                    }
                    Text("En la cámara").font(.title3.weight(.bold)).padding(.top, 6)
                    if let c = modelo.clips { enCamara(Guardado.ordenados(c)) }
                    else if !modelo.ocupada { boton("Buscar videos", "arrow.clockwise") { modelo.leerVideos(camara) } }
                    boton("Ver el respaldo en Drive", "externaldrive.badge.icloud") { abrir(Self.respaldo) }.padding(.top, 8)
                }
                .foregroundStyle(.white).padding(16)
            }
            .background(Color.noche)
            .navigationTitle("Videos").navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button { modelo.leerVideos(camara) } label: { Image(systemName: "arrow.clockwise") }.disabled(!libre).accessibilityLabel("Actualizar la lista")
                }
                ToolbarItem(placement: .confirmationAction) { Button("Listo") { cerrar() }.disabled(modelo.ocupada) }
            }
        }
        .preferredColorScheme(.dark)
        .interactiveDismissDisabled(modelo.ocupada)
        .onAppear { if libre { modelo.leerVideos(camara) } }
        .fullScreenCover(item: $viendo) { Reproductor(video: $0) }
        .confirmationDialog("¿Descargar este video?", isPresented: .init(get: { porBajar != nil }, set: { if !$0 { porBajar = nil } }), titleVisibility: .visible, presenting: porBajar) { c in
            Button("Descargar") { modelo.bajar(c, camara) }
        } message: { c in Text("Tarda \(tiempo(c)). La cámara deja de grabar mientras se descarga, así que hazlo estacionado.") }
        .confirmationDialog("¿Quitar este video del equipo?", isPresented: .init(get: { porQuitar != nil }, set: { if !$0 { porQuitar = nil } }), titleVisibility: .visible, presenting: porQuitar) { g in
            Button("Quitar", role: .destructive) { modelo.quitar(g) }
        } message: { _ in Text("Solo se quita de la app. No se borra de la tarjeta ni de Fotos.") }
    }

    /// Medido con la cámara real: unos 0.8 MB por segundo.
    private func tiempo(_ c: Clip) -> String {
        let s = c.kb / 800
        return s < 50 ? "menos de un minuto" : s < 90 ? "cerca de un minuto" : "unos \(Int((Double(s) / 60).rounded(.up))) minutos"
    }

    @ViewBuilder private var avance: some View {
        if modelo.ocupada || modelo.convirtiendo != nil {
            VStack(spacing: 12) {
                if case .bajando(let p) = modelo.paso {
                    ProgressView(value: p) { Text("Descargando \(Int(p * 100))%") }.tint(.acento)
                    Text("La cámara no graba mientras tanto. No cierres la app.").font(.footnote).foregroundStyle(.white.opacity(0.8))
                    Button("Detener") { modelo.detener() }.frame(minHeight: 44)
                } else if let p = modelo.convirtiendo {
                    ProgressView(value: p) { Text("Preparando el video \(Int(p * 100))%") }.tint(.acento)
                    Text("La cámara ya está libre para grabar.").font(.footnote).foregroundStyle(.white.opacity(0.8))
                } else { ProgressView("Buscando videos…").tint(.acento) }
            }
            .padding(18).frame(maxWidth: .infinity).modifier(Vidrio(radio: 20))
        }
    }

    private func guardado(_ g: Guardado) -> some View {
        HStack(spacing: 4) {
            Button { viendo = g } label: {
                HStack(spacing: 12) {
                    Image(systemName: "play.circle.fill").font(.largeTitle).foregroundStyle(Color.acento).accessibilityHidden(true)
                    VStack(alignment: .leading, spacing: 2) { Text(g.cuando).font(.body.weight(.semibold)); Text(g.camara).font(.subheadline).foregroundStyle(.white.opacity(0.8)) }
                    Spacer(minLength: 0)
                }
                .contentShape(.rect)
            }
            .buttonStyle(Presion()).accessibilityLabel("Ver video, \(g.cuando), \(g.camara)")
            ShareLink(item: g.url) { Image(systemName: "square.and.arrow.up").font(.title3).frame(width: 44, height: 44) }.accessibilityLabel("Compartir o guardar en Fotos")
            Button { porQuitar = g } label: { Image(systemName: "trash").font(.title3).frame(width: 44, height: 44) }.accessibilityLabel("Quitar del equipo")
        }
        .padding(.leading, 14).padding(.trailing, 6).padding(.vertical, 10).modifier(Vidrio(radio: 20))
    }

    @ViewBuilder private func enCamara(_ todos: [Clip]) -> some View {
        let nombres = ["Enfrente", "Lateral", "Otra"].filter { n in todos.contains { $0.camara == n } }
        if nombres.isEmpty { Text("No hay videos en la tarjeta.").foregroundStyle(.white.opacity(0.8)) }
        if nombres.count > 1 {
            Picker("Cámara", selection: $filtro) { ForEach(nombres, id: \.self) { Text($0) } }.pickerStyle(.segmented)
        }
        let actual = nombres.contains(filtro) ? filtro : nombres.first ?? ""
        LazyVGrid(columns: [GridItem(.adaptive(minimum: 160), spacing: 12)], spacing: 12) {
            ForEach(todos.filter { $0.camara == actual }, id: \.self) { c in
                let ya = modelo.guardados.first { $0.url.lastPathComponent == Guardado.archivo(c).lastPathComponent }
                Button { if let ya { viendo = ya } else { porBajar = c } } label: { ficha(c, ya != nil) }
                    .buttonStyle(Presion()).disabled(ya == nil && !libre)
            }
        }
    }

    private func ficha(_ c: Clip, _ ya: Bool) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            Color.black.aspectRatio(16 / 9, contentMode: .fit)
                .overlay { if let i = modelo.miniaturas[c] { Image(uiImage: i).resizable().scaledToFill() } else { Image(systemName: "video.fill").foregroundStyle(.white.opacity(0.4)) } }
                .clipped()
                .overlay(alignment: .bottomTrailing) {
                    Image(systemName: ya ? "play.circle.fill" : "arrow.down.circle.fill").font(.title).foregroundStyle(.black, Color.acento).padding(8)
                }
            VStack(alignment: .leading, spacing: 2) {
                Text(c.fecha?.formatted(.dateTime.hour().minute().locale(Locale(identifier: "es_MX"))) ?? "Sin hora").font(.body.weight(.semibold))
                HStack(spacing: 4) {
                    if c.protegido { Image(systemName: "lock.fill").accessibilityLabel("Protegido") }
                    Text("\(c.fecha?.formatted(.dateTime.day().month(.abbreviated).locale(Locale(identifier: "es_MX"))) ?? ""), \(max(1, c.kb / 1024)) MB")
                }
                .font(.footnote).foregroundStyle(.white.opacity(0.8))
            }
            .padding(12)
        }
        .frame(maxWidth: .infinity, alignment: .leading).modifier(Vidrio(radio: 20)).clipShape(.rect(cornerRadius: 20, style: .continuous))
    }

    private func boton(_ t: String, _ icono: String, _ accion: @escaping () -> Void) -> some View {
        Button(action: accion) { Label(t, systemImage: icono).font(.headline).frame(maxWidth: .infinity, minHeight: 50).modifier(Vidrio(radio: 20)) }.buttonStyle(Presion())
    }
}

private struct Reproductor: View {
    let video: Guardado
    @State private var player: AVPlayer?
    @Environment(\.dismiss) private var cerrar
    var body: some View {
        NavigationStack {
            VideoPlayer(player: player).ignoresSafeArea(edges: .bottom).background(.black)
                .navigationTitle(video.cuando).navigationBarTitleDisplayMode(.inline)
                .toolbar {
                    ToolbarItem(placement: .cancellationAction) { ShareLink(item: video.url) }
                    ToolbarItem(placement: .confirmationAction) { Button("Listo") { cerrar() } }
                }
        }
        .preferredColorScheme(.dark)
        .onAppear { let p = AVPlayer(url: video.url); player = p; p.play() }
        .onDisappear { player?.pause() }
    }
}
