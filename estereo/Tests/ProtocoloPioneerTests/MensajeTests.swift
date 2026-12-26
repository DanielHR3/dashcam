import XCTest
@testable import ProtocoloPioneer

final class MensajeTests: XCTestCase {
    private let m = Mensaje(0x34, 0x01, [0x80, 0x9F, 0x02, 0x9F, 0x03])
    private var oido = Oido()

    func testIdaYVueltaCon9FAdentro() { XCTAssertEqual(oido.llego(m.bytes), [m]) }
    func testLlegaBytePorByte() { XCTAssertEqual(m.bytes.flatMap { oido.llego([$0]) }, [m]) }
    func testMensajeDanadoSeTira() { var roto = m.bytes; roto[4] ^= 1; XCTAssertEqual(oido.llego(roto), []) }
    func testBasuraYLuegoUnoBueno() { XCTAssertEqual(oido.llego([1, 2, 0x9F, 9] + m.bytes), [m]) }
}
