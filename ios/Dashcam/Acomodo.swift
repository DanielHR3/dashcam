import CoreGraphics

/// La cámara junta sus imágenes de tres formas: un recuadro arriba a la derecha, dos recuadros
/// arriba (con la trasera del cable AV conectada) o dos mitades.
/// Se reconoce por la línea recta donde se pegan.
enum Acomodo: String {
    case recuadro, tres, mitades

    /// Zonas medidas sobre 640 x 360.
    var lateral: CGRect { self == .mitades ? CGRect(x: 320, y: 0, width: 320, height: 360) : CGRect(x: 384, y: 0, width: 256, height: 156) }
    var trasera: CGRect? { self == .tres ? CGRect(x: 128, y: 0, width: 256, height: 156) : nil }

    /// nil si no se distingue (por ejemplo, de noche con todo negro): entonces se conserva el anterior.
    static func detectar(_ imagen: CGImage) -> Acomodo? {
        let w = 640, h = 360
        var g = [UInt8](repeating: 0, count: w * h)
        let listo = g.withUnsafeMutableBytes { b -> Bool in
            guard let c = CGContext(data: b.baseAddress, width: w, height: h, bitsPerComponent: 8, bytesPerRow: w, space: CGColorSpaceCreateDeviceGray(), bitmapInfo: 0) else { return false }
            c.draw(imagen, in: CGRect(x: 0, y: 0, width: w, height: h)); return true
        }
        guard listo else { return nil }
        func salto(_ x: Int, _ filas: Range<Int>) -> Double {
            Double(filas.reduce(0) { $0 + abs(Int(g[$1 * w + x]) - Int(g[$1 * w + x - 1])) }) / Double(filas.count)
        }
        func linea(_ x: Int, _ filas: Range<Int>) -> Double { salto(x, filas) - max(salto(x - 8, filas), salto(x + 8, filas)) }
        let mitad = linea(320, 170..<350), caja = linea(384, 4..<150)
        if mitad > 6, mitad > caja { return .mitades }
        guard caja > 6, mitad < 4 else { return nil }
        // El recuadro de la trasera se reconoce por su orilla izquierda y la de abajo.
        func piso(_ y: Int) -> Double { Double((136..<376).reduce(0) { $0 + abs(Int(g[y * w + $1]) - Int(g[(y - 1) * w + $1])) }) / 240 }
        let orilla = linea(128, 4..<150), abajo = max(piso(156), piso(157)) - max(piso(148), piso(165))
        if orilla > 6, abajo > 3 { return .tres }
        return orilla < 3 && abajo < 3 ? .recuadro : nil
    }
}
