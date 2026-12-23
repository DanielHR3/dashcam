import SwiftUI

@MainActor
final class ModeloTarjeta: ObservableObject {
    enum Paso: Equatable { case nada, leyendo, probando, borrando(Int, Int) }
    @Published private(set) var paso: Paso = .nada
    @Published private(set) var clips: [Clip]?
    @Published private(set) var mensaje: String?
    @Published private(set) var falla = false
    /// Se activa solo cuando esta cámara ya demostró que borra el video correcto.
    @Published private(set) var probado = UserDefaults.standard.bool(forKey: "borradoProbado")
    @Published var semanal = UserDefaults.standard.bool(forKey: "borradoSemanal") {
        didSet { UserDefaults.standard.set(semanal, forKey: "borradoSemanal") }
    }
    private var alto = Alto()
    private var intentada = false   // un solo intento por apertura, para no cortar el video una y otra vez
    private final class Alto: @unchecked Sendable {
        private let c = NSLock(); private var v = false
        var pedido: Bool { c.lock(); defer { c.unlock() }; return v }
        func pedir() { c.lock(); v = true; c.unlock() }
    }

    var ocupada: Bool { paso != .nada }
    var tocaLimpiar: Bool {
        semanal && probado && !ocupada &&
            Date().timeIntervalSince1970 - UserDefaults.standard.double(forKey: "ultimaLimpieza") > 7 * 86400
    }
    func detener() { alto.pedir() }

    func leer(_ camara: CamaraVivo) { correr(camara, .leyendo) { t, _ in (try t.lista(), nil) } }

    func probar(_ c: Clip, _ camara: CamaraVivo) {
        correr(camara, .probando) { t, _ in try t.probar(c); return (try t.lista(), "Listo: se borró solo ese video.") } alLograr: {
            self.probado = true; UserDefaults.standard.set(true, forKey: "borradoProbado")
        }
    }

    func borrar(_ lista: [Clip], _ camara: CamaraVivo) {
        guard probado else { return }
        correr(camara, .borrando(0, lista.count)) { t, avance in
            try t.borrar(lista, seguir: avance)
            return (try t.lista(), "Se borraron \(lista.count) videos.")
        }
    }

    /// Una vez por semana, al abrir la app con la cámara conectada: borra lo de más de 7 días.
    func limpiezaSemanal(_ camara: CamaraVivo) {
        guard tocaLimpiar, !intentada else { return }
        intentada = true
        correr(camara, .leyendo) { t, avance in
            let todos = try t.lista(), v = Limpieza.viejos(todos, dias: 7)
            guard Limpieza.relojBien(todos) else { return (todos, "No borré nada: revisa la fecha y hora de la cámara.") }
            try t.borrar(v, seguir: avance)
            return (try t.lista(), "Limpieza semanal: se borraron \(v.count) videos.")
        } alLograr: {
            if let c = self.clips, Limpieza.relojBien(c) { UserDefaults.standard.set(Date().timeIntervalSince1970, forKey: "ultimaLimpieza") }
        }
    }

    private func correr(_ camara: CamaraVivo, _ inicio: Paso,
                        _ trabajo: @escaping @Sendable (Tarjeta, @escaping (Int) -> Bool) throws -> ([Clip], String?),
                        alLograr: @escaping @MainActor () -> Void = {}) {
        guard !ocupada else { return }
        paso = inicio; mensaje = nil; falla = false
        let alto = Alto(); self.alto = alto
        let host = UserDefaults.standard.string(forKey: "camara") ?? "192.168.100.1"
        camara.detener()   // la cámara atiende una sola conexión
        let permiso = UIApplication.shared.beginBackgroundTask { alto.pedir() }
        let total: Int? = if case .borrando(_, let n) = inicio { n } else { nil }
        Thread.detachNewThread {
            let r: Result<([Clip], String?), Error> = Result {
                let t = try Tarjeta(host: host); defer { t.cerrar() }
                return try trabajo(t) { i in
                    if let total, i % 5 == 0 { DispatchQueue.main.async { if self.ocupada { self.paso = .borrando(i, total) } } }
                    return !alto.pedido
                }
            }
            DispatchQueue.main.async {
                self.paso = .nada
                switch r {
                case .success(let (c, m)): self.clips = c; self.mensaje = m; alLograr()
                case .failure(let e): self.falla = true; self.mensaje = Self.texto(e); if inicio != .leyendo { self.clips = nil }
                }
                if UIApplication.shared.applicationState != .background { camara.iniciar() }
                UIApplication.shared.endBackgroundTask(permiso)
            }
        }
    }

