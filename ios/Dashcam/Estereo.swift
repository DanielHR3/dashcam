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
    static let sonido = [
        Ajuste(id: "hpf", titulo: "Voz y música más claras", camino: "AUDIO › CROSSOVER › FRONT y REAR › HPF", valor: "80 HZ"),
        Ajuste(id: "eq", titulo: "Tono", camino: "AUDIO › EQ SETTING", valor: "NATURAL o VIVID"),
        Ajuste(id: "rtrv", titulo: "Más detalle", camino: "AUDIO › S.RTRV", valor: "1"),
        Ajuste(id: "loud", titulo: "Más cuerpo a volumen bajo", camino: "AUDIO › LOUDNESS", valor: "LOW"),
    ]
}
