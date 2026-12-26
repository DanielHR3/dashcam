import Foundation
import NucleoEstereo

/// Traduce los ajustes a mensajes de Pioneer. Solo con permiso cambia uno de los tres de su tabla. No toca el programa interno.
public final class EstereoPioneer: Estereo {
    public struct Datos: Equatable { public internal(set) var clase: UInt8 = 0, version: [UInt8] = [], modelo = "" }

    /// Con qué números se lee y se cambia cada ajuste. Todos se regresan también desde la perilla.
    private struct Renglon {
        let ajuste: Ajuste, leer: UInt8, cambiar: UInt8, codigos: [UInt8]
        init(_ id: String, _ nombre: String, leer: UInt8, cambiar: UInt8, _ opciones: KeyValuePairs<UInt8, String>) {
            ajuste = Ajuste(id: id, nombre: nombre, opciones: opciones.map { Opcion(id: $0.value.lowercased(), nombre: $0.value) })
            self.leer = leer; self.cambiar = cambiar; codigos = opciones.map(\.key)
        }
        func opcion(_ codigo: UInt8) -> Opcion? { codigos.firstIndex(of: codigo).map { ajuste.opciones[$0] } }
        func codigo(_ o: Opcion) -> UInt8? { ajuste.opciones.firstIndex(of: o).map { codigos[$0] } }
    }
    private static let tabla = [
        Renglon("tono", "Tono", leer: 0x80, cambiar: 0x00, [0: "Super Bass", 1: "Powerful", 2: "Natural", 3: "Vocal", 10: "Flat", 11: "Custom 1", 12: "Custom 2", 15: "Vivid", 16: "Dynamic"]),
        Renglon("loudness", "Loudness", leer: 0x8A, cambiar: 0x10, [0: "Apagado", 1: "Bajo", 2: "Medio", 3: "Alto"]),
        Renglon("detalle", "Detalle", leer: 0x92, cambiar: 0x24, [0: "Apagado", 1: "Modo 1", 2: "Modo 2"]),
    ]
    /// Se conocen sin conectarse, para revisar lo que se pide antes de abrir el Bluetooth.
    public static let ajustes = tabla.map(\.ajuste)

    /// 10 estado, 34 ajustes; el resto es el saludo. Los 22 cambian ajustes: ver `permitido`.
    private static let permitidos: Set<UInt8> = [0x00, 0x02, 0x04, 0x10, 0x12, 0x34]
    private let enlace: Enlace, permitirCambios: Bool
    public private(set) var datos = Datos()
    public var ajustes: [Ajuste] { Self.ajustes }

    public init(_ enlace: Enlace, permitirCambios: Bool = false) { self.enlace = enlace; self.permitirCambios = permitirCambios }

    public func leer(_ a: Ajuste) throws -> Opcion {
        guard let r = Self.renglon(a) else { throw Falla.noPermitido }
        let d = try pedir(Mensaje(0x34, 0x01, [r.leer]))
        guard d.count > 1 else { throw Falla.sinRespuesta }
        guard let o = r.opcion(d[1]) else { throw Falla.valorDesconocido }
        return o
    }

    public func escribir(_ o: Opcion, en a: Ajuste) throws {
        guard let r = Self.renglon(a), let codigo = r.codigo(o) else { throw Falla.noPermitido }
        try pedir(Mensaje(0x22, 0x01, [r.cambiar, codigo]))
    }

    /// Abre la plática. También le manda al estéreo la fecha y la hora.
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

    /// Última barrera: aunque algo más fallara, de aquí no sale otra orden de cambio.
    private func permitido(_ m: Mensaje) -> Bool {
        if Self.permitidos.contains(m.id) { return true }
        guard permitirCambios, m.id == 0x22, m.tipo == 0x01, m.datos.count == 2 else { return false }
        return Self.tabla.contains { $0.cambiar == m.datos[0] && $0.codigos.contains(m.datos[1]) }
    }

    @discardableResult func pedir(_ m: Mensaje) throws -> [UInt8] {
        guard permitido(m) else { throw Falla.noPermitido }
        let d = try enlace.pedir(m).datos
        if d.count == 2, d[1] == 0, d[0] >= 0xC0, d[0] < 0xE0 { throw Falla.rechazado }
        return d
    }

    private static func renglon(_ a: Ajuste) -> Renglon? { tabla.first { $0.ajuste == a } }
}
