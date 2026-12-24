import Foundation
@main struct Prueba {
    static func main() throws {
        var mal = 0
        func v(_ n: String, _ b: Bool) { print(b ? "BIEN " : "FALLA", n); if !b { mal += 1 } }
        let m = Mensaje(0x34, 0x01, [0x80, 0x9F, 0x02, 0x9F, 0x03])
        var o = Oido(); v("ida y vuelta con 9F adentro", o.llego(m.bytes) == [m])
        v("llega byte por byte", m.bytes.flatMap { o.llego([$0]) } == [m])
        var roto = m.bytes; roto[4] ^= 1; v("mensaje dañado se tira", o.llego(roto).isEmpty)
        v("basura y luego uno bueno", o.llego([1, 2, 0x9F, 9] + m.bytes) == [m])
        // Estéreo simulado, según las notas públicas del protocolo; no es el real.
        var pasos = [[UInt8]]()
        func simulado(_ m: Mensaje) -> Mensaje? {
            var a = Oido(); guard let p = a.llego(m.bytes).first else { return nil }
            pasos.append([p.id, p.tipo])
            let d: [UInt8] = switch (p.id, p.tipo, p.datos[0]) {
            case (0, 1, _): [0xE0, 0x10]
            case (0, 2, 0x80): [0xE0, 4, 0]
            case (2, 1, _): [0xE0, 0, 0] + Array("MVH-SIMULADO".utf8) + [0]
            case (0x34, 1, _): [0xE0, 2]
            case (2, 0, _), (0x10, 0, _): [0xE0] + [UInt8](repeating: 0, count: 20)
            default: [0xC0 + p.datos[0], 1] }
            var b = Oido(); return b.llego(Mensaje(p.id + 1, p.tipo, d).bytes).first
        }
        let p = Pioneer(simulado); try p.saludar(DateComponents(year: 2026, month: 12, day: 23, hour: 18, minute: 0, second: 0))
        v("saludo completo", pasos.count == 18 && pasos.last == [0, 0x20])
        let tono = try p.tono(); v("lee modelo y tono", p.datos.modelo == "MVH-SIMULADO" && tono == "Natural")
        do { try p.pedir(Mensaje(0x22, 0x01, [0, 2])); v("no deja cambiar ajustes", false) } catch { v("no deja cambiar ajustes", error as? Pioneer.Falla == .prohibido) }
        do { try Pioneer { Mensaje($0.id + 1, $0.tipo, [0xC0, 0]) }.pedir(Mensaje(0, 0, [0])); v("rechazo", false) } catch { v("si el estéreo rechaza, se detiene", error as? Pioneer.Falla == .rechazo(0, 0)) }
        print("fallas:", mal)
    }
}
