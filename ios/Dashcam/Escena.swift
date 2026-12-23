import SwiftUI

/// Fondo: la luz de lo que ve la cámara.
struct Fondo: View {
    let imagen: UIImage?

    var body: some View {
        ZStack {
            LinearGradient(colors: [Color(red: 20/255, green: 44/255, blue: 58/255), .asfalto], startPoint: .top, endPoint: .center)
            if let luz = imagen?.preparingThumbnail(of: CGSize(width: 16, height: 9)) {
                Image(uiImage: luz).resizable().interpolation(.high).blur(radius: 30).saturation(1.5).opacity(0.5)
                    .mask(LinearGradient(colors: [.black, .clear], startPoint: .top, endPoint: .bottom))
            }
        }
        .accessibilityHidden(true)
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
