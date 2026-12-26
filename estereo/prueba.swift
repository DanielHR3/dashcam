import Foundation

/// Estéreo simulado según las notas públicas del protocolo; no es el real. Contesta en pedacitos y mete avisos en medio.
final class Simulado {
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
    func enlace() -> Enlace {
        var e: Enlace!
        e = Enlace(escribir: { self.recibe($0) }, esperar: { _, listo in
            while !listo(), !self.cola.isEmpty { e.llego(self.cola.removeFirst()) }
            return listo() })
        return e
    }
}

@main struct Prueba {
    static func main() throws {
        var mal = 0
        func v(_ n: String, _ b: Bool) { print(b ? "BIEN " : "FALLA", n); if !b { mal += 1 } }
        func falla(_ f: () throws -> Void) -> Pioneer.Falla? { do { try f(); return nil } catch { return error as? Pioneer.Falla } }
        let m = Mensaje(0x34, 0x01, [0x80, 0x9F, 0x02, 0x9F, 0x03])
        var o = Oido(); v("ida y vuelta con 9F adentro", o.llego(m.bytes) == [m])
        v("llega byte por byte", m.bytes.flatMap { o.llego([$0]) } == [m])
        var roto = m.bytes; roto[4] ^= 1; v("mensaje dañado se tira", o.llego(roto).isEmpty)
        v("basura y luego uno bueno", o.llego([1, 2, 0x9F, 9] + m.bytes) == [m])

        let hora = DateComponents(year: 2026, month: 12, day: 25, hour: 18, minute: 0, second: 0)
        let s = Simulado(), e = s.enlace(), p = Pioneer(e.pedir)
        try p.saludar(hora)
        v("saludo completo", s.pedidos.count == 18 && p.datos == .init(clase: 0x10, version: [4, 0], modelo: "MVH-SIMULADO"))
        let leido = try p.valor(.tono)
        v("lee el tono aunque llegue un aviso en medio", leido == 2)
        v("confirma ese aviso", s.confirmados == [Mensaje(0x10, 0x01, [0xD2])])
        v("sin permiso no cambia nada", falla { try p.cambiar(.tono, a: 3) } == .prohibido && s.tono == 2)

        let q = Pioneer(permitirCambios: true, e.pedir)
        let antes = try q.cambiar(.tono, a: 15); v("cambia el tono y dice cuál había", antes == 2 && s.tono == 15)
        try q.cambiar(.tono, a: antes); v("lo regresa", s.tono == 2)
        v("ni con permiso manda otra cosa", falla { try q.pedir(Mensaje(0x22, 0x00, [0, 1])) } == .prohibido && falla { try q.pedir(Mensaje(0x22, 0x01, [0, 99])) } == .prohibido)
        s.terco = true; v("si no quedó, regresa el original", falla { try q.cambiar(.tono, a: 3) } == .noQuedo(regreso: true) && s.tono == 2)
        v("si el estéreo lo rechaza, sigue igual", falla { try q.cambiar(.loudness, a: 1) } == .noQuedo(regreso: true) && s.loudness == 0)

        s.mudos = 2; let n = s.pedidos.count; let tercero = try? p.valor(.tono)
        v("insiste hasta tres veces", tercero == 2 && s.pedidos.count == n + 3)
        s.mudos = 3; v("y luego se rinde", falla { _ = try p.valor(.tono) } == .sinRespuesta)
        e.llego(Mensaje(0x21, 0xF0, [0]).bytes); let k = s.pedidos.count
        v("si el estéreo se despide, ya no manda nada", e.cerrado && e.pedir(Mensaje(0x34, 1, [0x80])) == nil && s.pedidos.count == k)
        print("fallas:", mal)
        if mal > 0 { exit(1) }
    }
}
