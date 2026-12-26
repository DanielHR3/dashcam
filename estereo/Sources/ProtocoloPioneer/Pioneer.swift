import Foundation

/// Mensajes del Pioneer: 9F 02, id, tipo, datos, suma, 9F 03. Dentro, cada 9F va doble.
public struct Mensaje: Equatable {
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

/// Los únicos ajustes que se pueden cambiar. Todos se regresan desde la perilla o desde aquí.
public struct Ajuste {
    public let nombre: String, opciones: [UInt8: String]
    let leer: UInt8, cambiar: UInt8
    init(nombre: String, leer: UInt8, cambiar: UInt8, opciones: [UInt8: String]) { self.nombre = nombre; self.leer = leer; self.cambiar = cambiar; self.opciones = opciones }
    static let tono = Ajuste(nombre: "tono", leer: 0x80, cambiar: 0x00, opciones: Pioneer.tonos)
    static let loudness = Ajuste(nombre: "loudness", leer: 0x8A, cambiar: 0x10, opciones: [0: "Apagado", 1: "Bajo", 2: "Medio", 3: "Alto"])
    static let detalle = Ajuste(nombre: "detalle", leer: 0x92, cambiar: 0x24, opciones: [0: "Apagado", 1: "Modo 1", 2: "Modo 2"])
    public static let todos = [tono, loudness, detalle]
}

/// Saluda, lee y, solo con permiso, cambia un ajuste de `Ajuste.todos`. No toca el programa interno.
public final class Pioneer {
    public enum Falla: Error, Equatable { case rechazo(UInt8, UInt8), sinRespuesta, prohibido, noQuedo(regreso: Bool) }
    public struct Datos: Equatable { public internal(set) var clase: UInt8 = 0, version: [UInt8] = [], modelo = "" }
    /// (tipo de lectura) 10 estado, 34 ajustes; el resto es el saludo. Los 22 cambian ajustes: ver `permitido`.
    private static let permitidos: Set<UInt8> = [0x00, 0x02, 0x04, 0x10, 0x12, 0x34]
    private let permitirCambios: Bool
    private let pedirCrudo: (Mensaje) -> Mensaje?
    public private(set) var datos = Datos()
    public init(permitirCambios: Bool = false, _ pedir: @escaping (Mensaje) -> Mensaje?) { self.permitirCambios = permitirCambios; pedirCrudo = pedir }

    private func permitido(_ m: Mensaje) -> Bool {
        if Self.permitidos.contains(m.id) { return true }
        guard permitirCambios, m.id == 0x22, m.tipo == 0x01, m.datos.count == 2 else { return false }
        return Ajuste.todos.contains { $0.cambiar == m.datos[0] && $0.opciones[m.datos[1]] != nil }
    }

    @discardableResult func pedir(_ m: Mensaje) throws -> [UInt8] {
        guard permitido(m) else { throw Falla.prohibido }
        guard let r = pedirCrudo(m) else { throw Falla.sinRespuesta }
        guard r.id == m.id &+ 1, r.tipo == m.tipo else { throw Falla.sinRespuesta }
        if r.datos.count == 2, r.datos[1] == 0, r.datos[0] >= 0xC0, r.datos[0] < 0xE0 { throw Falla.rechazo(m.id, m.tipo) }
        return r.datos
    }

    public func saludar(_ hora: DateComponents) throws {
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

    public func valor(_ a: Ajuste) throws -> UInt8 {
        let d = try pedir(Mensaje(0x34, 0x01, [a.leer])); guard d.count > 1 else { throw Falla.sinRespuesta }
        return d[1]
    }
    /// Cambia y vuelve a leer. Si no quedó, regresa el valor anterior. Entrega lo que había antes.
    @discardableResult public func cambiar(_ a: Ajuste, a nuevo: UInt8) throws -> UInt8 {
        // Si el valor de antes no se conoce, no se podría regresar: no se cambia.
        guard permitirCambios, a.opciones[nuevo] != nil else { throw Falla.prohibido }
        let antes = try valor(a)
        guard a.opciones[antes] != nil else { throw Falla.prohibido }
        guard antes != nuevo else { return antes }
        do {
            try pedir(Mensaje(0x22, 0x01, [a.cambiar, nuevo]))
            guard try valor(a) == nuevo else { throw Falla.sinRespuesta }
        } catch {
            if (try? valor(a)) != antes { _ = try? pedir(Mensaje(0x22, 0x01, [a.cambiar, antes])) }
            throw Falla.noQuedo(regreso: (try? valor(a)) == antes)
        }
        return antes
    }
}
