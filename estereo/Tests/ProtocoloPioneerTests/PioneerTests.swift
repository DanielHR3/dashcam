import XCTest
@testable import ProtocoloPioneer

final class PioneerTests: XCTestCase {
    private var s: PioneerSimulado!, e: Enlace!, lector: Pioneer!, editor: Pioneer!

    override func setUp() {
        s = PioneerSimulado(); e = s.enlace()
        lector = Pioneer(e.pedir); editor = Pioneer(permitirCambios: true, e.pedir)
    }
    private func espera<T>(_ f: Pioneer.Falla, linea: UInt = #line, _ accion: () throws -> T) {
        XCTAssertThrowsError(try accion(), line: linea) { XCTAssertEqual($0 as? Pioneer.Falla, f, line: linea) }
    }

    func testSaludoCompleto() throws {
        try lector.saludar(DateComponents(year: 2026, month: 12, day: 25, hour: 18, minute: 0, second: 0))
        XCTAssertEqual(s.pedidos.count, 18)
        XCTAssertEqual(lector.datos.clase, 0x10); XCTAssertEqual(lector.datos.version, [4, 0]); XCTAssertEqual(lector.datos.modelo, "MVH-SIMULADO")
    }
    func testLeeElTonoAunqueLlegueUnAviso() throws { XCTAssertEqual(try lector.valor(.tono), 2) }
    func testConfirmaElAviso() throws { _ = try lector.valor(.tono); XCTAssertEqual(s.confirmados, [Mensaje(0x10, 0x01, [0xD2])]) }
    func testSinPermisoNoCambia() { espera(.prohibido) { try lector.cambiar(.tono, a: 3) }; XCTAssertEqual(s.tono, 2) }
    func testCambiaYDiceCualHabia() throws { XCTAssertEqual(try editor.cambiar(.tono, a: 15), 2); XCTAssertEqual(s.tono, 15) }
    func testLoRegresa() throws { try editor.cambiar(.tono, a: 15); try editor.cambiar(.tono, a: 2); XCTAssertEqual(s.tono, 2) }
    func testNiConPermisoMandaOtraCosa() {
        espera(.prohibido) { try editor.pedir(Mensaje(0x22, 0x00, [0, 1])) }
        espera(.prohibido) { try editor.pedir(Mensaje(0x22, 0x01, [0, 99])) }
        XCTAssertTrue(s.pedidos.isEmpty)
    }
    func testSiNoQuedoRegresaElOriginal() { s.terco = true; espera(.noQuedo(regreso: true)) { try editor.cambiar(.tono, a: 3) }; XCTAssertEqual(s.tono, 2) }
    func testSiLoRechazaSigueIgual() { espera(.noQuedo(regreso: true)) { try editor.cambiar(.loudness, a: 1) }; XCTAssertEqual(s.loudness, 0) }
    func testInsisteTresVeces() throws { s.mudos = 2; XCTAssertEqual(try lector.valor(.tono), 2); XCTAssertEqual(s.pedidos.count, 3) }
    func testLuegoSeRinde() { s.mudos = 3; espera(.sinRespuesta) { try lector.valor(.tono) } }
    func testSiSeDespideYaNoMandaNada() {
        e.llego(Mensaje(0x21, 0xF0, [0]).bytes)
        XCTAssertTrue(e.cerrado); XCTAssertNil(e.pedir(Mensaje(0x34, 1, [0x80]))); XCTAssertTrue(s.pedidos.isEmpty)
    }
}
