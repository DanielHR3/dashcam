/// Lo que el núcleo necesita de cualquier estéreo. Cada marca lo cumple en su propio módulo.
public protocol Estereo: AnyObject {
    var ajustes: [Ajuste] { get }
    /// Lanza `valorDesconocido` si el estéreo contesta algo que no está en las opciones.
    func leer(_ a: Ajuste) throws -> Opcion
    /// Lanza `noPermitido` solo si no llegó a mandar nada.
    func escribir(_ o: Opcion, en a: Ajuste) throws
}

public enum Falla: Error, Equatable {
    case sinConexion, sinRespuesta, rechazado, noPermitido, valorDesconocido
    case noQuedo(regreso: Bool)
}
