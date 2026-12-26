import XCTest
import NucleoEstereo
@testable import ProtocoloPioneer

final class EstereoPioneerTests: XCTestCase {
    private var s: PioneerSimulado!, e: Enlace!, lector: EstereoPioneer!, editor: EstereoPioneer!
    private let tono = EstereoPioneer.ajustes[0], loudness = EstereoPioneer.ajustes[1]

    override func setUp() {
        s = PioneerSimulado(); e = s.enlace()
        lector = EstereoPioneer(e); editor = EstereoPioneer(e, permitirCambios: true)
    }
    private func opcion(_ n: String, _ a: Ajuste? = nil) -> Opcion { (a ?? tono).opciones.first { $0.nombre == n }! }
    private func espera<T>(_ f: Falla, linea: UInt = #line, _ accion: () throws -> T) {
        XCTAssertThrowsError(try accion(), line: linea) { XCTAssertEqual($0 as? Falla, f, line: linea) }
    }

    func testSaludoCompleto() throws {
        try lector.saludar(DateComponents(year: 2026, month: 12, day: 25, hour: 18, minute: 0, second: 0))
        XCTAssertEqual(s.pedidos.count, 18)
        XCTAssertEqual(lector.datos.clase, 0x10); XCTAssertEqual(lector.datos.version, [4, 0]); XCTAssertEqual(lector.datos.modelo, "MVH-SIMULADO")
    }
    func testLeeElTonoAunqueLlegueUnAviso() throws { XCTAssertEqual(try lector.leer(tono), opcion("Natural")) }
    func testConfirmaElAviso() throws { _ = try lector.leer(tono); XCTAssertEqual(s.confirmados, [Mensaje(0x10, 0x01, [0xD2])]) }
    func testSinPermisoNoCambia() { espera(.noPermitido) { try CambiarAjuste(en: lector)(tono, a: opcion("Vocal")) }; XCTAssertEqual(s.tono, 2) }
    func testCambiaYDiceCualHabia() throws { XCTAssertEqual(try CambiarAjuste(en: editor)(tono, a: opcion("Vivid")), opcion("Natural")); XCTAssertEqual(s.tono, 15) }
    func testLoRegresa() throws {
        let antes = try CambiarAjuste(en: editor)(tono, a: opcion("Vivid"))
        try CambiarAjuste(en: editor)(tono, a: antes); XCTAssertEqual(s.tono, 2)
    }
    func testNiConPermisoMandaOtraCosa() {
        espera(.noPermitido) { try editor.pedir(Mensaje(0x22, 0x00, [0, 1])) }
        espera(.noPermitido) { try editor.pedir(Mensaje(0x22, 0x01, [0, 99])) }
        espera(.noPermitido) { try editor.escribir(opcion("Alto", loudness), en: tono) }
        XCTAssertTrue(s.pedidos.isEmpty)
    }
    func testSiNoQuedoRegresaElOriginal() { s.terco = true; espera(.noQuedo(regreso: true)) { try CambiarAjuste(en: editor)(tono, a: opcion("Vocal")) }; XCTAssertEqual(s.tono, 2) }
    func testSiLoRechazaSigueIgual() { espera(.noQuedo(regreso: true)) { try CambiarAjuste(en: editor)(loudness, a: opcion("Bajo", loudness)) }; XCTAssertEqual(s.loudness, 0) }
    func testValorQueNoConoce() { s.tono = 9; espera(.valorDesconocido) { try lector.leer(tono) } }
    func testInsisteTresVeces() throws { s.mudos = 2; XCTAssertEqual(try lector.leer(tono), opcion("Natural")); XCTAssertEqual(s.pedidos.count, 3) }
    func testLuegoSeRinde() { s.mudos = 3; espera(.sinRespuesta) { try lector.leer(tono) }; XCTAssertEqual(s.pedidos.count, 3) }
    func testSiSeDespideYaNoMandaNada() {
        s.alLlegar(Mensaje(0x21, 0xF0, [0]).bytes)
        XCTAssertTrue(e.cerrado); espera(.sinConexion) { try lector.leer(tono) }; XCTAssertTrue(s.pedidos.isEmpty)
    }
    func testSiSeCortaAlMandarNoInsiste() { s.cortado = true; espera(.sinConexion) { try lector.leer(tono) }; XCTAssertTrue(e.cerrado) }
    func testSiElCanalAvisaCorte() { s.alCortar(); espera(.sinConexion) { try lector.leer(tono) }; XCTAssertTrue(s.pedidos.isEmpty) }
}
