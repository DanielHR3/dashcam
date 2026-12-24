import Foundation
import UIKit

/// Video en vivo de la dashcam (Generalplus): RTSP por TCP 8080 y cuadros JPEG por RTP/UDP.
/// No cambia ajustes ni toca la tarjeta. Solo puede volver a poner a grabar la cámara, si se le pide.
@MainActor
final class CamaraVivo: ObservableObject {
    enum Estado: Equatable { case detenida, buscando, viendo, sinCamara }
    @Published private(set) var cuadro: UIImage?
    @Published private(set) var estado: Estado = .detenida
    @Published private(set) var porCable = false
    @Published private(set) var grabacion = Grabacion.desconocida
    @Published private(set) var acomodo = Acomodo(rawValue: UserDefaults.standard.string(forKey: "acomodo") ?? "") ?? .recuadro
    private var cuenta = 0, votos = 0
    private var tarea: Lector?
    private var cable: Cable?

    func iniciar() {
        guard tarea == nil, cable == nil else { return }
        if UIDevice.current.userInterfaceIdiom != .phone { iniciarCable() }
        iniciarWifi()
    }

    /// El cable gana: al llegar su primer cuadro se suelta el WiFi, y si se desconecta se regresa a él.
    private func iniciarCable() {
        let c = Cable()
        c.alCuadro = { [weak self, weak c] imagen in
            DispatchQueue.main.async {
                guard let self, let c, self.cable === c else { return }
                if !self.porCable { self.tarea?.cancelar(); self.tarea = nil; self.grabacion = .desconocida; self.porCable = true }
                self.cuadro = imagen; self.estado = .viendo
            }
        }
        c.alSoltar = { [weak self, weak c] in
            DispatchQueue.main.async {
                guard let self, let c, self.cable === c, self.porCable else { return }
                self.porCable = false; self.cuadro = nil; self.iniciarWifi()
            }
        }
        cable = c
        c.iniciar()
    }

    private func iniciarWifi() {
        guard tarea == nil else { return }
        estado = .buscando
        let lector = Lector(host: UserDefaults.standard.string(forKey: "camara") ?? "192.168.100.1")
        lector.alCuadro = { [weak self, weak lector] imagen in
            DispatchQueue.main.async {
                guard let self, let lector, self.tarea === lector else { return }
                self.revisarAcomodo(imagen)
                self.cuadro = imagen; self.estado = .viendo
            }
        }
        lector.alGrabar = { [weak self, weak lector] g in
            DispatchQueue.main.async {
                guard let self, let lector, self.tarea === lector, self.grabacion != g else { return }
                self.grabacion = g
            }
        }
        lector.alFallar = { [weak self, weak lector] in
            DispatchQueue.main.async {
                guard let self, let lector, self.tarea === lector else { return }
                self.cuadro = nil; self.grabacion = .desconocida; self.estado = .sinCamara
            }
        }
        tarea = lector
        Thread.detachNewThread { lector.correr() }
    }

    /// Una vez por segundo; cambia solo si tres revisiones seguidas coinciden (diez para quitar la trasera).
    private func revisarAcomodo(_ i: UIImage) {
        cuenta += 1
        guard cuenta % 10 == 1, let g = i.cgImage else { return }
        guard let a = Acomodo.detectar(g), a != acomodo else { votos = 0; return }
        votos += 1
        if votos >= (acomodo == .tres ? 10 : 3) { acomodo = a; votos = 0; UserDefaults.standard.set(a.rawValue, forKey: "acomodo") }
    }

    func detener() {
        tarea?.cancelar(); tarea = nil
        cable?.detener(); cable = nil
        porCable = false; cuadro = nil; grabacion = .desconocida; estado = .detenida
    }

    /// Vuelve a poner a grabar la cámara. Si ya graba, no hace nada.
    func grabar() { tarea?.grabar() }
}

/// Une los paquetes RTP de un cuadro. Descarta el cuadro si falta algún paquete.
struct Armador {
    private var datos = Data()
    private var roto = false

