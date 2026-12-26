/// Un valor posible de un ajuste, por ejemplo "Natural".
public struct Opcion: Equatable, Sendable {
    public let id: String, nombre: String
    public init(id: String, nombre: String) { self.id = id; self.nombre = nombre }
}

/// Algo que el estéreo deja leer y cambiar. No sabe con qué mensajes se logra.
public struct Ajuste: Equatable, Sendable {
    public let id: String, nombre: String, opciones: [Opcion]
    public init(id: String, nombre: String, opciones: [Opcion]) { self.id = id; self.nombre = nombre; self.opciones = opciones }
}
