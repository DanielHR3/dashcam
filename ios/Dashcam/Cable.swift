import AVFoundation
import CoreImage
import UIKit

/// La dashcam conectada por USB se presenta como webcam. Solo iPad (y Mac): iOS no abre webcams en iPhone.
final class Cable: NSObject, @unchecked Sendable, AVCaptureVideoDataOutputSampleBufferDelegate {
    var alCuadro: (UIImage) -> Void = { _ in }
    var alSoltar: () -> Void = {}
    private let cola = DispatchQueue(label: "cable")
    private var sesion: AVCaptureSession?
    private var aparato: AVCaptureDevice?
    private var reloj: DispatchSourceTimer?
    private var ultimo = Date()
    private let pintor = CIContext()

    func iniciar() {
        cola.async { [self] in
            guard reloj == nil else { return }
            let r = DispatchSource.makeTimerSource(queue: cola)
            r.schedule(deadline: .now(), repeating: 1)
            r.setEventHandler { [weak self] in self?.revisar() }
            r.resume(); reloj = r
        }
    }
    func detener() { cola.async { [self] in reloj?.cancel(); reloj = nil; soltar() } }

    private func revisar() {
        if let a = aparato {
            if !a.isConnected || Date().timeIntervalSince(ultimo) > 5 { soltar(); alSoltar() }
            return
        }
        guard let a = AVCaptureDevice.DiscoverySession(deviceTypes: [.external], mediaType: .video, position: .unspecified).devices.first else { return }
        switch AVCaptureDevice.authorizationStatus(for: .video) {
        case .authorized: abrir(a)
        case .notDetermined: AVCaptureDevice.requestAccess(for: .video) { _ in }
        default: break
        }
    }

    private func abrir(_ a: AVCaptureDevice) {
        let s = AVCaptureSession(), salida = AVCaptureVideoDataOutput()
        guard let entrada = try? AVCaptureDeviceInput(device: a), s.canAddInput(entrada), s.canAddOutput(salida) else { return }
        s.beginConfiguration()
        s.addInput(entrada); s.addOutput(salida)
        salida.videoSettings = [kCVPixelBufferPixelFormatTypeKey as String: kCVPixelFormatType_32BGRA]
        salida.alwaysDiscardsLateVideoFrames = true
        salida.setSampleBufferDelegate(self, queue: cola)
        #if !targetEnvironment(macCatalyst)
        if s.isMultitaskingCameraAccessSupported { s.isMultitaskingCameraAccessEnabled = true }
        #endif
        s.commitConfiguration()
        ultimo = Date(); aparato = a; sesion = s
        s.startRunning()
    }
    private func soltar() { sesion?.stopRunning(); sesion = nil; aparato = nil }

    func captureOutput(_ o: AVCaptureOutput, didOutput b: CMSampleBuffer, from c: AVCaptureConnection) {
        guard aparato != nil, let p = b.imageBuffer else { return }
        let i = CIImage(cvPixelBuffer: p)
        guard let g = pintor.createCGImage(i, from: i.extent) else { return }
        ultimo = Date(); alCuadro(UIImage(cgImage: g))
    }
}
