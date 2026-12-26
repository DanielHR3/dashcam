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
