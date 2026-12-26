import XCTest
import NucleoEstereo

/// Estéreo de mentira, sin marca ni mensajes. Anota lo que se le escribe.
private final class EstereoFalso: Estereo {
    static let grave = Opcion(id: "grave", nombre: "Grave"), claro = Opcion(id: "claro", nombre: "Claro")
    static let tono = Ajuste(id: "tono", nombre: "Tono", opciones: [grave, claro])
    var ajustes = [tono], actual: Opcion? = grave, escritos = [Opcion]()
    /// Qué pasa al escribir, según el número de escritura.
    var alEscribir: (EstereoFalso, Opcion, Int) throws -> Void = { e, o, _ in e.actual = o }
    func leer(_ a: Ajuste) throws -> Opcion { guard let actual else { throw Falla.valorDesconocido }; return actual }
    func escribir(_ o: Opcion, en a: Ajuste) throws { escritos.append(o); try alEscribir(self, o, escritos.count) }
}

final class CambiarAjusteTests: XCTestCase {
    private let e = EstereoFalso(), tono = EstereoFalso.tono, grave = EstereoFalso.grave, claro = EstereoFalso.claro
    private func espera(_ f: Falla, linea: UInt = #line, _ a: Ajuste? = nil, _ o: Opcion? = nil) {
        XCTAssertThrowsError(try CambiarAjuste(en: e)(a ?? tono, a: o ?? claro), line: linea) { XCTAssertEqual($0 as? Falla, f, line: linea) }
    }

    func testCambiaYEntregaElAnterior() throws { XCTAssertEqual(try CambiarAjuste(en: e)(tono, a: claro), grave); XCTAssertEqual(e.actual, claro) }
    func testSiYaEstabaNoEscribe() throws { XCTAssertEqual(try CambiarAjuste(en: e)(tono, a: grave), grave); XCTAssertEqual(e.escritos, []) }
    func testNoAceptaOpcionAjena() { espera(.noPermitido, tono, Opcion(id: "x", nombre: "X")); XCTAssertEqual(e.escritos, []) }
    func testNoAceptaAjusteAjeno() { espera(.noPermitido, Ajuste(id: "clave", nombre: "Clave", opciones: [claro])); XCTAssertEqual(e.escritos, []) }
    func testSinConocerElAnteriorNoCambia() { e.actual = nil; espera(.valorDesconocido); XCTAssertEqual(e.escritos, []) }
    func testSiQuedaOtroValorLoRegresa() {
        e.alEscribir = { e, o, n in e.actual = n == 1 ? nil : o }
        espera(.noQuedo(regreso: true)); XCTAssertEqual(e.actual, grave)
    }
    func testSiLoRechazaNoInsiste() {
        e.alEscribir = { _, _, _ in throw Falla.rechazado }
        espera(.noQuedo(regreso: true)); XCTAssertEqual(e.escritos, [claro])
    }
    func testAvisaSiNoPudoRegresar() {
        e.alEscribir = { e, _, _ in e.actual = nil; throw Falla.sinConexion }
        espera(.noQuedo(regreso: false))
    }
    func testSinPermisoNoIntentaRegresar() {
        e.alEscribir = { _, _, _ in throw Falla.noPermitido }
        espera(.noPermitido); XCTAssertEqual(e.escritos, [claro])
    }
}
