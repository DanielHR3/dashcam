import SwiftUI

@main
struct DashcamApp: App {
    var body: some Scene { WindowGroup { EnVivo() } }
}

extension Color {
    static let acento = Color(red: 217/255, green: 255/255, blue: 111/255)   // lima de NORTE
    static let noche = Color(red: 9/255, green: 14/255, blue: 25/255)
    static let panel = Color(red: 16/255, green: 23/255, blue: 37/255)
    static let rojoVivo = Color(red: 255/255, green: 69/255, blue: 58/255)
}

enum Vista: String, CaseIterable {
    case trasera = "Trasera", completa = "Completa", lateral = "Lateral"
    var icono: String {
        switch self {
        case .completa: "rectangle.split.2x1.fill"
        case .lateral: "arrow.triangle.2.circlepath.camera.fill"
        case .trasera: "car.rear.fill"
        }
    }
    var descripcion: String { self == .completa ? "Todas las cámaras" : "Cámara \(rawValue.lowercased())" }
}

struct EnVivo: View {
    @StateObject private var camara = CamaraVivo()
    @StateObject private var flotante = Flotante()
    @StateObject private var tarjeta = ModeloTarjeta()
    @State private var verTarjeta = UserDefaults.standard.bool(forKey: "abrirTarjeta")  // -abrirTarjeta 1 al probar
    @State private var videos = UserDefaults.standard.bool(forKey: "abrirVideos")
    @StateObject private var estereo = ModeloEstereo()
    @State private var verEstereo = UserDefaults.standard.bool(forKey: "abrirEstereo")
    @StateObject private var velocimetro = Velocimetro()
    @State private var elegida = Vista.trasera  // sin trasera conectada se ve la completa
    @State private var intento: Date?
    @AppStorage("espejo") private var espejo = false
    @Environment(\.scenePhase) private var fase
    @Environment(\.openURL) private var abrir
    @Environment(\.accessibilityReduceMotion) private var quieto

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
        .animation(quieto ? nil : .snappy(duration: 0.35), value: vista)
        .animation(quieto ? nil : .easeOut(duration: 0.3), value: camara.estado)
        .onReceive(camara.$cuadro) { c in
            if let c { flotante.mostrar(paraVentanita(recorte(c, vista))) } else if flotante.activa { flotante.sinSenal() }
        }
        .onChange(of: camara.estado) { _, e in
            if e == .viendo, !camara.porCable, !flotante.activa, fase == .active { tarjeta.limpiezaSemanal(camara) }
        }
        .sheet(isPresented: $videos) { VistaVideos(modelo: tarjeta, camara: camara) }
        .sheet(isPresented: $verTarjeta) { VistaTarjeta(modelo: tarjeta, camara: camara) }
        .sheet(isPresented: $verEstereo) { VistaEstereo(modelo: estereo) }
        .onAppear {
            flotante.preparar()
            flotante.alCerrar = { if UIApplication.shared.applicationState == .background { camara.detener(); velocimetro.detener() } }
        }
        .onChange(of: fase, initial: true) { _, f in
            if f == .active { velocimetro.iniciar(); if !tarjeta.ocupada { camara.iniciar() } } else if f == .background { tarjeta.detener(); soltarSiNoFlota() }
            UIApplication.shared.isIdleTimerDisabled = f == .active
        }
    }

    /// Por cable no se sabe qué cámaras trae la imagen, así que se muestra completa.
    private var hayVarias: Bool { camara.cuadro != nil && !camara.porCable }
    private var vistas: [Vista] {
        if camara.porCable { return [.completa] }
        return camara.acomodo.trasera == nil ? [.completa, .lateral] : Vista.allCases
    }
    /// Si se desconecta la trasera, se regresa a la completa.
    private var vista: Vista { vistas.contains(elegida) ? elegida : .completa }

    /// Al salir se suelta la cámara, para que Viidure u otra app pueda usarla, salvo que siga en la ventanita.
    private func soltarSiNoFlota() {
        let t = UIApplication.shared.beginBackgroundTask()
        DispatchQueue.main.asyncAfter(deadline: .now() + 2) {
            if UIApplication.shared.applicationState == .background, !flotante.activa { camara.detener(); velocimetro.detener() }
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
                if camara.estado == .sinCamara { ayuda } else if hayVarias { 
                    selector
                    // En el iPhone parado sobra alto: van una bajo la otra y lo llenan.
                    let libre = (alto - (ancho - 24) / proporcion - (Caducidad.aviso() == nil ? 286 : 362)) / 2
                    if ancho < 600, vistas.count > 2, libre > 120 { otras(AnyLayout(VStackLayout(spacing: 12)), alto: min(libre, 220)) }
                    else { otras(AnyLayout(HStackLayout(spacing: 10))) }
                }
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
                if camara.estado == .sinCamara { ayuda } else if hayVarias { otras(AnyLayout(VStackLayout(spacing: 12))); selector }
                Spacer(minLength: 0)
                acciones
            }
            .frame(width: ancho * 0.36)
        }
        .padding(16)
    }

    /// iPhone acostado: el video a todo lo alto y lo demás en una columna.
    private var completa: some View {
        HStack(spacing: 12) {
            principal.frame(maxWidth: .infinity, maxHeight: .infinity)
            VStack(spacing: 8) {
                if camara.estado == .sinCamara { ScrollView { ayuda }.scrollBounceBehavior(.basedOnSize) }
                else if hayVarias { otras(AnyLayout(VStackLayout(spacing: 8))) }
                Spacer(minLength: 0)
                avisoCaducidad
                HStack(spacing: 8) { botonWaze; botonClaude }
                HStack(spacing: 8) {
                    icono("Videos", "play.fill", verVideos)
                    icono("Tarjeta", "sdcard.fill") { verTarjeta = true }
                    icono("Estéreo", "hifispeaker.fill") { verEstereo = true }
                    icono("Spotify", "music.note", verSpotify)
                }
            }
            .containerRelativeFrame(.horizontal) { a, _ in a * (camara.estado == .sinCamara ? 0.46 : 0.28) }
        }
        .padding(.vertical, 8)
    }
    private func verVideos() { videos = true }
    private func verSpotify() { abrir(URL(string: "https://open.spotify.com/")!) }

    /// Las vistas que no están en grande. Al tocar una, pasa a grande.
    @ViewBuilder private func otras(_ acomodo: AnyLayout, alto: CGFloat? = nil) -> some View {
        if let c = camara.cuadro {
            acomodo {
                ForEach(vistas.filter { $0 != vista }, id: \.self) { v in
                    Button { elegida = v } label: {
                        Color.clear.aspectRatio(16 / 9, contentMode: .fit)
                            .overlay { Image(uiImage: recorte(c, v)).resizable().interpolation(.high).scaledToFill() }.clipped()
                            .overlay(alignment: .topLeading) {
                                Text(v.rawValue).font(.subheadline.weight(.bold)).foregroundStyle(.white).lineLimit(1)
                                    .padding(.horizontal, 11).padding(.vertical, 6).background(.black.opacity(0.6), in: .capsule).padding(8)
                            }
                            .modifier(Parabrisas(radio: 22)).frame(height: alto)
                    }
                    .buttonStyle(Presion())
                    .accessibilityLabel("Ver en grande: \(v.descripcion)")
                }
            }
        }
    }

    // MARK: Piezas
    /// Al tocarla pasa a la siguiente vista.
    private var principal: some View {
        Button { if hayVarias { siguiente() } } label: { pantalla }
            .buttonStyle(Presion())
            .accessibilityHint(hayVarias ? "Toca para cambiar de cámara" : "")
            .overlay(alignment: .bottom) { if camara.grabacion == .no, !tarjeta.ocupada { avisoGrabacion.padding(10) } }
            .overlay(alignment: .bottomLeading) { velocidad.padding(10).padding(.bottom, camara.grabacion == .no && !tarjeta.ocupada ? 62 : 0) }
            .overlay(alignment: .topTrailing) { if hayVarias, vista == .trasera { botonEspejo.padding(10) } }
    }

    private var avisoGrabacion: some View {
        HStack(spacing: 10) {
            Image(systemName: "exclamationmark.triangle.fill").accessibilityHidden(true)
            Text(intento == nil ? "La cámara no está grabando" : "Sigue sin grabar. Revisa la tarjeta.").font(.subheadline.weight(.bold)).minimumScaleFactor(0.8)
            Spacer(minLength: 0)
            Button {
                camara.grabar()
                Task { try? await Task.sleep(for: .seconds(9)); intento = camara.grabacion == .no ? .now : nil }
            } label: {
                Text("Grabar").font(.subheadline.weight(.bold)).foregroundStyle(.black).padding(.horizontal, 14).frame(minHeight: 44).background(.white, in: .capsule)
            }
            .buttonStyle(Presion())
        }
        .foregroundStyle(.white).padding(.leading, 14).padding(6).background(Color(red: 0.76, green: 0.1, blue: 0.08), in: .rect(cornerRadius: 24, style: .continuous))
        .onDisappear { intento = nil }
    }
    /// Velocidad grande para leerla de reojo. Al tocarla se prende o se apaga.
    private var velocidad: some View {
        Button { velocimetro.alternar() } label: {
            Group {
                if !velocimetro.prendido { Label("Velocidad", systemImage: "speedometer").labelStyle(Pegado()).font(.subheadline.weight(.bold)) }
                else if velocimetro.sinPermiso { Text("Falta permiso de ubicación").font(.subheadline.weight(.bold)) }
                else {
                    HStack(alignment: .firstTextBaseline, spacing: 5) {
                        Text(velocimetro.kmh.map(String.init) ?? "--").font(.system(size: 40, weight: .heavy, design: .rounded)).monospacedDigit()
                        Text("km/h").font(.subheadline.weight(.bold))
                    }
                }
            }
            .foregroundStyle(.white).padding(.horizontal, 14).frame(minHeight: 44).background(.black.opacity(0.6), in: .capsule)
        }
        .buttonStyle(Presion())
        .accessibilityLabel(velocimetro.prendido ? velocimetro.kmh.map { "\($0) kilómetros por hora" } ?? "Velocidad sin señal" : "Prender velocímetro")
    }

    /// En la ventanita no hay botones, así que el aviso y la velocidad van pintados sobre la imagen.
    private func paraVentanita(_ i: UIImage) -> UIImage {
        let detenida = camara.grabacion == .no, v = velocimetro.prendido ? velocimetro.kmh : nil
        guard detenida || v != nil else { return i }
        let t = CGSize(width: 640, height: 640 * i.size.height / max(1, i.size.width)), f = UIGraphicsImageRendererFormat(); f.scale = 1
        return UIGraphicsImageRenderer(size: t, format: f).image { c in
            i.draw(in: CGRect(origin: .zero, size: t))
            if let v {
                let s = NSAttributedString(string: "\(v) km/h", attributes: [.font: UIFont.boldSystemFont(ofSize: 60), .foregroundColor: UIColor.white])
                let caja = CGRect(x: 12, y: 12, width: s.size().width + 32, height: s.size().height + 8)
                UIColor.black.withAlphaComponent(0.6).setFill(); UIBezierPath(roundedRect: caja, cornerRadius: 20).fill()
                s.draw(at: CGPoint(x: caja.minX + 16, y: caja.minY + 4))
            }
            guard detenida else { return }
            UIColor(red: 0.76, green: 0.1, blue: 0.08, alpha: 1).setFill(); c.fill(CGRect(x: 0, y: t.height - 76, width: t.width, height: 76))
            let s = NSAttributedString(string: "NO ESTÁ GRABANDO", attributes: [.font: UIFont.boldSystemFont(ofSize: 48), .foregroundColor: UIColor.white])
            s.draw(at: CGPoint(x: (t.width - s.size().width) / 2, y: t.height - 38 - s.size().height / 2))
        }
    }

    /// Voltea la trasera para verla como en un retrovisor; también en la ventanita.
    private var botonEspejo: some View {
        Button { espejo.toggle() } label: {
            Label("Espejo", systemImage: "arrow.left.and.right").labelStyle(Pegado()).font(.subheadline.weight(.bold))
                .foregroundStyle(espejo ? .black : .white).padding(.horizontal, 12).frame(minHeight: 44)
                .background(espejo ? Color.acento : .black.opacity(0.6), in: .capsule)
        }
        .buttonStyle(Presion())
        .accessibilityLabel("Ver como espejo").accessibilityAddTraits(espejo ? .isSelected : [])
    }

    private func siguiente() {
        guard let i = vistas.firstIndex(of: vista) else { return }
        elegida = vistas[(i + 1) % vistas.count]
    }

    private var pantalla: some View {
        ZStack {
            LinearGradient(colors: [.panel, .black], startPoint: .top, endPoint: .bottom)
            CapaVideo(capa: flotante.capa).opacity(camara.cuadro == nil ? 0 : 1).accessibilityHidden(true)
            if let c = camara.cuadro {
                Image(uiImage: recorte(c, vista)).resizable().interpolation(.high).scaledToFit()
                    .id(vista).transition(.opacity)
                    .accessibilityLabel("\(vista.descripcion) en vivo")
            } else if camara.estado == .sinCamara {
                Image(systemName: "video.slash.fill").font(.system(size: 42)).foregroundStyle(.white.opacity(0.7)).accessibilityHidden(true)
            } else { ProgressView().controlSize(.large).tint(.acento) }
        }
        .aspectRatio(proporcion, contentMode: .fit)
        .overlay(alignment: .topLeading) { estado.padding(12) }
        .modifier(Parabrisas(radio: 26))
    }

    /// El marco toma la forma de la imagen para no dejar franjas negras.
    private var proporcion: CGFloat {
        let z = !hayVarias ? nil : vista == .lateral ? camara.acomodo.lateral : vista == .trasera ? camara.acomodo.trasera : nil
        return z.map { $0.width / $0.height } ?? 16 / 9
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
        if tarjeta.ocupada { return "Usando la tarjeta…" }
        return switch camara.estado {
        case .viendo:
            if case .si(let s) = camara.grabacion { "Grabando \(s / 60):\(String(format: "%02d", s % 60))" }
            else { camara.porCable ? "En vivo por cable" : "En vivo" }
        case .sinCamara: "No encuentro la cámara"
        default: "Buscando la cámara…"
        }
    }

    private var selector: some View {
        HStack(spacing: 4) {
            ForEach(vistas, id: \.self) { opcion($0) }
        }
        .padding(4).modifier(Vidrio(radio: 28))
    }
    private func opcion(_ v: Vista) -> some View {
        Button { elegida = v } label: {
            Label(v.rawValue, systemImage: v.icono).labelStyle(Pegado()).font(.subheadline.weight(.semibold)).lineLimit(1).minimumScaleFactor(0.75)
                .foregroundStyle(vista == v ? .black : .white)
                .frame(maxWidth: .infinity, minHeight: 44)
                .background { if vista == v { Capsule().fill(Color.acento.gradient) } }
        }
        .buttonStyle(Presion())
        .accessibilityAddTraits(vista == v ? .isSelected : [])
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
            Image(systemName: icono).font(.title3.weight(.semibold)).foregroundStyle(Color.acento).frame(width: 28).accessibilityHidden(true)
            Text(t).font(.body.weight(.medium)).foregroundStyle(.white)
        }
    }

    private var acciones: some View {
        VStack(spacing: 10) {
            avisoCaducidad
            HStack(spacing: 8) { botonWaze; botonClaude }
            HStack(spacing: 8) {
                chico("Videos", "play.fill", verVideos)
                chico("Tarjeta", "sdcard.fill") { verTarjeta = true }
                chico("Estéreo", "hifispeaker.fill") { verEstereo = true }
                chico("Spotify", "music.note", verSpotify)
            }
        }
    }
    @ViewBuilder private var avisoCaducidad: some View {
        if let t = Caducidad.aviso() {
            Label(t, systemImage: "clock.badge.exclamationmark").font(.footnote.weight(.medium)).foregroundStyle(.white)
                .padding(12).frame(maxWidth: .infinity, alignment: .leading).modifier(Vidrio(radio: 20))
        }
    }
    private func icono(_ t: String, _ icono: String, _ accion: @escaping () -> Void) -> some View {
        Button(action: accion) {
            VStack(spacing: 2) {
                Image(systemName: icono).font(.headline).accessibilityHidden(true)
                Text(t).font(.caption2.weight(.semibold)).lineLimit(1).minimumScaleFactor(0.8)
            }
            .foregroundStyle(.white).frame(maxWidth: .infinity, minHeight: 48).modifier(Vidrio(radio: 18))
        }
        .buttonStyle(Presion()).accessibilityLabel(t)
    }
    private var botonWaze: some View {
        Button(action: irAWaze) {
            HStack(spacing: 8) {
                Image(systemName: "pip.enter").font(.title3.weight(.bold)).accessibilityHidden(true)
                Text(camara.estado == .viendo ? "Waze con cámara" : "Abrir Waze").font(.headline).lineLimit(2).minimumScaleFactor(0.7)
            }
            .foregroundStyle(.black).padding(.horizontal, 8).frame(maxWidth: .infinity, minHeight: 62)
            .background(Color.acento.gradient, in: .rect(cornerRadius: 22, style: .continuous))
            .shadow(color: .acento.opacity(0.28), radius: 14, y: 5)
        }
        .buttonStyle(Presion())
    }
    /// Abre Claude Code en su app, con la cámara flotando encima si hay video. La plática sigue allá, no aquí.
    private var botonClaude: some View {
        Button {
            let ir = { abrir(URL(string: "https://claude.ai/code")!) }
            if camara.estado == .viendo { flotante.abrir(ir) } else { ir() }
        } label: {
            VStack(spacing: 4) {
                Image(systemName: "bubble.left.and.text.bubble.right.fill").font(.title3).frame(height: 24).accessibilityHidden(true)
                Text("Claude").font(.caption.weight(.semibold)).lineLimit(1).minimumScaleFactor(0.8)
            }
            .foregroundStyle(.white).frame(width: 74).frame(minHeight: 62).modifier(Vidrio(radio: 22))
        }
        .buttonStyle(Presion()).accessibilityLabel("Abrir Claude")
    }
    private func chico(_ t: String, _ icono: String, _ accion: @escaping () -> Void) -> some View {
        Button(action: accion) {
            VStack(spacing: 4) {
                Image(systemName: icono).font(.title3).frame(height: 24).accessibilityHidden(true)
                Text(t).font(.caption.weight(.semibold)).lineLimit(1).minimumScaleFactor(0.8)
            }
            .foregroundStyle(.white).frame(maxWidth: .infinity, minHeight: 62).modifier(Vidrio(radio: 22))
        }
        .buttonStyle(Presion())
    }

    private func recorte(_ i: UIImage, _ v: Vista) -> UIImage {
        let zona = v == .lateral ? camara.acomodo.lateral : v == .trasera ? camara.acomodo.trasera : nil
        guard let z = zona, let c = i.cgImage else { return i }
        let e = CGFloat(c.width) / 640
        guard let r = c.cropping(to: CGRect(x: z.minX * e, y: z.minY * e, width: z.width * e, height: z.height * e)) else { return i }
        return UIImage(cgImage: v == .trasera && espejo ? Self.volteada(r) : r)
    }
    private static func volteada(_ g: CGImage) -> CGImage {
        guard let c = CGContext(data: nil, width: g.width, height: g.height, bitsPerComponent: 8, bytesPerRow: 0, space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue) else { return g }
        c.translateBy(x: CGFloat(g.width), y: 0); c.scaleBy(x: -1, y: 1)
        c.draw(g, in: CGRect(x: 0, y: 0, width: g.width, height: g.height))
        return c.makeImage() ?? g
    }
}

private struct Pegado: LabelStyle {
    func makeBody(configuration c: Configuration) -> some View { HStack(spacing: 5) { c.icon; c.title } }
}

/// Con la firma gratuita de Apple la app dura 7 días. Avisa desde dos días antes.
enum Caducidad {
    static let fecha: Date? = {
        guard let u = Bundle.main.url(forResource: "embedded", withExtension: "mobileprovision"), let d = try? Data(contentsOf: u),
              let a = d.range(of: Data("<?xml".utf8)), let b = d.range(of: Data("</plist>".utf8), in: a.lowerBound..<d.endIndex),
              let p = try? PropertyListSerialization.propertyList(from: d[a.lowerBound..<b.upperBound], format: nil) as? [String: Any] else { return nil }
        return p["ExpirationDate"] as? Date
    }()
    static func aviso(_ hoy: Date = .now) -> String? {
        guard let fecha, fecha > hoy, fecha.timeIntervalSince(hoy) < 2 * 86_400 else { return nil }
        let cuando = fecha.formatted(.dateTime.weekday(.wide).hour().minute().locale(Locale(identifier: "es_MX")))
        return "La app deja de abrir el \(cuando). Conecta tu equipo a la Mac para renovarla."
    }
}