    mutating func agregar(_ p: Data) -> Data? {
        let b = [UInt8](p)
        guard b.count > 20, b[0] >> 6 == 2, b[1] & 127 == 26 else { return nil }
        let pos = Int(b[13]) << 16 | Int(b[14]) << 8 | Int(b[15])
        if pos == 0 { datos.removeAll(keepingCapacity: true); roto = false }
        if pos != datos.count || datos.count > 2_000_000 { roto = true }
        if !roto { datos.append(contentsOf: b[20...]) }
        guard b[1] & 128 != 0 else { return nil }
        defer { datos.removeAll(keepingCapacity: true); roto = true }
        return !roto && datos.starts(with: [0xFF, 0xD8]) ? datos : nil
    }
}

final class Lector: @unchecked Sendable {
    var alCuadro: (UIImage) -> Void = { _ in }
    var alFallar: () -> Void = {}
    var alGrabar: (Grabacion) -> Void = { _ in }
    private let host: String
    private let candado = NSLock()
    private var fin = false, porGrabar = false
    private var cancelado: Bool { candado.lock(); defer { candado.unlock() }; return fin }
    private struct Falla: Error {}

    init(host: String) { self.host = host }
    func cancelar() { candado.lock(); fin = true; candado.unlock() }
    func grabar() { candado.lock(); porGrabar = true; candado.unlock() }
    private func tomarGrabar() -> Bool { candado.lock(); defer { porGrabar = false; candado.unlock() }; return porGrabar }

    func correr() {
        while !cancelado {
            try? sesion()
            if cancelado { return }
            alFallar()
            for _ in 0..<20 where !cancelado { usleep(100_000) }  // deja respirar a la cámara entre intentos
        }
    }

    private func sesion() throws {
        // La cámara espera que alguien la salude en el puerto de control antes de mandar video.
        let control = try conectar(8081); defer { close(control) }
        try orden(control, 5, (0..<4).map { _ in UInt8.random(in: 0...255) })
        try orden(control, 0, [0])
        usleep(500_000)

        let udp = socket(AF_INET, SOCK_DGRAM, 0); guard udp >= 0 else { throw Falla() }; defer { close(udp) }
        var grande: Int32 = 1 << 20; setsockopt(udp, SOL_SOCKET, SO_RCVBUF, &grande, 4)
        espera(udp, 1)
        var a = direccion("0.0.0.0", 0), largo = socklen_t(MemoryLayout<sockaddr_in>.size)
        let listo = withUnsafeMutablePointer(to: &a) { $0.withMemoryRebound(to: sockaddr.self, capacity: 1) {
            bind(udp, $0, largo) == 0 && getsockname(udp, $0, &largo) == 0 } }
        guard listo else { throw Falla() }
        let puerto = Int(UInt16(bigEndian: a.sin_port))

        let rtsp = try conectar(8080); defer { close(rtsp) }
        let url = "rtsp://\(host):8080/?action=stream"
        var n = 0
        func pedir(_ metodo: String, _ destino: String, _ extra: String = "") throws -> String {
            n += 1
            try mandar(rtsp, Array("\(metodo) \(destino) RTSP/1.0\r\nCSeq: \(n)\r\n\(extra)\r\n".utf8))
            return try respuesta(rtsp)
        }
        _ = try pedir("OPTIONS", url)
        _ = try pedir("DESCRIBE", url, "Accept: application/sdp\r\n")
        let s = try pedir("SETUP", url + "/track0", "Transport: RTP/AVP/UDP;unicast;client_port=\(puerto)-\(puerto + 1)\r\n")
        guard let linea = s.components(separatedBy: "\r\n").first(where: { $0.lowercased().hasPrefix("session:") }) else { throw Falla() }
        let id = linea.dropFirst(8).split(separator: ";")[0].trimmingCharacters(in: .whitespaces)
        _ = try pedir("PLAY", url + "/", "Session: \(id)\r\nRange: npt=0.000-\r\n")

        var armador = Armador(), caja = [UInt8](repeating: 0, count: 65536), ultimo = Date()
        var vigia = Vigia(reanudar: PausaNuestra.pendiente), antes = Grabacion.desconocida; _ = tomarGrabar()
        while !cancelado {
            let k = recv(udp, &caja, caja.count, 0)
            if k > 0, let jpg = armador.agregar(Data(caja[0..<k])), let i = UIImage(data: jpg)?.preparingForDisplay() {
                ultimo = Date(); alCuadro(i)
            }
            if Date().timeIntervalSince(ultimo) > 4 { throw Falla() }
            vigilar(control, &vigia)
            if vigia.estado != antes {
                antes = vigia.estado; alGrabar(antes)
                if case .si = antes { PausaNuestra.pendiente = false }
            }
        }
    }

