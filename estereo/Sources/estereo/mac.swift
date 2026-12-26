import Foundation
import IOBluetooth
import ProtocoloPioneer

/// Habla con el Pioneer desde la Mac: la Mac anuncia el servicio y el estéreo se conecta a ella.
final class Puerta: NSObject, IOBluetoothRFCOMMChannelDelegate {
    static let servicio = "87301616C0F848BBAA385D79FAF3DE92"
    private(set) var canal: IOBluetoothRFCOMMChannel?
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
    func mandar(_ b: [UInt8]) {
        guard let canal else { return }
        for i in stride(from: 0, to: b.count, by: Int(canal.getMTU())) {
            var p = Array(b[i..<min(b.count, i + Int(canal.getMTU()))])
            if canal.writeSync(&p, length: UInt16(p.count)) != kIOReturnSuccess { alCortar(); return }
        }
    }
    func rfcommChannelData(_ c: IOBluetoothRFCOMMChannel!, data p: UnsafeMutableRawPointer!, length n: Int) {
        alLlegar(Array(UnsafeRawBufferPointer(start: p, count: n)))
    }
    func rfcommChannelClosed(_ c: IOBluetoothRFCOMMChannel!) { canal = nil; alCortar() }
    func cerrar() { _ = canal?.close(); aviso?.unregister(); _ = registro?.remove() }
}

@main struct Mac {
    static func esperar(_ s: TimeInterval, _ listo: () -> Bool) -> Bool {
        let fin = Date().addingTimeInterval(s)
        while !listo(), Date() < fin { RunLoop.current.run(mode: .default, before: min(fin, Date().addingTimeInterval(0.05))) }
        return listo()
    }
    static func sale(_ t: String) -> Never { print(t); exit(1) }

    static func main() {
        setvbuf(stdout, nil, _IOLBF, 0)
        let a = Array(CommandLine.arguments.dropFirst())
        var cambio: (Ajuste, UInt8)?
        switch a.first {
        case "revisar", "leer": break
        case "cambiar":
            guard a.count == 3, let x = Ajuste.todos.first(where: { $0.nombre == a[1] }), let v = x.opciones.first(where: { $0.value.lowercased() == a[2].lowercased() }) else {
                sale("Opciones:\n" + Ajuste.todos.map { "  \($0.nombre): " + $0.opciones.sorted { $0.key < $1.key }.map(\.value).joined(separator: ", ") }.joined(separator: "\n"))
            }
            cambio = (x, v.key)
        default: sale("Uso: ./pioneer revisar | leer | cambiar tono \"Natural\"")
        }

        guard IOBluetoothHostController.default()?.powerState == kBluetoothHCIPowerStateON else { sale("El Bluetooth de la Mac está apagado o sin permiso.") }
        let puerta = Puerta()
        guard let n = puerta.anunciar() else { sale("La Mac no pudo anunciar el servicio.") }
        defer { puerta.cerrar() }
        print("La Mac ya anuncia el servicio (canal \(n)).")
        if a.first == "revisar" { return }

        print("Empareja el Pioneer con esta Mac y elige APP en el estéreo. Espero 2 minutos…")
        guard esperar(120, { puerta.canal != nil }) else { print("El estéreo no se conectó."); return }
        let e = Enlace(escribir: puerta.mandar, esperar: esperar)
        puerta.alLlegar = e.llego; puerta.alCortar = e.seCorto
        let p = Pioneer(permitirCambios: cambio != nil, e.pedir)
        do {
            try p.saludar(Calendar(identifier: .gregorian).dateComponents([.year, .month, .day, .hour, .minute, .second], from: .now))
            print("Modelo: \(p.datos.modelo), protocolo \(p.datos.version.map(String.init).joined(separator: "."))")
            let latido = Timer(timeInterval: 5, repeats: true) { _ in e.latido() }
            RunLoop.current.add(latido, forMode: .default); defer { latido.invalidate() }
            for x in Ajuste.todos {
                if let v = try? p.valor(x) { print("\(x.nombre): \(x.opciones[v] ?? "otro (\(v))")") } else { print("\(x.nombre): no contesta") }
            }
            if let (x, v) = cambio {
                let antes = try p.cambiar(x, a: v)
                print("Listo: \(x.nombre) pasó de \(x.opciones[antes]!) a \(x.opciones[v]!).\nPara regresarlo: ./pioneer cambiar \(x.nombre) \"\(x.opciones[antes]!)\"")
            }
        } catch Pioneer.Falla.noQuedo(let r) { print(r ? "No se pudo cambiar; quedó como estaba." : "No se pudo cambiar ni confirmar el valor anterior. Revísalo con la perilla.")
        } catch { print("El estéreo se conectó, pero no siguió la plática: \(error)") }
    }
}
