import AVFoundation
import ImageIO

/// Convierte el AVI de la cámara (JPEG + audio PCM) a MP4, que el iPhone sí reproduce y comparte.
enum Convertidor {
    struct Falla: Error {}
    struct Partes { var fps = 30.0, hz = 16000.0, cuadros = [(n: Int, desde: Int, largo: Int)](), audio = [(desde: Int, largo: Int)]() }

    /// Lee la estructura. La cámara no guarda los cuadros repetidos: su índice (ix00) dice cuánto dura cada uno.
    static func partes(_ d: Data) throws -> Partes {
        func u16(_ o: Int) -> Int { Int(d[o]) | Int(d[o + 1]) << 8 }
        func u32(_ o: Int) -> Int { u16(o) | u16(o + 2) << 16 }
        func id(_ o: Int) -> String { String(decoding: d[o..<(o + 4)], as: UTF8.self) }
        guard d.count > 64, id(0) == "RIFF", id(8) == "AVI " else { throw Falla() }
        var p = Partes(), sueltos = [(Int, Int)](), indice = [(Int, Int)](), video = false
        func recorrer(_ inicio: Int, _ fin: Int) {
            var o = inicio
            while o + 8 <= fin {
                let i = id(o), n = u32(o + 4), c = o + 8
                if i == "LIST" || i == "RIFF" { recorrer(c + 4, min(c + n, fin)) }
                else if c + n <= d.count {
                    switch i {
                    case "strh" where n >= 32:
                        video = id(c) == "vids"
                        if video, u32(c + 20) > 0 { p.fps = Double(u32(c + 24)) / Double(u32(c + 20)) }
                    case "strf" where !video && n >= 16: p.hz = Double(u32(c + 4))
                    case "00dc" where n > 0: sueltos.append((c, n))
                    case "01wb" where n > 0: p.audio.append((c, n))
                    case "ix00" where n >= 24:
                        let base = u32(c + 12)   // los archivos de la cámara no llegan a 4 GB
                        for k in 0..<min(u32(c + 4), (n - 24) / 8) {
                            let l = u32(c + 28 + k * 8) & 0x7fff_ffff, desde = base + u32(c + 24 + k * 8)
                            if l > 0, desde + l <= d.count { indice.append((desde, l)) }
                        }
                    default: break
                    }
                }
                o = c + n + (n & 1)
            }
        }
        recorrer(0, d.count)
        if indice.count >= sueltos.count {
            for (n, x) in indice.enumerated() where n == 0 || x.0 != indice[n - 1].0 { p.cuadros.append((n, x.0, x.1)) }
        } else {   // sin índice (archivo cortado): se reparten en lo que dura el audio
            let seg = Double(p.audio.reduce(0) { $0 + $1.largo }) / 2 / p.hz
            let paso = seg > 0 && !sueltos.isEmpty ? max(1, seg * p.fps / Double(sueltos.count)) : 1
            p.cuadros = sueltos.enumerated().map { (Int(Double($0.offset) * paso), $0.element.0, $0.element.1) }
        }
        guard !p.cuadros.isEmpty, p.fps > 0, p.hz > 0 else { throw Falla() }
        return p
    }

