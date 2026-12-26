/// Por donde viajan los bytes: Bluetooth en la Mac, un simulado en las pruebas.
public protocol Canal: AnyObject {
    var alLlegar: ([UInt8]) -> Void { get set }
    var alCortar: () -> Void { get set }
    func mandar(_ bytes: [UInt8]) throws
    func cerrar()
}
