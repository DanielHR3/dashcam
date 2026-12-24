import Foundation

struct Clip: Hashable, Sendable {
    let tipo: Character, num: Int, fecha: Date?, kb: Int
    var protegido: Bool { tipo != "A" }   // solo "A" es grabación normal; L, S y fotos no se tocan
}

/// Qué se puede borrar. Ante la duda, no se borra.
enum Limpieza {
    static func viejos(_ clips: [Clip], dias: Int, ahora: Date = .now) -> [Clip] {
        guard relojBien(clips, ahora: ahora) else { return [] }
        let limite = ahora.addingTimeInterval(-Double(dias) * 86400)
        return clips.filter { c in
            guard !c.protegido, let f = c.fecha else { return false }
            return f < limite && f > ahora.addingTimeInterval(-3 * 365 * 86400)  // fechas absurdas: reloj reiniciado
        }.sorted { $0.fecha! < $1.fecha! }
    }
    /// El más viejo sin proteger, de cualquier día. Nunca los dos últimos, que pueden estar en uso.
    static func paraProbar(_ clips: [Clip]) -> Clip? {
        clips.filter { !$0.protegido && $0.fecha != nil }.sorted { $0.fecha! < $1.fecha! }.dropLast(2).first
    }
    /// Si lo último grabado no es de estos días, la hora de la cámara pudo reiniciarse y no hay que fiarse.
    static func relojBien(_ clips: [Clip], ahora: Date = .now) -> Bool {
        guard let u = clips.compactMap(\.fecha).max() else { return true }
        return u < ahora.addingTimeInterval(86400) && u > ahora.addingTimeInterval(-2 * 86400)
    }
}

/// Lista, descarga y borra videos de la microSD por WiFi. No formatea, no cambia ajustes y no toca el programa de la cámara.
final class Tarjeta: @unchecked Sendable {
    enum Falla: Error, Equatable { case sinCamara, rechazo, noCoincide, detenido }
    private let s: Int32, host: String, puerto: UInt16
    private var grababa = false
    /// Se dejó una descarga a medias: por esta conexión siguen llegando pedazos y ya no sirve.
    private(set) var cortada = false
    private static let permitidas: Set<[UInt8]> = [[0, 0], [0, 1], [0, 5], [1, 0], [3, 2], [3, 3], [3, 4], [3, 5], [3, 8]]

    init(host: String, puerto: UInt16 = 8081) throws {
        var con: Int32 = -1
        for _ in 0..<4 where con < 0 {   // el video en vivo tarda un momento en soltar la cámara
            let c = socket(AF_INET, SOCK_STREAM, 0); var si: Int32 = 1, limite: Int32 = 4
            var t = timeval(tv_sec: 12, tv_usec: 0)
            setsockopt(c, SOL_SOCKET, SO_NOSIGPIPE, &si, 4); setsockopt(c, IPPROTO_TCP, TCP_CONNECTIONTIMEOUT, &limite, 4)
            setsockopt(c, SOL_SOCKET, SO_RCVTIMEO, &t, socklen_t(MemoryLayout<timeval>.size))
            var a = sockaddr_in(); a.sin_len = 16; a.sin_family = sa_family_t(AF_INET); a.sin_port = puerto.bigEndian
            inet_pton(AF_INET, host, &a.sin_addr)
            let r = withUnsafePointer(to: &a) { $0.withMemoryRebound(to: sockaddr.self, capacity: 1) { connect(c, $0, 16) } }
            if r == 0 { con = c } else { close(c); usleep(700_000) }
        }
        guard con >= 0 else { throw Falla.sinCamara }
        s = con; self.host = host; self.puerto = puerto
        _ = try? pedir(0, 5, (0..<4).map { _ in UInt8.random(in: 0...255) })
        grababa = try grabando() || PausaNuestra.pendiente
        if grababa { PausaNuestra.pendiente = true }
        _ = try pedir(0, 0, [2])   // modo reproducción: la grabación se pausa hasta cerrar()
        usleep(300_000)
    }
    deinit { close(s) }

    /// Miniatura JPEG del video.
    func miniatura(_ num: Int) throws -> Data {
        var r = Data()
        try pedazos(4, num) { r.append(contentsOf: $0); return r.count < 2_000_000 }
        return r
    }
    /// Descarga un video a un archivo. `avance` recibe los bytes que van; si regresa false, se corta.
    func bajar(_ c: Clip, a destino: URL, avance: (Int) -> Bool) throws {
        FileManager.default.createFile(atPath: destino.path, contents: nil)
        let f = try FileHandle(forWritingTo: destino); defer { try? f.close() }
        var van = 0
        try pedazos(5, c.num) { try f.write(contentsOf: Data($0)); van += $0.count; return avance(van) }
        guard van > 0 else { throw Falla.rechazo }
    }
    /// La cámara manda el archivo en pedazos y termina con uno vacío.
    private func pedazos(_ orden: UInt8, _ num: Int, _ usar: ([UInt8]) throws -> Bool) throws {
        var p = try pedir(3, orden, [UInt8(num & 255), UInt8(num >> 8)])
        while !p.isEmpty {
            guard try usar(p) else { cortada = true; throw Falla.detenido }
            p = try recibir(3, orden)
        }
    }

