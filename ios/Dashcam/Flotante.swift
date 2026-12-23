import AVFoundation
import AVKit
import SwiftUI

/// Ventanita flotante con la cámara, para verla encima de Waze u otra app.
@MainActor
final class Flotante: NSObject, ObservableObject {
    @Published private(set) var activa = false
    let capa = AVSampleBufferDisplayLayer()
    /// Se llama si la ventanita se cierra con la app en segundo plano.
    var alCerrar: () -> Void = {}
    private var control: AVPictureInPictureController?
    private var alEmpezar: (() -> Void)?

    func preparar() {
        guard control == nil, AVPictureInPictureController.isPictureInPictureSupported() else { return }
        // Mezclado: no le baja ni le quita el sonido a Waze o Spotify.
        try? AVAudioSession.sharedInstance().setCategory(.playback, mode: .moviePlayback, options: .mixWithOthers)
        try? AVAudioSession.sharedInstance().setActive(true)
        capa.videoGravity = .resizeAspect
        // Con el reloj corriendo, el sistema sabe que hay video y esconde solo los controles.
        var reloj: CMTimebase?
        CMTimebaseCreateWithSourceClock(allocator: nil, sourceClock: CMClockGetHostTimeClock(), timebaseOut: &reloj)
        if let reloj {
            CMTimebaseSetTime(reloj, time: CMClockGetTime(CMClockGetHostTimeClock())); CMTimebaseSetRate(reloj, rate: 1)
            capa.controlTimebase = reloj
        }
        let c = AVPictureInPictureController(contentSource: .init(sampleBufferDisplayLayer: capa, playbackDelegate: self))
        c.delegate = self
        c.requiresLinearPlayback = true
        c.canStartPictureInPictureAutomaticallyFromInline = true
        control = c
    }

    /// Abre la ventanita y luego hace lo que sigue. Si no se puede abrir, lo hace de todos modos.
    func abrir(_ despues: @escaping () -> Void) {
        guard let control, control.isPictureInPicturePossible, !activa else { return despues() }
        alEmpezar = despues
        control.startPictureInPicture()
        DispatchQueue.main.asyncAfter(deadline: .now() + 2) { [weak self] in self?.seguir() }
    }
    private func seguir() { let f = alEmpezar; alEmpezar = nil; f?() }

    func mostrar(_ imagen: UIImage) {
        guard let m = Self.muestra(imagen) else { return }
        let r = capa.sampleBufferRenderer
        if r.status == .failed || r.requiresFlushToResumeDecoding { r.flush() }
        r.enqueue(m)
    }

    /// Nunca se deja congelada la última imagen: podría parecer que sigue en vivo.
    func sinSenal() {
        let t = CGSize(width: 640, height: 360), f = UIGraphicsImageRendererFormat(); f.scale = 1
        mostrar(UIGraphicsImageRenderer(size: t, format: f).image { c in
            UIColor.black.setFill(); c.fill(CGRect(origin: .zero, size: t))
            let s = NSAttributedString(string: "Sin señal de la cámara", attributes: [.font: UIFont.boldSystemFont(ofSize: 44), .foregroundColor: UIColor.white])
            s.draw(at: CGPoint(x: (t.width - s.size().width) / 2, y: (t.height - s.size().height) / 2))
        })
    }

    private static func muestra(_ i: UIImage) -> CMSampleBuffer? {
        guard let g = i.cgImage else { return nil }
        let w = 640, h = max(2, 640 * g.height / g.width / 2 * 2)
        var p: CVPixelBuffer?
        CVPixelBufferCreate(nil, w, h, kCVPixelFormatType_32BGRA, [kCVPixelBufferIOSurfacePropertiesKey: [:], kCVPixelBufferCGBitmapContextCompatibilityKey: true] as CFDictionary, &p)
        guard let p else { return nil }
        CVPixelBufferLockBaseAddress(p, [])
        CGContext(data: CVPixelBufferGetBaseAddress(p), width: w, height: h, bitsPerComponent: 8, bytesPerRow: CVPixelBufferGetBytesPerRow(p),
                  space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: CGImageAlphaInfo.premultipliedFirst.rawValue | CGBitmapInfo.byteOrder32Little.rawValue)?
            .draw(g, in: CGRect(x: 0, y: 0, width: w, height: h))
        CVPixelBufferUnlockBaseAddress(p, [])
        guard let d = try? CMVideoFormatDescription(imageBuffer: p),
              let m = try? CMSampleBuffer(imageBuffer: p, formatDescription: d, sampleTiming: CMSampleTimingInfo(duration: .invalid, presentationTimeStamp: CMClockGetTime(CMClockGetHostTimeClock()), decodeTimeStamp: .invalid)) else { return nil }
        if let a = CMSampleBufferGetSampleAttachmentsArray(m, createIfNecessary: true) as? [NSMutableDictionary] {
            a.first?[kCMSampleAttachmentKey_DisplayImmediately as NSString] = true
        }
        return m
    }
}

extension Flotante: AVPictureInPictureControllerDelegate, AVPictureInPictureSampleBufferPlaybackDelegate {
    nonisolated func pictureInPictureControllerDidStartPictureInPicture(_ c: AVPictureInPictureController) {
        Task { @MainActor in self.activa = true; self.seguir() }
    }
    nonisolated func pictureInPictureControllerDidStopPictureInPicture(_ c: AVPictureInPictureController) {
        Task { @MainActor in self.activa = false; self.alCerrar() }
    }
    nonisolated func pictureInPictureController(_ c: AVPictureInPictureController, failedToStartPictureInPictureWithError e: Error) {
        Task { @MainActor in self.activa = false; self.seguir() }
    }
    nonisolated func pictureInPictureController(_ c: AVPictureInPictureController, restoreUserInterfaceForPictureInPictureStopWithCompletionHandler f: @escaping (Bool) -> Void) { f(true) }
    nonisolated func pictureInPictureController(_ c: AVPictureInPictureController, setPlaying p: Bool) {}
    nonisolated func pictureInPictureControllerTimeRangeForPlayback(_ c: AVPictureInPictureController) -> CMTimeRange { CMTimeRange(start: .negativeInfinity, duration: .positiveInfinity) }
    nonisolated func pictureInPictureControllerIsPlaybackPaused(_ c: AVPictureInPictureController) -> Bool { false }
    nonisolated func pictureInPictureController(_ c: AVPictureInPictureController, didTransitionToRenderSize s: CMVideoDimensions) {}
    nonisolated func pictureInPictureController(_ c: AVPictureInPictureController, skipByInterval i: CMTime, completion f: @escaping () -> Void) { f() }
}

/// Aloja la capa que usa la ventanita, detrás de la imagen de la app.
struct CapaVideo: UIViewRepresentable {
    let capa: AVSampleBufferDisplayLayer
    final class Vista: UIView {
        var capa: CALayer?
        override func layoutSubviews() { super.layoutSubviews(); CATransaction.begin(); CATransaction.setDisableActions(true); capa?.frame = bounds; CATransaction.commit() }
    }
    func makeUIView(context: Context) -> Vista { let v = Vista(); v.capa = capa; v.layer.addSublayer(capa); return v }
    func updateUIView(_ v: Vista, context: Context) {}
}
