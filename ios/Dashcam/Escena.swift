import SwiftUI

/// Fondo: la luz de lo que ve la cámara sobre una carretera de noche.
struct Fondo: View {
    let imagen: UIImage?
    let avanza: Bool

    var body: some View {
        ZStack {
            LinearGradient(colors: [Color(red: 20/255, green: 44/255, blue: 58/255), .asfalto], startPoint: .top, endPoint: .center)
            if let luz = imagen?.preparingThumbnail(of: CGSize(width: 16, height: 9)) {
                Image(uiImage: luz).resizable().interpolation(.high).blur(radius: 30).saturation(1.5).opacity(0.5)
                    .mask(LinearGradient(colors: [.black, .clear], startPoint: .top, endPoint: .bottom))
            }
            TimelineView(.animation(minimumInterval: 1 / 30, paused: !avanza)) { t in
                Carretera(avance: avanza ? t.date.timeIntervalSinceReferenceDate.truncatingRemainder(dividingBy: 1.6) / 1.6 : 0)
            }
        }
        .accessibilityHidden(true)
    }
}

private struct Carretera: View {
    let avance: Double
    var body: some View {
        Canvas { c, s in
            let h = s.height * 0.6, x = s.width / 2, base = s.height * 1.04, lado = max(s.width * 0.62, 320)
            func y(_ p: Double) -> CGFloat { h + (base - h) * p * p }          // p: 0 lejos, 1 cerca
            func franja(_ a: CGFloat, _ b: CGFloat, _ p: Double, _ q: Double) -> Path {
                Path { r in
                    let u = y(p), v = y(q), e = (u - h) / (base - h), f = (v - h) / (base - h)
                    r.move(to: .init(x: x + a * e, y: u)); r.addLine(to: .init(x: x + b * e, y: u))
                    r.addLine(to: .init(x: x + b * f, y: v)); r.addLine(to: .init(x: x + a * f, y: v)); r.closeSubpath()
                }
            }
            c.fill(franja(-lado, lado, 0, 1), with: .linearGradient(Gradient(colors: [.black.opacity(0.1), .black.opacity(0.5)]), startPoint: .init(x: x, y: h), endPoint: .init(x: x, y: base)))
            for l in [-1.0, 1.0] { c.fill(franja(lado * l * 0.93, lado * l * 0.96, 0.1, 1), with: .color(.white.opacity(0.3))) }
            for i in 0..<6 {
                let p = (Double(i) + avance) / 6
                c.fill(franja(-lado * 0.022, lado * 0.022, p, min(1, p + 0.07)), with: .color(Color.raya.opacity(0.15 + p * 0.55)))
            }
        }
    }
}

/// Señalamiento de carretera con relieve.
struct Placa: View {
    let radio: CGFloat
    var body: some View {
        RoundedRectangle(cornerRadius: radio, style: .continuous)
            .fill(LinearGradient(colors: [.verdeClaro, .verde], startPoint: .top, endPoint: .bottom))
            .overlay(RoundedRectangle(cornerRadius: radio - 4, style: .continuous).strokeBorder(.white.opacity(0.92), lineWidth: 2).padding(4))
            .overlay(RoundedRectangle(cornerRadius: radio, style: .continuous).strokeBorder(
                LinearGradient(colors: [.white.opacity(0.4), .clear], startPoint: .top, endPoint: .center), lineWidth: 1))
            .shadow(color: .black.opacity(0.5), radius: 10, y: 6)
    }
}

/// Marco del video: canto de vidrio y sombra.
struct Parabrisas: ViewModifier {
    let radio: CGFloat
    func body(content: Content) -> some View {
        content.clipShape(.rect(cornerRadius: radio, style: .continuous))
            .overlay(RoundedRectangle(cornerRadius: radio, style: .continuous).strokeBorder(
                LinearGradient(colors: [.white.opacity(0.55), .white.opacity(0.08), .white.opacity(0.2)], startPoint: .topLeading, endPoint: .bottomTrailing), lineWidth: 1.5))
            .shadow(color: .black.opacity(0.6), radius: 18, y: 10)
    }
}

struct Presion: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label.contentShape(.rect).brightness(configuration.isPressed ? -0.12 : 0).opacity(configuration.isPressed ? 0.9 : 1)
            .animation(.easeOut(duration: 0.12), value: configuration.isPressed)
    }
}

/// Punto rojo que late solo cuando hay video.
struct Senal: View {
    let viva: Bool, quieta: Bool
    var body: some View {
        Image(systemName: viva ? "dot.radiowaves.left.and.right" : "antenna.radiowaves.left.and.right.slash")
            .font(.title2.weight(.bold)).foregroundStyle(viva ? Color.raya : .white.opacity(0.8))
            .symbolEffect(.variableColor.iterative, options: .repeating, isActive: viva && !quieta)
            .accessibilityHidden(true)
    }
}