    private static func texto(_ e: Error) -> String {
        switch e as? Tarjeta.Falla {
        case .rechazo: "La cámara no aceptó la orden. No se siguió borrando."
        case .noCoincide: "El resultado no fue el esperado, así que me detuve. No borres más desde aquí."
        case .detenido: "Limpieza detenida. Lo que ya se borró no regresa."
        default: "No encuentro la cámara. Conéctate a la red ActionCam y cierra Viidure."
        }
    }
}

struct VistaTarjeta: View {
    @ObservedObject var modelo: ModeloTarjeta
    let camara: CamaraVivo
    @AppStorage("tamanoTarjeta") private var tamano = 64
    @State private var dias = 7
    @State private var confirmar = false
    @Environment(\.dismiss) private var cerrar

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(spacing: 16) {
                    if modelo.ocupada { avance }
                    if let m = modelo.mensaje {
                        Label(m, systemImage: modelo.falla ? "exclamationmark.triangle.fill" : "checkmark.circle.fill")
                            .font(.subheadline.weight(.semibold)).frame(maxWidth: .infinity, alignment: .leading)
                            .padding(16).modifier(Vidrio(radio: 20))
                    }
                    if let c = modelo.clips { espacio(c); limpiar(c); semana } else if !modelo.ocupada {
                        boton("Leer la tarjeta", "arrow.clockwise") { modelo.leer(camara) }
                    }
                }
                .foregroundStyle(.white).padding(16)
            }
            .background(Color.noche)
            .navigationTitle("Tarjeta").navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .confirmationAction) { Button("Listo") { cerrar() }.disabled(modelo.ocupada) } }
        }
        .preferredColorScheme(.dark)
        .interactiveDismissDisabled(modelo.ocupada)
        .onAppear { if modelo.clips == nil { modelo.leer(camara) } }
    }

    private var avance: some View {
        VStack(spacing: 12) {
            switch modelo.paso {
            case .borrando(let i, let n): ProgressView(value: Double(i), total: Double(max(n, 1))) { Text("Borrando \(i) de \(n)") }.tint(.ambar)
            case .probando: ProgressView("Borrando un video y revisando…").tint(.ambar)
            default: ProgressView("Leyendo la tarjeta…").tint(.ambar)
            }
            Text("La cámara no graba mientras tanto. No la desconectes.").font(.footnote).foregroundStyle(.white.opacity(0.8))
            if case .borrando = modelo.paso { Button("Detener") { modelo.detener() }.frame(minHeight: 44) }
        }
        .padding(18).frame(maxWidth: .infinity).modifier(Vidrio(radio: 20))
    }

    private func espacio(_ c: [Clip]) -> some View {
        let gb = gigas(c), parte = min(gb / (Double(tamano) * 0.93), 1)   // una de 64 GB trae unos 59 útiles
        return VStack(alignment: .leading, spacing: 12) {
            Text("\(gb, specifier: "%.1f") GB en \(c.count) videos").font(.title3.weight(.bold))
            ProgressView(value: parte).tint(parte > 0.85 ? .rojoVivo : .ambar)
                .accessibilityLabel("Espacio usado").accessibilityValue("\(Int(parte * 100)) por ciento")
            if parte > 0.85 { Label("Casi llena", systemImage: "exclamationmark.triangle.fill").font(.subheadline.weight(.semibold)) }
            if !Limpieza.relojBien(c) {
                Label("La fecha de la cámara parece equivocada. Corrígela en Ajuste de la hora; mientras, no se borra nada.", systemImage: "clock.badge.exclamationmark").font(.subheadline)
            }
            Picker("Tamaño de tu tarjeta", selection: $tamano) { ForEach([32, 64, 128, 256], id: \.self) { Text("\($0) GB") } }.pickerStyle(.segmented)
            Text("Elige el tamaño que dice tu tarjeta. Protegidos: \(c.filter(\.protegido).count), no se borran.").font(.footnote).foregroundStyle(.white.opacity(0.8))
        }
        .padding(18).frame(maxWidth: .infinity, alignment: .leading).modifier(Vidrio(radio: 20))
    }

    private func limpiar(_ c: [Clip]) -> some View {
        let todos = Limpieza.viejos(c, dias: dias), lista = modelo.probado ? todos : Limpieza.paraProbar(c).map { [$0] } ?? []
        return VStack(alignment: .leading, spacing: 12) {
            Text("Liberar espacio").font(.headline)
            if modelo.probado { Picker("Borrar videos de más de", selection: $dias) { Text("7 días").tag(7); Text("3 días").tag(3); Text("1 día").tag(1) }.pickerStyle(.segmented) }
            if let a = lista.first?.fecha, let b = lista.last?.fecha {
                if modelo.probado {
                    Text("\(lista.count) videos, \(gigas(lista), specifier: "%.1f") GB\nDel \(a.formatted(date: .abbreviated, time: .shortened)) al \(b.formatted(date: .abbreviated, time: .shortened))").font(.subheadline)
                } else {
                    Text("Primero prueba con uno, el más viejo:\n\(a.formatted(date: .abbreviated, time: .standard)), \(Double(lista[0].kb) / 1024, specifier: "%.0f") MB").font(.subheadline)
                }
                boton(modelo.probado ? "Borrar \(lista.count) videos" : "Probar con un solo video", "trash.fill") { confirmar = true }
            } else {
                Text(modelo.probado ? "No hay videos de más de \(dias == 1 ? "1 día" : "\(dias) días") para borrar." : "Todavía no hay un video para probar.").font(.subheadline)
            }
        }
        .padding(18).frame(maxWidth: .infinity, alignment: .leading).modifier(Vidrio(radio: 20))
        .disabled(modelo.ocupada)
        .alert(lista.count == 1 ? "¿Borrar este video?" : "¿Borrar \(lista.count) videos?", isPresented: $confirmar) {
            Button("Borrar", role: .destructive) { modelo.probado ? modelo.borrar(lista, camara) : modelo.probar(lista[0], camara) }
            Button("Cancelar", role: .cancel) {}
        } message: { Text("Se borran de la microSD para siempre. Si te sirve alguno, respáldalo antes.") }
    }

    private var semana: some View {
        VStack(alignment: .leading, spacing: 8) {
            Toggle("Borrar cada semana", isOn: $modelo.semanal).font(.headline).tint(.ambar).disabled(!modelo.probado || modelo.ocupada)
            Text(modelo.probado ? "Una vez por semana, al abrir la app conectada a la cámara, borra lo de más de 7 días sin preguntar. Respeta los protegidos."
                                : "Se activa después de probar con un solo video.").font(.footnote).foregroundStyle(.white.opacity(0.8))
        }
        .padding(18).frame(maxWidth: .infinity, alignment: .leading).modifier(Vidrio(radio: 20))
    }

    private func gigas(_ c: [Clip]) -> Double { Double(c.reduce(0) { $0 + $1.kb }) / 1_048_576 }
    private func boton(_ t: String, _ icono: String, _ accion: @escaping () -> Void) -> some View {
        Button(action: accion) {
            Label(t, systemImage: icono).font(.headline).foregroundStyle(.black).frame(maxWidth: .infinity, minHeight: 50)
                .background(Color.ambar.gradient, in: .rect(cornerRadius: 18, style: .continuous))
        }
        .buttonStyle(Presion())
    }
}
