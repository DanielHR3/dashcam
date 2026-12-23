import SwiftUI

@main
struct DashcamApp: App {
    var body: some Scene { WindowGroup { EnVivo() } }
}

extension Color {
    static let ambar = Color(red: 255/255, green: 198/255, blue: 41/255)
    static let noche = Color(red: 14/255, green: 19/255, blue: 25/255)
    static let panel = Color(red: 30/255, green: 38/255, blue: 46/255)
    static let rojoVivo = Color(red: 255/255, green: 69/255, blue: 58/255)
}

struct EnVivo: View {
    @StateObject private var camara = CamaraVivo()
    @StateObject private var flotante = Flotante()
    @StateObject private var tarjeta = ModeloTarjeta()
    @State private var verTarjeta = UserDefaults.standard.bool(forKey: "abrirTarjeta")  // -abrirTarjeta 1 al probar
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
        .background { Fondo(imagen: camara.cuadro).ignoresSafeArea() }
        .preferredColorScheme(.dark)
        .animation(quieto ? nil : .snappy(duration: 0.35), value: segundaGrande)
        .animation(quieto ? nil : .easeOut(duration: 0.3), value: camara.estado)
        .onReceive(camara.$cuadro) { c in
            if let c { flotante.mostrar(verSegunda ? segunda(c) : c) } else if flotante.activa { flotante.sinSenal() }
        }
        .onChange(of: camara.estado) { _, e in
            if e == .viendo, !camara.porCable, !flotante.activa, fase == .active { tarjeta.limpiezaSemanal(camara) }
        }
        .sheet(isPresented: $verTarjeta) { VistaTarjeta(modelo: tarjeta, camara: camara) }
        .onAppear {
            flotante.preparar()
            flotante.alCerrar = { if UIApplication.shared.applicationState == .background { camara.detener() } }
        }
        .onChange(of: fase, initial: true) { _, f in
            if f == .active { if !tarjeta.ocupada { camara.iniciar() } } else if f == .background { tarjeta.detener(); soltarSiNoFlota() }
            UIApplication.shared.isIdleTimerDisabled = f == .active
        }
    }

    /// Por cable no se sabe si la imagen trae las dos cámaras, así que se muestra completa.
    private var hayDos: Bool { imagenes != nil && !camara.porCable }
    private var verSegunda: Bool { segundaGrande && !camara.porCable }

    /// Al salir se suelta la cámara, para que Viidure u otra app pueda usarla, salvo que siga en la ventanita.
    private func soltarSiNoFlota() {
        let t = UIApplication.shared.beginBackgroundTask()
        DispatchQueue.main.asyncAfter(deadline: .now() + 2) {
            if UIApplication.shared.applicationState == .background, !flotante.activa { camara.detener() }
            UIApplication.shared.endBackgroundTask(t)
        }
    }

    /// Abre Waze donde se quedó, con la cámara flotando encima si hay video.
    private func irAWaze() {
        let ir = { abrir(URL(string: "waze://")!) { si in if !si { abrir(URL(string: "https://waze.com/ul")!) } } }
        if camara.estado == .viendo { flotante.abrir(ir) } else { ir() }
    }

    // MARK: Acomodos
    private func apilada(_ ancho: CGFloat, _ alto: CGFloat) -> some View {
        ScrollView {
            VStack(spacing: 14) {
                principal
                if camara.estado == .sinCamara { ayuda } else if hayDos { selector; otra }
                Spacer(minLength: 0)
                acciones
            }
            .padding(.horizontal, ancho > 600 ? 28 : 12).padding(.vertical, 8).frame(minHeight: alto)
        }
        .scrollBounceBehavior(.basedOnSize)
    }

    private func columnas(_ ancho: CGFloat) -> some View {
        HStack(spacing: 16) {
            principal.frame(maxHeight: .infinity)
            VStack(spacing: 16) {
                if camara.estado == .sinCamara { ayuda } else if hayDos { otra; selector }
                Spacer(minLength: 0)
                acciones
            }
            .frame(width: ancho * 0.36)
        }
        .padding(16)
    }

    private var completa: some View {
        HStack(spacing: 12) {
            principal.frame(maxHeight: .infinity)
            VStack(spacing: 10) { if hayDos { otra }; Spacer(minLength: 0); botonWaze }.containerRelativeFrame(.horizontal) { a, _ in a * 0.28 }
        }
        .padding(.vertical, 8)
    }

    /// La vista que no está en grande. Al tocarla se intercambian.
    @ViewBuilder private var otra: some View {
        if let (toda, dos) = imagenes {
            let i = verSegunda ? toda : dos
            Button { segundaGrande.toggle() } label: {
                Image(uiImage: i).resizable().interpolation(.high).scaledToFit()
                    .overlay(alignment: .topLeading) {
                        Text(verSegunda ? "Completa" : "Lateral").font(.subheadline.weight(.bold)).foregroundStyle(.white)
                            .padding(.horizontal, 13).padding(.vertical, 8).background(.black.opacity(0.6), in: .capsule).padding(12)
                    }
                    .modifier(Parabrisas(radio: 26)).frame(maxHeight: 300)
            }
            .buttonStyle(Presion())
            .accessibilityLabel(verSegunda ? "Ver completa en grande" : "Ver cámara lateral en grande")
        }
    }

    // MARK: Piezas
    /// Al tocarla cambia entre las dos imágenes.
    private var principal: some View {
        Button { if hayDos { segundaGrande.toggle() } } label: { pantalla }
            .buttonStyle(Presion())
            .accessibilityHint(hayDos ? "Toca para cambiar de cámara" : "")
    }

    private var pantalla: some View {
        ZStack {
            LinearGradient(colors: [.panel, .black], startPoint: .top, endPoint: .bottom)
            CapaVideo(capa: flotante.capa).opacity(camara.cuadro == nil ? 0 : 1).accessibilityHidden(true)
            if let (toda, dos) = imagenes {
                Image(uiImage: verSegunda ? dos : toda).resizable().interpolation(.high).scaledToFit()
                    .id(verSegunda).transition(.opacity)
                    .accessibilityLabel(verSegunda ? "Cámara lateral en vivo" : "Todas las cámaras en vivo")
            } else if camara.estado == .sinCamara {
                Image(systemName: "video.slash.fill").font(.system(size: 42)).foregroundStyle(.white.opacity(0.7)).accessibilityHidden(true)
            } else { ProgressView().controlSize(.large).tint(.ambar) }
        }
        .aspectRatio(16 / 9, contentMode: .fit)
        .overlay(alignment: .topLeading) { estado.padding(12) }
        .modifier(Parabrisas(radio: 26))
    }

    private var estado: some View {
        HStack(spacing: 8) {
            Circle().fill(camara.estado == .viendo ? Color.rojoVivo : .white.opacity(0.55)).frame(width: 10, height: 10)
                .shadow(color: camara.estado == .viendo ? .rojoVivo : .clear, radius: 5)
            Text(textoEstado).font(.subheadline.weight(.bold))
        }
        .foregroundStyle(.white).padding(.horizontal, 13).padding(.vertical, 8)
        .background(.black.opacity(0.6), in: .capsule)
        .accessibilityElement(children: .combine)
    }
    private var textoEstado: String {
        if tarjeta.ocupada { return "Limpiando la tarjeta…" }
        return switch camara.estado {
        case .viendo: camara.porCable ? "En vivo por cable" : "En vivo"
        case .sinCamara: "No encuentro la cámara"
        default: "Buscando la cámara…"
        }
    }

    private var selector: some View {
        HStack(spacing: 4) {
            opcion("Completa", "rectangle.split.2x1.fill", false)
            opcion("Lateral", "arrow.triangle.2.circlepath.camera.fill", true)
        }
        .padding(4).modifier(Vidrio(radio: 28))
    }
    private func opcion(_ t: String, _ icono: String, _ valor: Bool) -> some View {
        Button { segundaGrande = valor } label: {
            Label(t, systemImage: icono).font(.subheadline.weight(.semibold)).lineLimit(1).minimumScaleFactor(0.8)
                .foregroundStyle(segundaGrande == valor ? .black : .white)
                .frame(maxWidth: .infinity, minHeight: 44)
                .background { if segundaGrande == valor { Capsule().fill(Color.ambar.gradient) } }
        }
        .buttonStyle(Presion())
        .accessibilityAddTraits(segundaGrande == valor ? .isSelected : [])
    }

    private var ayuda: some View {
        VStack(alignment: .leading, spacing: 14) {
            paso("power", "Prende la cámara")
            paso("wifi", "En Ajustes, Wi-Fi, elige la red que empieza con ActionCam")
            paso("xmark.app", "Cierra Viidure y regresa aquí")
            Text("Si pregunta por la red local, toca Permitir.").font(.subheadline).foregroundStyle(.white.opacity(0.8))
        }
        .padding(20).frame(maxWidth: .infinity, alignment: .leading)
        .modifier(Vidrio(radio: 26))
    }
    private func paso(_ icono: String, _ t: String) -> some View {
        HStack(spacing: 14) {
            Image(systemName: icono).font(.title3.weight(.semibold)).foregroundStyle(Color.ambar).frame(width: 28).accessibilityHidden(true)
            Text(t).font(.body.weight(.medium)).foregroundStyle(.white)
        }
    }

    private var acciones: some View {
        HStack(spacing: 8) {
            botonWaze
            chico("Videos", "play.fill") { abrir(URL(string: "https://danielhr3.github.io/dashcam/")!) }
            chico("Tarjeta", "sdcard.fill") { verTarjeta = true }
            chico("Spotify", "music.note") { abrir(URL(string: "https://open.spotify.com/")!) }
        }
    }
    private var botonWaze: some View {
        Button(action: irAWaze) {
            HStack(spacing: 8) {
                Image(systemName: "pip.enter").font(.title3.weight(.bold)).accessibilityHidden(true)
                Text(camara.estado == .viendo ? "Waze con cámara" : "Abrir Waze").font(.headline).lineLimit(2).minimumScaleFactor(0.7)
            }
            .foregroundStyle(.black).padding(.horizontal, 8).frame(maxWidth: .infinity, minHeight: 62)
            .background(Color.ambar.gradient, in: .rect(cornerRadius: 22, style: .continuous))
            .shadow(color: .ambar.opacity(0.28), radius: 14, y: 5)
        }
        .buttonStyle(Presion())
    }
    private func chico(_ t: String, _ icono: String, _ accion: @escaping () -> Void) -> some View {
        Button(action: accion) {
            VStack(spacing: 4) {
                Image(systemName: icono).font(.title3).frame(height: 24).accessibilityHidden(true)
                Text(t).font(.caption.weight(.semibold)).lineLimit(1).minimumScaleFactor(0.8)
            }
            .foregroundStyle(.white).frame(width: 64).frame(minHeight: 62).modifier(Vidrio(radio: 22))
        }
        .buttonStyle(Presion())
    }

    private func segunda(_ i: UIImage) -> UIImage {
        guard let c = i.cgImage else { return i }
        let e = CGFloat(c.width) / 640, z = camara.acomodo.segunda
        return c.cropping(to: CGRect(x: z.minX * e, y: z.minY * e, width: z.width * e, height: z.height * e)).map { UIImage(cgImage: $0) } ?? i
    }
}