    private func vigilar(_ control: Int32, _ v: inout Vigia) {
        if tomarGrabar() { v.pedirGrabar() }
        var c = [UInt8](repeating: 0, count: 512)
        let k = recv(control, &c, c.count, MSG_DONTWAIT)
        if k == 0 { v.cerrado() }
        if k > 0, let o = v.llego(Array(c[0..<k])) { try? mandar(control, o) }
        if let o = v.turno() { try? mandar(control, o) }
    }

    // MARK: Red
    private func direccion(_ ip: String, _ puerto: UInt16) -> sockaddr_in {
        var a = sockaddr_in(); a.sin_len = UInt8(MemoryLayout<sockaddr_in>.size); a.sin_family = sa_family_t(AF_INET)
        a.sin_port = puerto.bigEndian; inet_pton(AF_INET, ip, &a.sin_addr); return a
    }
    private func espera(_ s: Int32, _ seg: Int) {
        var t = timeval(tv_sec: seg, tv_usec: 0)
        setsockopt(s, SOL_SOCKET, SO_RCVTIMEO, &t, socklen_t(MemoryLayout<timeval>.size))
        setsockopt(s, SOL_SOCKET, SO_SNDTIMEO, &t, socklen_t(MemoryLayout<timeval>.size))
    }
    private func conectar(_ puerto: UInt16) throws -> Int32 {
        let s = socket(AF_INET, SOCK_STREAM, 0); guard s >= 0 else { throw Falla() }
        var si: Int32 = 1, limite: Int32 = 4
        setsockopt(s, SOL_SOCKET, SO_NOSIGPIPE, &si, 4); setsockopt(s, IPPROTO_TCP, TCP_CONNECTIONTIMEOUT, &limite, 4)
        espera(s, 5)
        var a = direccion(host, puerto)
        let r = withUnsafePointer(to: &a) { $0.withMemoryRebound(to: sockaddr.self, capacity: 1) {
            connect(s, $0, socklen_t(MemoryLayout<sockaddr_in>.size)) } }
        guard r == 0 else { close(s); throw Falla() }
        return s
    }
    private func mandar(_ s: Int32, _ b: [UInt8]) throws { guard send(s, b, b.count, 0) == b.count else { throw Falla() } }
    private func leer(_ s: Int32, _ n: Int) throws -> [UInt8] {
        var r = [UInt8]()
        while r.count < n {
            var c = [UInt8](repeating: 0, count: n - r.count); let k = recv(s, &c, c.count, 0)
            guard k > 0 else { throw Falla() }
            r += c[0..<k]
        }
        return r
    }
    /// Para abrir el video manda dos órdenes: saludo (5) y modo cámara (0).
    private func orden(_ s: Int32, _ cual: UInt8, _ datos: [UInt8]) throws {
        try mandar(s, Array("GPSOCKET".utf8) + [1, 0, 0, cual] + datos)
        let r = try leer(s, 14)  // GPSOCKET, tipo, grupo, orden, largo o error
        let largo = Int(r[12]) | Int(r[13]) << 8
        if r[8] == 2, largo > 0 { _ = try leer(s, largo) }
    }
    private func respuesta(_ s: Int32) throws -> String {
        var r = [UInt8]()
        while !r.suffix(4).elementsEqual([13, 10, 13, 10]) { r += try leer(s, 1); if r.count > 8192 { throw Falla() } }
        let t = String(decoding: r, as: UTF8.self)
        guard t.hasPrefix("RTSP/1.0 200") else { throw Falla() }
        if let l = t.lowercased().components(separatedBy: "\r\n").first(where: { $0.hasPrefix("content-length:") }),
           let n = Int(l.dropFirst(15).trimmingCharacters(in: .whitespaces)), n > 0, n < 65536 { _ = try leer(s, n) }
        return t
    }
}
