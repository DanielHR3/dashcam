import Foundation
import ProtocoloPioneer

/// Arma las piezas: Bluetooth, protocolo de Pioneer y consola.
@main struct Programa {
    static func main() {
        setvbuf(stdout, nil, _IOLBF, 0)
        exit(correr(Array(CommandLine.arguments.dropFirst())).rawValue)
    }

    static func correr(_ argumentos: [String]) -> Salida {
        let c: Comando
        do { c = try Comando(argumentos, ajustes: EstereoPioneer.ajustes) } catch {
            print((error as? Comando.MalEscrito)?.ayuda ?? "\(error)"); return .malEscrito
        }
        guard CanalBluetooth.encendido else { print("El Bluetooth de la Mac está apagado o sin permiso."); return .falla }
        let canal = CanalBluetooth()
        defer { canal.cerrar() }
        guard let n = canal.anunciar() else { print("La Mac no pudo anunciar el servicio."); return .falla }
        print("La Mac ya anuncia el servicio (canal \(n)).")
        if c == .revisar { return .bien }

        print("Empareja el Pioneer con esta Mac y elige APP en el estéreo. Espero 2 minutos…")
        guard esperar(120, { canal.conectado }) else { print("El estéreo no se conectó."); return .falla }
        let enlace = Enlace(canal, esperar: esperar), pioneer = EstereoPioneer(enlace, permitirCambios: c.cambiaAlgo)
        do { try pioneer.saludar(Calendar(identifier: .gregorian).dateComponents([.year, .month, .day, .hour, .minute, .second], from: .now)) } catch {
            print("El estéreo se conectó, pero no siguió la plática: " + Consola.explicar(error)); return .falla
        }
        print("Modelo: \(pioneer.datos.modelo), protocolo \(pioneer.datos.version.map(String.init).joined(separator: "."))")
        let latido = Timer(timeInterval: 5, repeats: true) { _ in enlace.latido() }
        RunLoop.current.add(latido, forMode: .default); defer { latido.invalidate() }
        return Consola(estereo: pioneer, decir: { print($0) }).atender(c)
    }

    /// Espera sin detener el Bluetooth, que entrega sus datos por este mismo ciclo.
    private static func esperar(_ s: TimeInterval, _ listo: () -> Bool) -> Bool {
        let fin = Date().addingTimeInterval(s)
        while !listo(), Date() < fin { RunLoop.current.run(mode: .default, before: min(fin, Date().addingTimeInterval(0.05))) }
        return listo()
    }
}