    static func convertir(_ origen: URL, a destino: URL, avance: @escaping (Double) -> Void) throws {
        let d = try Data(contentsOf: origen, options: .alwaysMapped), p = try partes(d)
        func imagen(_ c: (n: Int, desde: Int, largo: Int)) -> CGImage? {
            CGImageSourceCreateWithData(d.subdata(in: c.desde..<(c.desde + c.largo)) as CFData, nil).flatMap { CGImageSourceCreateImageAtIndex($0, 0, nil) }
        }
        guard let primera = p.cuadros.lazy.compactMap(imagen).first else { throw Falla() }
        let w = primera.width & ~1, h = primera.height & ~1
        try? FileManager.default.removeItem(at: destino)
        let escritor = try AVAssetWriter(outputURL: destino, fileType: .mp4)
        let video = AVAssetWriterInput(mediaType: .video, outputSettings: [
            AVVideoCodecKey: AVVideoCodecType.h264, AVVideoWidthKey: w, AVVideoHeightKey: h,
            AVVideoCompressionPropertiesKey: [AVVideoAverageBitRateKey: w > 1000 ? 8_000_000 : 2_500_000]])
        let pila = AVAssetWriterInputPixelBufferAdaptor(assetWriterInput: video, sourcePixelBufferAttributes: [
            kCVPixelBufferPixelFormatTypeKey as String: kCVPixelFormatType_32BGRA, kCVPixelBufferWidthKey as String: w, kCVPixelBufferHeightKey as String: h])
        escritor.add(video)
        var formato: CMAudioFormatDescription?, sonido: AVAssetWriterInput?
        if !p.audio.isEmpty {
            var a = AudioStreamBasicDescription(mSampleRate: p.hz, mFormatID: kAudioFormatLinearPCM, mFormatFlags: kAudioFormatFlagIsSignedInteger | kAudioFormatFlagIsPacked,
                                                mBytesPerPacket: 2, mFramesPerPacket: 1, mBytesPerFrame: 2, mChannelsPerFrame: 1, mBitsPerChannel: 16, mReserved: 0)
            CMAudioFormatDescriptionCreate(allocator: nil, asbd: &a, layoutSize: 0, layout: nil, magicCookieSize: 0, magicCookie: nil, extensions: nil, formatDescriptionOut: &formato)
            let e = AVAssetWriterInput(mediaType: .audio, outputSettings: [AVFormatIDKey: kAudioFormatMPEG4AAC, AVSampleRateKey: p.hz, AVNumberOfChannelsKey: 1, AVEncoderBitRateKey: 32000])
            escritor.add(e); sonido = e
        }
        guard escritor.startWriting() else { throw escritor.error ?? Falla() }
        escritor.startSession(atSourceTime: .zero)
        var k = 0, muestras = 0, i = 0
        func audio(_ sonido: AVAssetWriterInput) throws {
            let x = p.audio[k], n = x.largo / 2; k += 1
            guard n > 0, let formato else { return }
            var bloque: CMBlockBuffer?, m: CMSampleBuffer?
            CMBlockBufferCreateWithMemoryBlock(allocator: nil, memoryBlock: nil, blockLength: n * 2, blockAllocator: nil, customBlockSource: nil, offsetToData: 0, dataLength: n * 2, flags: kCMBlockBufferAssureMemoryNowFlag, blockBufferOut: &bloque)
            guard let bloque else { throw Falla() }
            _ = d.subdata(in: x.desde..<(x.desde + n * 2)).withUnsafeBytes { CMBlockBufferReplaceDataBytes(with: $0.baseAddress!, blockBuffer: bloque, offsetIntoDestination: 0, dataLength: n * 2) }
            CMAudioSampleBufferCreateReadyWithPacketDescriptions(allocator: nil, dataBuffer: bloque, formatDescription: formato, sampleCount: n,
                presentationTimeStamp: CMTime(value: CMTimeValue(muestras), timescale: CMTimeScale(p.hz)), packetDescriptions: nil, sampleBufferOut: &m)
            guard let m, sonido.append(m) else { throw escritor.error ?? Falla() }
            muestras += n
        }
        func cuadro() throws {
            let c = p.cuadros[i]; i += 1
            guard let g = imagen(c), let grupo = pila.pixelBufferPool else { return }   // un cuadro dañado se salta
            var b: CVPixelBuffer?; CVPixelBufferPoolCreatePixelBuffer(nil, grupo, &b)
            guard let b else { throw Falla() }
            CVPixelBufferLockBaseAddress(b, [])
            CGContext(data: CVPixelBufferGetBaseAddress(b), width: w, height: h, bitsPerComponent: 8, bytesPerRow: CVPixelBufferGetBytesPerRow(b), space: CGColorSpaceCreateDeviceRGB(),
                      bitmapInfo: CGImageAlphaInfo.noneSkipFirst.rawValue | CGBitmapInfo.byteOrder32Little.rawValue)?.draw(g, in: CGRect(x: 0, y: 0, width: w, height: h))
            CVPixelBufferUnlockBaseAddress(b, [])
            guard pila.append(b, withPresentationTime: CMTime(seconds: Double(c.n) / p.fps, preferredTimescale: 600)) else { throw escritor.error ?? Falla() }
        }
        // Cada pista pide datos a su ritmo: se alimenta la que esté lista, o las dos se quedan esperando.
        var movio = Date(), finVideo = false, finAudio = sonido == nil
        while !finVideo || !finAudio {
            var algo = false
            if !finVideo, video.isReadyForMoreMediaData {
                algo = true
                if i < p.cuadros.count { try autoreleasepool { try cuadro() } } else { video.markAsFinished(); finVideo = true }
                if i % 20 == 0 { avance(Double(i) / Double(p.cuadros.count)) }
            }
            if !finAudio, let sonido, sonido.isReadyForMoreMediaData {
                algo = true
                if k < p.audio.count { try audio(sonido) } else { sonido.markAsFinished(); finAudio = true }
            }
            if algo { movio = Date(); continue }
            guard escritor.status == .writing, Date().timeIntervalSince(movio) < 20 else { throw escritor.error ?? Falla() }
            usleep(2000)
        }
        let fin = DispatchSemaphore(value: 0)
        escritor.finishWriting { fin.signal() }
        fin.wait()
        guard escritor.status == .completed else { throw escritor.error ?? Falla() }
    }
}
