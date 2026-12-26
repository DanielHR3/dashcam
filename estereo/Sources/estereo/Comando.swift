import NucleoEstereo

/// Lo que se le pide al programa, ya revisado.
enum Comando: Equatable {
    case revisar, leer, cambiar(Ajuste, Opcion)

    struct MalEscrito: Error, Equatable { let ayuda: String }

    init(_ a: [String], ajustes: [Ajuste]) throws {
        switch (a.first, a.count) {
        case ("revisar", 1): self = .revisar
        case ("leer", 1): self = .leer
        case ("cambiar", _):
            guard a.count == 3, let x = ajustes.first(where: { $0.id == a[1].lowercased() }), let o = x.opciones.first(where: { $0.id == a[2].lowercased() }) else {
                throw MalEscrito(ayuda: "Opciones:\n" + ajustes.map { "  \($0.id): " + $0.opciones.map(\.nombre).joined(separator: ", ") }.joined(separator: "\n"))
            }
            self = .cambiar(x, o)
        default: throw MalEscrito(ayuda: "Uso: estereo revisar | leer | cambiar tono \"Natural\"")
        }
    }
    var cambiaAlgo: Bool { if case .cambiar = self { true } else { false } }
}

enum Salida: Int32 { case bien = 0, falla = 1, malEscrito = 2 }
