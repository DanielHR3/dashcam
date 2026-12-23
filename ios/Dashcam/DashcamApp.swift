import SwiftUI

@main
struct DashcamApp: App {
    var body: some Scene { WindowGroup { EnVivo() } }
}

extension Color {
    static let verde = Color(red: 11/255, green: 93/255, blue: 67/255)
    static let verdeClaro = Color(red: 20/255, green: 128/255, blue: 92/255)
    static let raya = Color(red: 242/255, green: 183/255, blue: 5/255)
    static let asfalto = Color(red: 27/255, green: 32/255, blue: 36/255)
}

struct EnVivo: View {
    @StateObject private var camara = CamaraVivo()
    @State private var segundaGrande = false
    @Environment(\.scenePhase) private var fase
    @Environment(\.openURL) private var abrir
    @Environment(\.accessibilityReduceMotion) private var quieto

    private var imagenes: (UIImage, UIImage)? { camara.cuadro.map { ($0, segunda($0)) } }

    var body: some View {
        GeometryReader { g in
            let ancho = g.size.width, alto = g.size.height
            Group {
                if ancho > alto && alto < 500 { completa }                 // iPhone acostado
                else if ancho > alto { columnas(ancho) }                  // iPad acostado
                else { apilada(ancho, alto) }
            }
            .frame(width: ancho, height: alto)
        }
        .background { Fondo(imagen: camara.cuadro, avanza: camara.estado == .viendo && !quieto).ignoresSafeArea() }
        .preferredColorScheme(.dark)
        .animation(quieto ? nil : .snappy(duration: 0.35), value: segundaGrande)
        .animation(quieto ? nil : .easeOut(duration: 0.3), value: camara.estado)
        .onChange(of: fase, initial: true) { _, f in
            // Se suelta la cámara al salir, para que Viidure u otra app pueda usarla.
            if f == .active { camara.iniciar() } else if f == .background { camara.detener() }
            UIApplication.shared.isIdleTimerDisabled = f == .active
        }
    }

    /// Por cable no se sabe si la imagen trae las dos cámaras, así que se muestra completa.
    private var hayDos: Bool { imagenes != nil && !camara.porCable }
    private var verSegunda: Bool { segundaGrande && !camara.porCable }

    // MARK: Acomodos
    private func apilada(_ ancho: CGFloat, _ alto: CGFloat) -> some View {
        let margen: CGFloat = ancho > 600 ? 32 : 16
        return ScrollView { VStack(spacing: 16) {
            letrero
            principal
            if hayDos {
                HStack(alignment: .center, spacing: 16) {
                    miniatura.frame(width: (ancho - margen * 2) * 0.46)
                    explicacion
                }
            } else if camara.estado == .sinCamara { ayuda }
            Spacer(minLength: 0)
            aviso
            HStack(spacing: 12) { accesos }
        }
        .padding(.horizontal, margen).padding(.vertical, 12).frame(minHeight: alto) }
        .scrollBounceBehavior(.basedOnSize)
    }

    private func columnas(_ ancho: CGFloat) -> some View {
        HStack(alignment: .top, spacing: 24) {
            VStack(spacing: 20) { principal; aviso }.frame(maxHeight: .infinity)
            VStack(spacing: 16) {
                letrero
                if hayDos { miniatura; explicacion } else if camara.estado == .sinCamara { ayuda }
                Spacer(minLength: 0)
                accesos
            }
            .frame(width: min(340, ancho * 0.31))
        }
        .padding(24)
    }

    private var completa: some View {
        ZStack(alignment: .bottomTrailing) {
            principal.frame(maxWidth: .infinity, maxHeight: .infinity)
            if hayDos { miniatura.frame(width: 170).padding(12) }
        }
    }

    // MARK: Piezas
    private var letrero: some View {
        HStack(spacing: 14) {
            VStack(alignment: .leading, spacing: 0) {
                Text("Dashcam").font(.system(.title, weight: .heavy))
                Text(textoEstado).font(.headline)
            }
            Spacer(minLength: 0)
            Senal(viva: camara.estado == .viendo, quieta: quieto)
        }
        .foregroundStyle(.white).padding(.horizontal, 22).padding(.vertical, 16)
        .background { Placa(radio: 16) }
        .accessibilityElement(children: .combine)
    }
    private var textoEstado: String {
        switch camara.estado {
        case .viendo: camara.porCable ? "En vivo por cable" : "En vivo"
        case .sinCamara: "No encuentro la cámara"
        default: "Buscando la cámara…"
        }
    }