    /// Regresa la cámara a grabar, si estaba grabando.
    func cerrar() {
        if cortada {   // se suelta esta conexión y se regresa a grabar por una nueva
            shutdown(s, SHUT_RDWR); usleep(500_000)
            if let otra = try? Tarjeta(host: host, puerto: puerto) { otra.grababa = grababa; otra.cerrar() }
            return
        }
        _ = try? pedir(0, 0, [0]); usleep(800_000)
        guard grababa else { return }
        if (try? grabando()) == false { _ = try? pedir(1, 0); usleep(500_000) }
        if (try? grabando()) == true { PausaNuestra.pendiente = false }
    }

    func cuantos() throws -> Int {
        let r = try pedir(3, 2); guard r.count >= 2 else { throw Falla.rechazo }
        return Int(r[0]) | Int(r[1]) << 8
    }

    func lista() throws -> [Clip] {
        let n = try cuantos()
        var r = [Clip](), vistos = 0, ultimo = 0, primero: UInt8 = 1
        while vistos < n {   // pedir de más deja muda a la cámara
            let d = try pedir(3, 3, [primero, UInt8(ultimo & 255), UInt8(ultimo >> 8)])
            guard let k = d.first.map(Int.init), k > 0, (d.count - 1) / k >= 13 else { throw Falla.rechazo }
            let ancho = (d.count - 1) / k, antes = ultimo
            for j in 0..<k {
                let e = Array(d[(1 + j * ancho)..<(1 + (j + 1) * ancho)])
                ultimo = Int(e[1]) | Int(e[2]) << 8
                r.append(Clip(tipo: Character(UnicodeScalar(e[0])), num: ultimo, fecha: Self.fecha(e[3..<9].map(Int.init)),
                              kb: (0..<4).reduce(0) { $0 | Int(e[9 + $1]) << (8 * $1) }))
            }
            vistos += k; primero = 0
            if ultimo == antes { throw Falla.rechazo }
        }
        return r
    }

    /// Borra uno y revisa la lista completa: tiene que faltar ese y ningún otro.
    func probar(_ c: Clip) throws {
        let antes = Set(try lista())
        guard !c.protegido, antes.contains(c), antes.filter({ $0.num == c.num }).count == 1 else { throw Falla.noCoincide }
        try borrar(c.num)
        guard antes.subtracting(try lista()) == [c] else { throw Falla.noCoincide }
    }

    /// Borra varios. Se detiene al primer resultado raro. Solo se usa después de `probar`.
    func borrar(_ clips: [Clip], seguir: (Int) -> Bool) throws {
        var quedan = try cuantos()
        for (i, c) in clips.enumerated() where !c.protegido {
            guard seguir(i) else { throw Falla.detenido }
            try borrar(c.num)
            let ahora = try cuantos()
            guard ahora == quedan - 1 else { throw Falla.noCoincide }
            quedan = ahora
        }
    }

    private func borrar(_ num: Int) throws { _ = try pedir(3, 8, [UInt8(num & 255), UInt8(num >> 8)]) }
    private func grabando() throws -> Bool { let r = try pedir(0, 1); return r.count > 1 && r[1] == 3 }

    private static func fecha(_ x: [Int]) -> Date? {
        guard (1...12).contains(x[1]), (1...31).contains(x[2]), x[3] < 24, x[4] < 60, x[5] < 60 else { return nil }
        return Calendar(identifier: .gregorian).date(from: DateComponents(year: 2000 + x[0], month: x[1], day: x[2], hour: x[3], minute: x[4], second: x[5]))
    }
    private func leer(_ n: Int) throws -> [UInt8] {
        var r = [UInt8]()
        while r.count < n {
            var c = [UInt8](repeating: 0, count: n - r.count); let k = recv(s, &c, c.count, 0)
            guard k > 0 else { throw Falla.sinCamara }
            r += c[0..<k]
        }
        return r
    }
    @discardableResult
    private func pedir(_ g: UInt8, _ o: UInt8, _ datos: [UInt8] = []) throws -> [UInt8] {
        guard Self.permitidas.contains([g, o]) else { throw Falla.rechazo }
        let b = Array("GPSOCKET".utf8) + [1, 0, g, o] + datos
        guard send(s, b, b.count, 0) == b.count else { throw Falla.sinCamara }
        return try recibir(g, o)
    }
    private func recibir(_ g: UInt8, _ o: UInt8) throws -> [UInt8] {
        while true {
            let h = try leer(14), n = Int(h[12]) | Int(h[13]) << 8
            let d = h[8] == 2 && n > 0 ? try leer(n) : []
            guard h[10] == g, h[11] == o else { continue }
            if h[8] == 3 { throw Falla.rechazo }
            return d
        }
    }
}
