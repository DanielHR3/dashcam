import XCTest
import NucleoEstereo
import ProtocoloPioneer
@testable import estereo

private final class EstereoFalso: Estereo {
    let ajustes = EstereoPioneer.ajustes
    var valores: [String: Opcion] = [:], falla: Falla?, terco = false
    init() { for a in ajustes { valores[a.id] = a.opciones[0] } }
    func leer(_ a: Ajuste) throws -> Opcion { if let falla { throw falla }; return valores[a.id]! }
    func escribir(_ o: Opcion, en a: Ajuste) throws { if terco { throw Falla.rechazado }; valores[a.id] = o }
}

final class ProgramaTests: XCTestCase {
    private let e = EstereoFalso(), ajustes = EstereoPioneer.ajustes
    private var dicho = [String]()
    private func atender(_ a: String...) throws -> Salida { Consola(estereo: e, decir: { self.dicho.append($0) }).atender(try Comando(a, ajustes: ajustes)) }

    func testEntiendeLosTresComandos() throws {
        XCTAssertEqual(try Comando(["revisar"], ajustes: ajustes), .revisar)
        XCTAssertEqual(try Comando(["leer"], ajustes: ajustes), .leer)
        XCTAssertEqual(try Comando(["cambiar", "Tono", "NATURAL"], ajustes: ajustes), .cambiar(ajustes[0], ajustes[0].opciones[2]))
    }
    func testLoMalEscritoSaleCon2() {
        for a in [[], ["borrar"], ["leer", "x"], ["cambiar"], ["cambiar", "tono"], ["cambiar", "tono", "Rock"], ["cambiar", "firmware", "1"]] {
            XCTAssertEqual(Programa.correr(a), .malEscrito, "\(a)")
        }
    }
    func testSoloCambiarPideElPermiso() throws {
        XCTAssertFalse(Comando.leer.cambiaAlgo); XCTAssertFalse(Comando.revisar.cambiaAlgo)
        XCTAssertTrue(try Comando(["cambiar", "tono", "Flat"], ajustes: ajustes).cambiaAlgo)
    }
    func testLeer() throws { XCTAssertEqual(try atender("leer"), .bien); XCTAssertEqual(dicho, ["Tono: Super Bass", "Loudness: Apagado", "Detalle: Apagado"]) }
    func testLeerSinRespuestaEsFalla() throws { e.falla = .sinRespuesta; XCTAssertEqual(try atender("leer"), .falla) }
    func testValorDesconocidoNoEsFalla() throws { e.falla = .valorDesconocido; XCTAssertEqual(try atender("leer"), .bien) }
    func testCambiarDiceComoRegresarlo() throws {
        XCTAssertEqual(try atender("cambiar", "tono", "Natural"), .bien)
        XCTAssertEqual(e.valores["tono"]?.nombre, "Natural"); XCTAssertTrue(dicho.last!.hasSuffix("estereo cambiar tono \"Super Bass\""))
    }
    func testCambioRechazadoEsFalla() throws { e.terco = true; XCTAssertEqual(try atender("cambiar", "tono", "Natural"), .falla); XCTAssertEqual(dicho.last, "No se pudo cambiar Tono: quedó como estaba.") }
}
