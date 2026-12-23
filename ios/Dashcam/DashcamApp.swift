import SwiftUI

@main
struct DashcamApp: App {
    var body: some Scene { WindowGroup { EnVivo() } }
}

private extension Color {
    static let verde = Color(red: 11/255, green: 93/255, blue: 67/255)
    static let raya = Color(red: 242/255, green: 183/255, blue: 5/255)
    static let asfalto = Color(red: 38/255, green: 44/255, blue: 48/255)
}

struct EnVivo: View {
    enum Vista: String, CaseIterable { case ambas = "Las dos", trasera = "Trasera" }
    @StateObject private var camara = CamaraVivo()
    @State private var vista = Vista.ambas
    @Environment(\.scenePhase) private var fase
    @Environment(\.openURL) private var abrir

    var body: some View {
        GeometryReader { g in
            let acostado = g.size.width > g.size.height
            VStack(spacing: 0) {
                if !acostado { letrero }
                imagen.frame(maxWidth: .infinity, maxHeight: acostado ? .infinity : g.size.width * 9 / 16)
                if !acostado { controles; Spacer(minLength: 0); accesos }
            }
        }
        .background(Color.asfalto.ignoresSafeArea())
        .preferredColorScheme(.dark)
        .onChange(of: fase, initial: true) { _, f in
            // Se suelta la cámara al salir, para que Viidure u otra app pueda usarla.
            if f == .active { camara.iniciar() } else if f == .background { camara.detener() }
            UIApplication.shared.isIdleTimerDisabled = f == .active
        }
    }

    private var letrero: some View {
        VStack(alignment: .leading, spacing: 2) {
            Text("Dashcam").font(.system(.largeTitle, weight: .heavy))
            Text(textoEstado).font(.headline)
        }
        .foregroundStyle(.white).frame(maxWidth: .infinity, alignment: .leading).padding(20)
        .background(Color.verde, in: .rect(cornerRadius: 14))
        .overlay(RoundedRectangle(cornerRadius: 11).stroke(.white, lineWidth: 2).padding(4))
        .padding(16).accessibilityElement(children: .combine)
    }
    private var textoEstado: String {
        switch camara.estado {
        case .viendo: "En vivo"
        case .sinCamara: "No encuentro la cámara"
        default: "Buscando la cámara…"
        }
    }

    private var imagen: some View {
        ZStack {
            Color.black
            if let c = camara.cuadro {
                Image(uiImage: vista == .trasera ? trasera(c) : c).resizable().scaledToFit()
                    .accessibilityLabel(vista == .trasera ? "Cámara trasera en vivo" : "Las dos cámaras en vivo")
            } else if camara.estado != .sinCamara { ProgressView().tint(.white) }
        }
    }
    /// La cámara manda la trasera como recuadro arriba a la derecha: 256 x 156 de 640 x 360.
    private func trasera(_ i: UIImage) -> UIImage {
        guard let c = i.cgImage else { return i }
        let e = CGFloat(c.width) / 640
        return c.cropping(to: CGRect(x: 384 * e, y: 0, width: 256 * e, height: 156 * e)).map { UIImage(cgImage: $0) } ?? i
    }

    @ViewBuilder private var controles: some View {
        if camara.estado == .sinCamara {
            VStack(alignment: .leading, spacing: 12) {
                Text("1. Prende la cámara.\n2. En Ajustes, Wi-Fi, elige la red que empieza con ActionCam.\n3. Cierra Viidure y regresa aquí.")
                    .lineSpacing(6)
                Text("Si el iPhone pregunta por la red local, toca Permitir.").foregroundStyle(.secondary)
            }
            .frame(maxWidth: .infinity, alignment: .leading).padding(20)
        } else {
            Picker("Cámara", selection: $vista) { ForEach(Vista.allCases, id: \.self) { Text($0.rawValue) } }
                .pickerStyle(.segmented).controlSize(.large).padding(20)
        }
    }

    private var accesos: some View {
        VStack(spacing: 12) {
            Text("No la mires mientras manejas.").font(.headline).foregroundStyle(.black)
                .padding(.horizontal, 14).padding(.vertical, 8).background(Color.raya, in: .rect(cornerRadius: 4))
            HStack(spacing: 12) {
                acceso("Videos", "play.rectangle", "https://danielhr3.github.io/dashcam/")
                acceso("Waze", "mappin.and.ellipse", "https://waze.com/ul")
                acceso("Spotify", "music.note", "https://open.spotify.com/")
            }
        }.padding(16)
    }
    private func acceso(_ t: String, _ icono: String, _ url: String) -> some View {
        Button { abrir(URL(string: url)!) } label: {
            VStack(spacing: 6) { Image(systemName: icono).font(.title2); Text(t).font(.headline) }
                .frame(maxWidth: .infinity, minHeight: 72)
        }
        .buttonStyle(.plain).foregroundStyle(.white).background(Color.verde, in: .rect(cornerRadius: 12))
    }
}
