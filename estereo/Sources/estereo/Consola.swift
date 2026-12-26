import NucleoEstereo

/// Hace lo pedido con un estéreo ya conectado y lo cuenta en palabras. No sabe de marcas ni de Bluetooth.
struct Consola {
    let estereo: Estereo, decir: (String) -> Void

    func atender(_ c: Comando) -> Salida {
        let leyo = mostrar()
        guard case let .cambiar(a, o) = c else { return leyo ? .bien : .falla }
        do {
            let antes = try CambiarAjuste(en: estereo)(a, a: o)
            decir(antes == o ? "\(a.nombre) ya estaba en \(o.nombre)." : "Listo: \(a.nombre) pasó de \(antes.nombre) a \(o.nombre).\nPara regresarlo: estereo cambiar \(a.id) \"\(antes.nombre)\"")
            return .bien
        } catch { decir("No se pudo cambiar \(a.nombre): " + Self.explicar(error)); return .falla }
    }

    /// Dice si todos contestaron. Un valor desconocido cuenta como respuesta.
    private func mostrar() -> Bool {
        var todos = true
        for a in estereo.ajustes {
            do { decir("\(a.nombre): \(try estereo.leer(a).nombre)") } catch {
                if (error as? Falla) != .valorDesconocido { todos = false }
                decir("\(a.nombre): " + Self.explicar(error))
            }
        }
        return todos
    }

    static func explicar(_ e: Error) -> String {
        switch e as? Falla {
        case .sinConexion: "se cortó la conexión."
        case .sinRespuesta: "no contesta."
        case .rechazado: "el estéreo no lo aceptó."
        case .noPermitido: "este programa no manda esa orden."
        case .valorDesconocido: "tiene un valor que no conozco."
        case .noQuedo(true): "quedó como estaba."
        case .noQuedo(false): "no pude confirmar el valor anterior. Revísalo con la perilla."
        case nil: "\(e)"
        }
    }
}
