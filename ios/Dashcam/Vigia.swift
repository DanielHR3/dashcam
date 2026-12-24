import Foundation

enum Grabacion: Equatable, Sendable { case desconocida, si(segundos: Int), no }

/// Queda anotado mientras la app tiene la grabación en pausa para usar la tarjeta.
/// Si la app se cierra a medias, la próxima vez que vea la cámara la pone a grabar.
enum PausaNuestra {
    static var pendiente: Bool {
        get { UserDefaults.standard.bool(forKey: "pausaNuestra") }
        set { UserDefaults.standard.set(newValue, forKey: "pausaNuestra") }
    }
}

/// Pregunta el estado de grabación por la misma conexión de control que ya usa el video.
/// Nunca espera la respuesta, para no detener la imagen. Puede iniciar la grabación, pero no detenerla.
struct Vigia {
    private(set) var estado = Grabacion.desconocida
    private var pendiente: Date?, ultima = Date.distantPast, detenida: Date?
    private var buzon = [UInt8](), quiere = false, mudo = false

    private var reanudar: Bool
    /// `reanudar`: la grabación la pausó la app. Se pide una sola vez, y hasta confirmar que está detenida.
    init(reanudar: Bool = false) { self.reanudar = reanudar }

    static let preguntar = Array("GPSOCKET".utf8) + [1, 0, 0, 1]
    static let alternar = Array("GPSOCKET".utf8) + [1, 0, 1, 0]

    mutating func pedirGrabar() { quiere = true }

    /// Qué mandar en este momento, si toca.
    mutating func turno(_ ahora: Date = .now) -> [UInt8]? {
        guard !mudo else { return nil }
        if let p = pendiente {
            if ahora.timeIntervalSince(p) > 8 { mudo = true; estado = .desconocida }  // no contesta: no se insiste
            return nil
        }
        guard ahora.timeIntervalSince(ultima) >= 2 else { return nil }
        pendiente = ahora; ultima = ahora
        return Self.preguntar
    }

    mutating func cerrado() { mudo = true; estado = .desconocida }

    /// Procesa lo que llegó. Regresa la orden de grabar solo si se pidió y la cámara acaba de decir que está detenida.
    mutating func llego(_ b: [UInt8], _ ahora: Date = .now) -> [UInt8]? {
        buzon += b
        var mandar: [UInt8]?
        while buzon.count >= 14 {
            guard buzon.starts(with: Array("GPSOCKET".utf8)) else { cerrado(); buzon.removeAll(); return nil }
            let bien = buzon[8] == 2, largo = bien ? Int(buzon[12]) | Int(buzon[13]) << 8 : 0
            guard buzon.count >= 14 + largo else { break }
            let orden = [buzon[10], buzon[11]], d = Array(buzon[14..<(14 + largo)])
            buzon.removeFirst(14 + largo)
            pendiente = nil
            guard orden == [0, 1], bien, d.count >= 9 else { continue }
            if d[1] == 3 {
                detenida = nil; quiere = false; reanudar = false
                estado = .si(segundos: Int(d[5]) | Int(d[6]) << 8 | Int(d[7]) << 16)
            } else {
                let desde = detenida ?? ahora
                detenida = desde
                if ahora.timeIntervalSince(desde) >= 6 {  // entre un clip y otro se detiene un instante
                    estado = .no
                    if reanudar { reanudar = false; quiere = true }
                }
                if quiere, d[0] == 0, d[1] == 2 { quiere = false; pendiente = ahora; mandar = Self.alternar }
            }
        }
        return mandar
    }
}
