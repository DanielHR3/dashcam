/// Cambia un ajuste y comprueba que quedó. Si no, regresa el valor anterior. Entrega lo que había antes.
public struct CambiarAjuste {
    private let estereo: Estereo
    public init(en estereo: Estereo) { self.estereo = estereo }

    @discardableResult public func callAsFunction(_ a: Ajuste, a nueva: Opcion) throws -> Opcion {
        guard estereo.ajustes.contains(a), a.opciones.contains(nueva) else { throw Falla.noPermitido }
        // Si el valor de antes no se conoce, `leer` falla aquí y no se cambia: no se podría regresar.
        let antes = try estereo.leer(a)
        guard antes != nueva else { return antes }
        do {
            try estereo.escribir(nueva, en: a)
            guard try estereo.leer(a) == nueva else { throw Falla.sinRespuesta }
        } catch Falla.noPermitido {
            throw Falla.noPermitido
        } catch {
            if (try? estereo.leer(a)) != antes { try? estereo.escribir(antes, en: a) }
            throw Falla.noQuedo(regreso: (try? estereo.leer(a)) == antes)
        }
        return antes
    }
}