    private var principal: some View {
        ZStack {
            Color.black
            if let (toda, dos) = imagenes {
                Image(uiImage: verSegunda ? dos : toda).resizable().interpolation(.high).scaledToFit()
                    .id(verSegunda).transition(.opacity)
                    .accessibilityLabel(verSegunda ? "Segunda cámara en vivo" : "Cámara de enfrente en vivo")
            } else if camara.estado == .sinCamara {
                Image(systemName: "video.slash.fill").font(.system(size: 44)).foregroundStyle(.white.opacity(0.75)).accessibilityHidden(true)
            } else { ProgressView().controlSize(.large).tint(.white) }
        }
        .aspectRatio(16 / 9, contentMode: .fit)
        .overlay(alignment: .topLeading) {
            if hayDos { etiqueta(segundaGrande ? "Segunda" : "Enfrente").padding(12) }
        }
        .modifier(Parabrisas(radio: 22))
    }

    private var miniatura: some View {
        Button { segundaGrande.toggle() } label: {
            ZStack {
                Color.black
                if let (toda, dos) = imagenes { Image(uiImage: segundaGrande ? toda : dos).resizable().scaledToFit() }
            }
            .aspectRatio(16 / 9.75, contentMode: .fit)
            .overlay(alignment: .bottomLeading) { etiqueta(segundaGrande ? "Enfrente" : "Segunda").padding(8) }
            .modifier(Parabrisas(radio: 14))
        }
        .buttonStyle(Presion())
        .accessibilityLabel(segundaGrande ? "Ver en grande la de enfrente" : "Ver en grande la segunda cámara")
    }

    private var explicacion: some View {
        Label("Toca la imagen chica para verla en grande", systemImage: "arrow.up.left.and.arrow.down.right")
            .font(.subheadline.weight(.medium)).foregroundStyle(.white.opacity(0.88))
            .frame(maxWidth: .infinity, alignment: .leading)
    }

    private func etiqueta(_ t: String) -> some View {
        Text(t).font(.footnote.weight(.bold)).foregroundStyle(.white)
            .padding(.horizontal, 10).padding(.vertical, 5).background(.black.opacity(0.62), in: .capsule)
    }

    private var ayuda: some View {
        VStack(alignment: .leading, spacing: 14) {
            paso("power", "Prende la cámara")
            paso("wifi", "En Ajustes, Wi-Fi, elige la red que empieza con ActionCam")
            paso("xmark.app", "Cierra Viidure y regresa aquí")
            Text("Si pregunta por la red local, toca Permitir.").font(.subheadline).foregroundStyle(.white.opacity(0.8))
        }
        .padding(20).frame(maxWidth: .infinity, alignment: .leading)
        .background(.black.opacity(0.45), in: .rect(cornerRadius: 18))
        .overlay(RoundedRectangle(cornerRadius: 18).strokeBorder(.white.opacity(0.14)))
    }
    private func paso(_ icono: String, _ t: String) -> some View {
        HStack(spacing: 14) {
            Image(systemName: icono).font(.title3.weight(.semibold)).foregroundStyle(Color.raya).frame(width: 28).accessibilityHidden(true)
            Text(t).font(.body.weight(.medium)).foregroundStyle(.white)
        }
    }

    private var aviso: some View {
        Label("No la mires mientras manejas", systemImage: "exclamationmark.triangle.fill")
            .font(.subheadline.weight(.bold)).foregroundStyle(.black)
            .padding(.horizontal, 16).padding(.vertical, 9)
            .background(Color.raya.gradient, in: .rect(cornerRadius: 6)).shadow(color: .black.opacity(0.4), radius: 6, y: 3)
    }

    @ViewBuilder private var accesos: some View {
        acceso("Videos", "play.rectangle.fill", "https://danielhr3.github.io/dashcam/")
        acceso("Waze", "location.fill", "https://waze.com/ul")
        acceso("Spotify", "music.note", "https://open.spotify.com/")
    }
    private func acceso(_ t: String, _ icono: String, _ url: String) -> some View {
        Button { abrir(URL(string: url)!) } label: {
            VStack(spacing: 7) {
                Image(systemName: icono).font(.title2).frame(height: 26).accessibilityHidden(true)
                Text(t).font(.headline).lineLimit(1).minimumScaleFactor(0.7)
            }
            .foregroundStyle(.white).frame(maxWidth: .infinity, minHeight: 80).background { Placa(radio: 14) }
        }
        .buttonStyle(Presion())
    }

    /// La cámara manda la segunda imagen encimada arriba a la derecha: 256 x 156 de 640 x 360.
    private func segunda(_ i: UIImage) -> UIImage {
        guard let c = i.cgImage else { return i }
        let e = CGFloat(c.width) / 640
        return c.cropping(to: CGRect(x: 384 * e, y: 0, width: 256 * e, height: 156 * e)).map { UIImage(cgImage: $0) } ?? i
    }
}
