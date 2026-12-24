import SwiftUI

/// Fondo: la luz de lo que ve la cámara.
struct Fondo: View {
    let imagen: UIImage?

    var body: some View {
        ZStack {
            LinearGradient(colors: [Color(red: 28/255, green: 44/255, blue: 58/255), .noche], startPoint: .top, endPoint: .center)
            if let luz = imagen?.preparingThumbnail(of: CGSize(width: 16, height: 9)) {
                Image(uiImage: luz).resizable().interpolation(.high).blur(radius: 30).saturation(1.5).opacity(0.5)
                    .mask(LinearGradient(colors: [.black, .clear], startPoint: .top, endPoint: .bottom))
            }
        }
        .accessibilityHidden(true)
    }
}

/// Vidrio del sistema; en versiones sin él, un panel translúcido.
struct Vidrio: ViewModifier {
    let radio: CGFloat
    func body(content: Content) -> some View {
        if #available(iOS 26, *) {
            content.glassEffect(.regular.tint(Color.panel.opacity(0.75)), in: .rect(cornerRadius: radio, style: .continuous))
        } else {
            content.background(Color.panel.opacity(0.85), in: .rect(cornerRadius: radio, style: .continuous))
                .overlay(RoundedRectangle(cornerRadius: radio, style: .continuous).strokeBorder(.white.opacity(0.16)))
        }
    }
}

/// Marco del video: canto de vidrio y sombra.
struct Parabrisas: ViewModifier {
    let radio: CGFloat
    func body(content: Content) -> some View {
        content.clipShape(.rect(cornerRadius: radio, style: .continuous))
            .overlay(RoundedRectangle(cornerRadius: radio, style: .continuous).strokeBorder(
                LinearGradient(colors: [.acento.opacity(0.7), .white.opacity(0.08), .acento.opacity(0.25)], startPoint: .topLeading, endPoint: .bottomTrailing), lineWidth: 1.5))
            .shadow(color: .black.opacity(0.6), radius: 18, y: 10)
    }
}

struct Presion: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label.contentShape(.rect).brightness(configuration.isPressed ? -0.12 : 0).opacity(configuration.isPressed ? 0.9 : 1)
            .animation(.easeOut(duration: 0.12), value: configuration.isPressed)
    }
}
