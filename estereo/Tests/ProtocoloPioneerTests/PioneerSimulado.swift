import Foundation
import NucleoEstereo
@testable import ProtocoloPioneer

/// Estéreo simulado según las notas públicas del protocolo; no es el real. Contesta en pedacitos y mete avisos en medio.
final class PioneerSimulado: Canal {
    var alLlegar: ([UInt8]) -> Void = { _ in }, alCortar: () -> Void = {}, cortado = false
    var tono: UInt8 = 2, loudness: UInt8 = 0, terco = false, mudos = 0, confirmados = [Mensaje](), pedidos = [Mensaje]()
    var cola = [[UInt8]](), oido = Oido()
    func manda(_ m: Mensaje) { let b = m.bytes; cola.append(Array(b.prefix(3))); cola.append(Array(b.dropFirst(3))) }
    func recibe(_ b: [UInt8]) {
        for p in oido.llego(b) {
            let d0 = p.datos[0]
            if d0 >= 0xC0 { confirmados.append(p); continue }
            pedidos.append(p)
            if mudos > 0 { mudos -= 1; continue }
            if p.id == 0x34 { manda(Mensaje(0x11, 0x01, [0x12, 0])) }   // aviso de USB justo antes de contestar
            let d: [UInt8]
            switch (p.id, p.tipo, d0) {
            case (0, 1, _): d = [0xE0, 0x10]
            case (0, 2, 0x80): d = [0xE0, 4, 0]
            case (2, 1, _): d = [0xE0, 0, 0] + Array("MVH-SIMULADO".utf8) + [0]
            case (0x34, 1, 0x80): d = [0xE0, tono]
            case (0x34, 1, 0x8A): d = [0xEA, loudness]
            case (0x22, 1, 0x00): tono = terco ? 9 : p.datos[1]; if p.datos[1] == 2 { tono = 2 }; d = [0xC0, 1]
            case (0x22, 1, 0x10): d = [0xD0, 0]   // rechaza
            default: d = d0 >= 0x80 ? [d0 | 0xE0] + [UInt8](repeating: 0, count: 20) : [d0 + 0xC0, 1]
            }
            manda(Mensaje(p.id + 1, p.tipo, d))
        }
    }
    func mandar(_ bytes: [UInt8]) throws { if cortado { throw Falla.sinConexion }; recibe(bytes) }
    func cerrar() { cortado = true }
    /// Sin reloj: entrega lo pendiente y, si no alcanza, se da por vencido el plazo.
    func enlace() -> Enlace {
        Enlace(self, esperar: { _, listo in
            while !listo(), !self.cola.isEmpty { self.alLlegar(self.cola.removeFirst()) }
            return listo() })
    }
}
