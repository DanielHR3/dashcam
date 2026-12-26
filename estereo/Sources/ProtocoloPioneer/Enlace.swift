import Foundation
import NucleoEstereo

/// Lleva mensajes por un canal: pide y espera, confirma los avisos del estéreo y mantiene viva la sesión.
/// Bloquea mientras espera: no usarlo desde el hilo principal de una app.
public final class Enlace {
    /// Espera hasta tantos segundos o hasta que se cumpla la condición, dejando entrar lo que llegue.
    public typealias Espera = (TimeInterval, () -> Bool) -> Bool
    private let canal: Canal, esperar: Espera
    private var oido = Oido(), espero: (id: UInt8, tipo: UInt8, d0: UInt8)?, respuesta: Mensaje?
    public private(set) var cerrado = false

    public init(_ canal: Canal, esperar: @escaping Espera) {
        self.canal = canal; self.esperar = esperar
        canal.alLlegar = { [weak self] in self?.llego($0) }
        canal.alCortar = { [weak self] in self?.cerrado = true }
    }

    /// Tres intentos de tres segundos, como la app original.
    func pedir(_ m: Mensaje) throws -> Mensaje {
        guard let d = m.datos.first else { throw Falla.noPermitido }
        espero = (m.id &+ 1, m.tipo, d < 0x80 ? d &+ 0xC0 : d | 0xE0); respuesta = nil
        defer { espero = nil }
        for _ in 0..<3 where !cerrado {
            mandar(m)
            if esperar(3, { self.respuesta != nil || self.cerrado }) { break }
        }
        if let respuesta { return respuesta }
        throw cerrado ? Falla.sinConexion : Falla.sinRespuesta
    }

    /// Cada 5 segundos; sin esto el estéreo cuelga.
    public func latido() { if !cerrado { mandar(Mensaje(0x12, 0, [0, 0, 0, 0, 0, 0])) } }

    private func mandar(_ m: Mensaje) {
        do { try canal.mandar(m.bytes) } catch { cerrado = true }
    }

    private func llego(_ b: [UInt8]) {
        for m in oido.llego(b) {
            guard let d = m.datos.first else { continue }
            if let e = espero, respuesta == nil, e == (m.id, m.tipo, d) { respuesta = m; continue }
            if let c = Self.confirmacion(m, d) { mandar(c) }
            if m.id == 0x13, m.tipo == 0, d == 0x80 { mandar(Mensaje(0x12, 0, [0xE0, 0, 0, 0, 0, 0])) }
            if m.id == 0x21, m.tipo == 0xF0 { cerrado = true }
        }
    }

    private static func confirmacion(_ m: Mensaje, _ d: UInt8) -> Mensaje? {
        switch (m.id, m.tipo, d) {
        case (0x11, 0x01...0x02, 0..<0x20), (0x11, 0x03, 0), (0x1F, 0x01, 0), (0x21, 0x00, 3), (0x21, 0xF0, 0), (0x23, 0x04, 1), (0x23, 0x05, 3):
            Mensaje(m.id - 1, m.tipo, [d + 0xC0])
        case (0x21, 0x03, 2): Mensaje(0x20, 0x03, [0xC1])
        case (0x35, 0x01, 0x20): Mensaje(0x34, 0x01, [0xC0])
        default: nil
        }
    }
}
