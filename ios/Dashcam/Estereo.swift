import Foundation

/// Historial de la conexión con el estéreo. Si regresa pronto fue un corte; si no, se apagó el coche o te bajaste.
struct Historial: Codable, Equatable {
    struct Corte: Codable, Equatable, Identifiable { let inicio: Date; let segundos: Int; var id: Date { inicio } }
    static let limite: TimeInterval = 180
    private(set) var cortes: [Corte] = []
    private(set) var seFue: Date?

    mutating func cambio(conectado: Bool, _ ahora: Date) {
        if !conectado { if seFue == nil { seFue = ahora }; return }
        guard let f = seFue else { return }
        seFue = nil
        let d = ahora.timeIntervalSince(f)
        if d >= 1, d <= Self.limite { cortes = Array(([Corte(inicio: f, segundos: Int(d.rounded()))] + cortes).prefix(50)) }
    }
    mutating func borrar() { cortes = [] }
    func deHoy(_ ahora: Date = .now) -> Int { cortes.filter { Calendar.current.isDate($0.inicio, inSameDayAs: ahora) }.count }
}

/// Los ajustes que se hacen a mano en el Pioneer MVH-S325BT: iOS no deja cambiarlos desde aquí.
struct Ajuste: Identifiable {
    let id: String, titulo: String, camino: String, valor: String
    static let conexion = [
        Ajuste(id: "omitir", titulo: "Olvidar el estéreo en el iPhone", camino: "Ajustes, Bluetooth, ⓘ del Pioneer", valor: "Omitir dispositivo"),
        Ajuste(id: "memoria", titulo: "Borrar los celulares guardados", camino: "SYSTEM › BT MEM CLEAR", valor: "YES"),
        Ajuste(id: "autoapp", titulo: "Que no abra sola la app de Pioneer", camino: "SYSTEM › AUTO APP CONN", valor: "OFF"),
        Ajuste(id: "emparejar", titulo: "Emparejar de nuevo", camino: "Bluetooth del iPhone y del estéreo", valor: "Mismo número en los dos"),
    ]
    static let cable = [
        Ajuste(id: "wired", titulo: "Usar el iPhone por cable", camino: "SYSTEM › APP CONTROL", valor: "WIRED"),
        Ajuste(id: "usbauto", titulo: "Que entre solo al conectarlo", camino: "SYSTEM › USB AUTO", valor: "ON"),
    ]
    static let sonido = [
        Ajuste(id: "hpf", titulo: "Voz y música más claras", camino: "AUDIO › CROSSOVER › FRONT y REAR › HPF", valor: "80 HZ"),
        Ajuste(id: "eq", titulo: "Tono", camino: "AUDIO › EQ SETTING", valor: "NATURAL o VIVID"),
        Ajuste(id: "rtrv", titulo: "Más detalle", camino: "AUDIO › S.RTRV", valor: "1"),
        Ajuste(id: "loud", titulo: "Más cuerpo a volumen bajo", camino: "AUDIO › LOUDNESS", valor: "LOW"),
    ]
}

/// Tonos para revisar las bocinas: cada uno sale solo por el lado que dice.
enum Tono: String, CaseIterable, Identifiable {
    case izquierda = "Izquierda", derecha = "Derecha", graves = "Graves", voz = "Voz"
    var id: String { rawValue }
    private var hz: Double { switch self { case .graves: 80; case .voz: 1000; default: 440 } }

    /// WAV estéreo de 16 bits, 2 segundos, a volumen moderado y con entrada y salida suaves para que no truene.
    func wav() -> Data {
        let r = 44100, n = r * 2, rampa = 2205.0
        var d = Data()
        func e32(_ x: Int) { withUnsafeBytes(of: UInt32(x).littleEndian) { d.append(contentsOf: $0) } }
        func e16(_ x: Int) { withUnsafeBytes(of: Int16(x).littleEndian) { d.append(contentsOf: $0) } }
        d.append(contentsOf: "RIFF".utf8); e32(36 + n * 4); d.append(contentsOf: "WAVEfmt ".utf8)
        e32(16); e16(1); e16(2); e32(r); e32(r * 4); e16(4); e16(16); d.append(contentsOf: "data".utf8); e32(n * 4)
        for i in 0..<n {
            let suave = min(1, Double(i) / rampa, Double(n - 1 - i) / rampa)
            let v = Int(sin(2 * .pi * hz * Double(i) / Double(r)) * suave * 0.25 * 32767)
            e16(self == .derecha ? 0 : v); e16(self == .izquierda ? 0 : v)
        }
        return d
    }
}
