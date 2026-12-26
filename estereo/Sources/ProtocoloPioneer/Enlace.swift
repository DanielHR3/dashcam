import Foundation

/// Lleva mensajes por cualquier conexión: pide y espera, confirma los avisos del estéreo y mantiene viva la sesión.
public final class Enlace {
    private let escribir: ([UInt8]) -> Void
    /// Espera hasta tantos segundos o hasta que se cumpla la condición, dejando entrar lo que llegue.
    private let esperar: (TimeInterval, () -> Bool) -> Bool
    private var oido = Oido(), espero: (id: UInt8, tipo: UInt8, d0: UInt8)?, respuesta: Mensaje?
    private(set) var cerrado = false
    var alAviso: (Mensaje) -> Void = { _ in }

    public init(escribir: @escaping ([UInt8]) -> Void, esperar: @escaping (TimeInterval, () -> Bool) -> Bool) { self.escribir = escribir; self.esperar = esperar }

    /// Tres intentos de tres segundos, como la app original.
    public func pedir(_ m: Mensaje) -> Mensaje? {
        guard let d = m.datos.first else { return nil }
        espero = (m.id &+ 1, m.tipo, d < 0x80 ? d &+ 0xC0 : d | 0xE0); respuesta = nil
        defer { espero = nil }
        for _ in 0..<3 where !cerrado {
            escribir(m.bytes)
            if esperar(3, { self.respuesta != nil || self.cerrado }) { break }
        }
        return respuesta
    }

    public func llego(_ b: [UInt8]) {
        for m in oido.llego(b) {
            guard let d = m.datos.first else { continue }
            if let e = espero, respuesta == nil, e == (m.id, m.tipo, d) { respuesta = m; continue }
            if let c = Self.confirmacion(m, d) { escribir(c.bytes) }
            if m.id == 0x13, m.tipo == 0, d == 0x80 { escribir(Mensaje(0x12, 0, [0xE0, 0, 0, 0, 0, 0]).bytes) }
            if m.id == 0x21, m.tipo == 0xF0 { cerrado = true }
            alAviso(m)
        }
    }
    public func seCorto() { cerrado = true }
    /// Cada 5 segundos; sin esto el estéreo cuelga.
    public func latido() { if !cerrado { escribir(Mensaje(0x12, 0, [0, 0, 0, 0, 0, 0]).bytes) } }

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
