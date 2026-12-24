import Foundation

/// Mensajes del Pioneer: 9F 02, id, tipo, datos, suma, 9F 03. Dentro, cada 9F va doble.
struct Mensaje: Equatable {
    let id: UInt8, tipo: UInt8, datos: [UInt8]
    init(_ id: UInt8, _ tipo: UInt8, _ datos: [UInt8]) { self.id = id; self.tipo = tipo; self.datos = datos }

    var bytes: [UInt8] {
        let c = [id, tipo] + datos + [datos.reduce(id ^ tipo, ^)]
        return [0x9F, 2] + c.flatMap { $0 == 0x9F ? [$0, $0] : [$0] } + [0x9F, 3]
    }
}

/// Junta lo que va llegando y entrega mensajes completos. Lo que no cuadra se tira.
struct Oido {
    private var cuerpo: [UInt8]?, marca = false
    mutating func llego(_ b: [UInt8]) -> [Mensaje] {
        var r = [Mensaje]()
        for x in b {
            if marca {
                marca = false
                switch x {
                case 2: cuerpo = []
                case 3:
                    if let c = cuerpo, c.count >= 4, c.dropLast().reduce(0, ^) == c.last { r.append(Mensaje(c[0], c[1], Array(c[2..<(c.count - 1)]))) }
                    cuerpo = nil
                case 0x9F: cuerpo?.append(x)
                default: cuerpo = nil
                }
            } else if x == 0x9F { marca = true } else { cuerpo?.append(x) }
            if (cuerpo?.count ?? 0) > 4096 { cuerpo = nil }
        }
        return r
    }
}

/// Primera etapa: saluda y LEE. No tiene ninguna orden que cambie ajustes ni toque el programa interno.
final class Pioneer {
    enum Falla: Error, Equatable { case rechazo(UInt8, UInt8), sinRespuesta, prohibido }
    struct Datos: Equatable { var clase: UInt8 = 0, version: [UInt8] = [], modelo = "" }
    /// (tipo de lectura) 10 estado, 34 ajustes; el resto es el saludo. Los 22 cambian ajustes y aquí no pasan.
    private static let permitidos: Set<UInt8> = [0x00, 0x02, 0x04, 0x10, 0x12, 0x34]
    private let pedirCrudo: (Mensaje) -> Mensaje?
    private(set) var datos = Datos()
    init(_ pedir: @escaping (Mensaje) -> Mensaje?) { pedirCrudo = pedir }

    @discardableResult func pedir(_ m: Mensaje) throws -> [UInt8] {
        guard Self.permitidos.contains(m.id) else { throw Falla.prohibido }
        guard let r = pedirCrudo(m) else { throw Falla.sinRespuesta }
        guard r.id == m.id &+ 1, r.tipo == m.tipo else { throw Falla.sinRespuesta }
        if r.datos.count == 2, r.datos[1] == 0, r.datos[0] >= 0xC0, r.datos[0] < 0xE0 { throw Falla.rechazo(m.id, m.tipo) }
        return r.datos
    }

    func saludar(_ hora: DateComponents) throws {
        try pedir(Mensaje(0, 0x00, [0]))
        datos.clase = try pedir(Mensaje(0, 0x01, [0x80])).dropFirst().first ?? 0
        let v = Array(try pedir(Mensaje(0, 0x02, [0x80])).dropFirst())
        let mayor = v.first ?? 4
        datos.version = mayor >= 3 ? [mayor, v.count > 1 ? v[1] : 0] : [mayor]
        try pedir(Mensaje(0, 0x02, [0] + datos.version))
        try pedir(Mensaje(0, 0x00, [1]))
        try pedir(Mensaje(0, 0x10, [0]))
        try pedir(Mensaje(0, 0x11, [0]))
        try pedir(Mensaje(2, 0x00, [0x80]))
        try pedir(Mensaje(0x10, 0x00, [0x80]))
        let n = try pedir(Mensaje(2, 0x01, [0x80]))
        datos.modelo = String(decoding: n.dropFirst(3).prefix { $0 != 0 }, as: UTF8.self)
        try pedir(Mensaje(0, 0x11, [1]))
        try pedir(Mensaje(0, 0x12, [0]))
        try pedir(Mensaje(4, 0x00, [0, 1, 0, 0]))
        try pedir(Mensaje(0x12, 0x00, [0, 0, 0, 0, 0, 0]))
        let a = hora.year ?? 2026
        try pedir(Mensaje(4, 0x01, [0] + [hora.hour, hora.minute, hora.second, hora.month, hora.day].map { UInt8($0 ?? 0) } + [UInt8(a >> 8), UInt8(a & 255)]))
        try pedir(Mensaje(0, 0x12, [1]))
        try pedir(Mensaje(0, 0x10, [1]))
        try pedir(Mensaje(0, 0x20, [0]))
    }

    static let tonos: [UInt8: String] = [0: "Super Bass", 1: "Powerful", 2: "Natural", 3: "Vocal", 10: "Flat", 11: "Custom 1", 12: "Custom 2", 15: "Vivid", 16: "Dynamic"]
    func tono() throws -> String {
        let d = try pedir(Mensaje(0x34, 0x01, [0x80])); guard d.count > 1 else { throw Falla.sinRespuesta }
        return Self.tonos[d[1]] ?? "Otro (\(d[1]))"
    }
}
