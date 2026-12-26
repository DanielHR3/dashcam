import Foundation
import IOBluetooth
import NucleoEstereo
import ProtocoloPioneer

/// Habla con el Pioneer desde la Mac: la Mac anuncia el servicio y el estéreo se conecta a ella.
final class CanalBluetooth: NSObject, Canal, IOBluetoothRFCOMMChannelDelegate {
    static let servicio = "87301616C0F848BBAA385D79FAF3DE92"
    private var canal: IOBluetoothRFCOMMChannel?
    var conectado: Bool { canal != nil }
    static var encendido: Bool { IOBluetoothHostController.default()?.powerState == kBluetoothHCIPowerStateON }
    private var registro: IOBluetoothSDPServiceRecord?, aviso: IOBluetoothUserNotification?
    var alLlegar: ([UInt8]) -> Void = { _ in }, alCortar: () -> Void = {}

    static func uuid(_ h: String) -> IOBluetoothSDPUUID {
        let c = Array(h), b = stride(from: 0, to: c.count, by: 2).map { UInt8(String(c[$0...($0 + 1)]), radix: 16)! }
        return IOBluetoothSDPUUID(data: Data(b))
    }
    func anunciar() -> BluetoothRFCOMMChannelID? {
        let datos: [String: Any] = [
            "0001 - ServiceClassIDList": [Self.uuid(Self.servicio)],
            "0004 - ProtocolDescriptorList": [[Self.uuid("0100")], [Self.uuid("0003"), ["DataElementSize": 1, "DataElementType": 1, "DataElementValue": 5]]],
            "0005 - BrowseGroupList*": [Self.uuid("1002")],
            "0100 - ServiceName*": "CarRemoteProtocol",
        ]
        guard let r = IOBluetoothSDPServiceRecord.publishedServiceRecord(with: datos) else { return nil }
        registro = r
        var n: BluetoothRFCOMMChannelID = 0
        guard r.getRFCOMMChannelID(&n) == kIOReturnSuccess else { return nil }
        aviso = IOBluetoothRFCOMMChannel.register(forChannelOpenNotifications: self, selector: #selector(abrio(_:canal:)), withChannelID: n, direction: kIOBluetoothUserNotificationChannelDirectionIncoming)
        return aviso == nil ? nil : n
    }
    @objc private func abrio(_ a: IOBluetoothUserNotification, canal c: IOBluetoothRFCOMMChannel) {
        guard canal == nil else { return }
        canal = c; c.setDelegate(self)
    }
    func mandar(_ b: [UInt8]) throws {
        guard let canal else { throw Falla.sinConexion }
        for i in stride(from: 0, to: b.count, by: Int(canal.getMTU())) {
            var p = Array(b[i..<min(b.count, i + Int(canal.getMTU()))])
            if canal.writeSync(&p, length: UInt16(p.count)) != kIOReturnSuccess { throw Falla.sinConexion }
        }
    }
    func rfcommChannelData(_ c: IOBluetoothRFCOMMChannel!, data p: UnsafeMutableRawPointer!, length n: Int) {
        alLlegar(Array(UnsafeRawBufferPointer(start: p, count: n)))
    }
    func rfcommChannelClosed(_ c: IOBluetoothRFCOMMChannel!) { canal = nil; alCortar() }
    func cerrar() { _ = canal?.close(); aviso?.unregister(); _ = registro?.remove() }
}
