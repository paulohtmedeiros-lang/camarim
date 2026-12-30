import AVFoundation
import Combine

// Recording Engine: grava com AVAssetWriter.
// - O arquivo é escrito em fragmentos de 1 s: se o app fechar ou travar no meio,
//   o que já foi gravado continua legível e é recuperado ao abrir de novo.
// - Pausar não cria buffers falsos: os quadros da pausa são descartados e o tempo
//   do resto é deslocado, então o clipe fica contínuo.
// - Quadros perdidos são contados e informados no fim.

struct RecordConfig {
    let url: URL
    let codec: CodecChoice
    let bitrate: Int
    let fps: Int
    let audioSettings: [String: Any]?
    let audioBitrate: Int
}

struct RecordResult {
    let duration: Double
    let frames: Int
    let dropped: Int
    let width: Int
    let height: Int
    let error: String?
}

final class Recorder: NSObject, ObservableObject, CaptureSink {
    enum State: Equatable { case idle, starting, recording, paused, finishing }

    @Published private(set) var state: State = .idle
    @Published private(set) var elapsed: Double = 0
    @Published private(set) var droppedLive = 0

    private let queue: DispatchQueue
    private var cfg: RecordConfig?
    private var writer: AVAssetWriter?
    private var vInput: AVAssetWriterInput?
    private var aInput: AVAssetWriterInput?
    private var adaptor: AVAssetWriterInputPixelBufferAdaptor?
    private var started = false
    private var paused = false
    private var needsOffset = false
    private var startPTS = CMTime.invalid
    private var offset = CMTime.zero
    private var lastVideoPTS = CMTime.invalid
    private var lastAudioOut = CMTime.invalid
    private var frames = 0
    private var dropped = 0
    private var size = (w: 0, h: 0)
    private var lastPublish = CMTime.zero
    private var finishHandler: ((RecordResult) -> Void)?

    init(queue: DispatchQueue) {
        self.queue = queue
    }

    func start(_ config: RecordConfig, onFinish: @escaping (RecordResult) -> Void) {
        state = .starting
        elapsed = 0
        droppedLive = 0
        queue.async {
            self.reset()
            self.cfg = config
            self.finishHandler = onFinish
        }
    }

    func pause() {
        queue.async {
            guard self.started, !self.paused else { return }
            self.paused = true
            DispatchQueue.main.async { self.state = .paused }
        }
    }

    func resume() {
        queue.async {
            guard self.paused else { return }
            self.paused = false
            self.needsOffset = true
            DispatchQueue.main.async { self.state = .recording }
        }
    }

    func stop() {
        DispatchQueue.main.async { if self.state != .idle { self.state = .finishing } }
        queue.async { self.finish(error: nil) }
    }

    private func reset() {
        writer = nil; vInput = nil; aInput = nil; adaptor = nil
        started = false; paused = false; needsOffset = false
        startPTS = .invalid; offset = .zero; lastVideoPTS = .invalid; lastAudioOut = .invalid
        frames = 0; dropped = 0; lastPublish = .zero
    }

    // MARK: vídeo

    func captureVideo(_ pb: CVPixelBuffer, pts: CMTime) {
        guard cfg != nil else { return }
        if !started { begin(pb, pts); return }
        guard let writer, writer.status == .writing, let vInput, let adaptor else {
            if let w = self.writer, w.status == .failed { finish(error: w.error?.localizedDescription ?? "O gravador falhou.") }
            return
        }
        if paused { return }
        if needsOffset {
            if lastVideoPTS.isValid, let fps = cfg?.fps {
                let frame = CMTime(value: 1, timescale: CMTimeScale(fps))
                offset = offset + (pts - lastVideoPTS - frame)
            }
            needsOffset = false
        }
        let outTime = pts - offset
        if vInput.isReadyForMoreMediaData {
            if adaptor.append(pb, withPresentationTime: outTime) {
                frames += 1
            } else {
                dropped += 1
            }
        } else {
            dropped += 1
        }
        lastVideoPTS = pts
        let e = (outTime - startPTS).seconds
        if (outTime - lastPublish).seconds > 0.08 {
            lastPublish = outTime
            let d = dropped
            DispatchQueue.main.async { self.elapsed = e; self.droppedLive = d }
        }
    }

    func droppedVideoFrame() {
        if started && !paused { dropped += 1 }
    }

    private func begin(_ pb: CVPixelBuffer, _ pts: CMTime) {
        guard let cfg else { return }
        let w = CVPixelBufferGetWidth(pb)
        let h = CVPixelBufferGetHeight(pb)
        size = (w, h)
        do {
            try? FileManager.default.removeItem(at: cfg.url)
            let writer = try AVAssetWriter(outputURL: cfg.url, fileType: .mov)
            writer.movieFragmentInterval = CMTime(seconds: 1, preferredTimescale: 600)
            writer.shouldOptimizeForNetworkUse = false

            var compression: [String: Any] = [
                AVVideoAverageBitRateKey: cfg.bitrate,
                AVVideoExpectedSourceFrameRateKey: cfg.fps,
                AVVideoMaxKeyFrameIntervalKey: cfg.fps,
            ]
            if cfg.codec == .h264 { compression[AVVideoProfileLevelKey] = AVVideoProfileLevelH264HighAutoLevel }
            let videoSettings: [String: Any] = [
                AVVideoCodecKey: cfg.codec == .hevc ? AVVideoCodecType.hevc : AVVideoCodecType.h264,
                AVVideoWidthKey: w,
                AVVideoHeightKey: h,
                AVVideoCompressionPropertiesKey: compression,
                AVVideoColorPropertiesKey: [
                    AVVideoColorPrimariesKey: AVVideoColorPrimaries_ITU_R_709_2,
                    AVVideoTransferFunctionKey: AVVideoTransferFunction_ITU_R_709_2,
                    AVVideoYCbCrMatrixKey: AVVideoYCbCrMatrix_ITU_R_709_2,
                ],
            ]
            guard writer.canApply(outputSettings: videoSettings, forMediaType: .video) else {
                finish(error: "O codificador não aceitou \(cfg.codec.label) em \(w)×\(h).")
                return
            }
            let vIn = AVAssetWriterInput(mediaType: .video, outputSettings: videoSettings)
            vIn.expectsMediaDataInRealTime = true
            let ad = AVAssetWriterInputPixelBufferAdaptor(assetWriterInput: vIn, sourcePixelBufferAttributes: [
                kCVPixelBufferPixelFormatTypeKey as String: kCVPixelFormatType_32BGRA,
                kCVPixelBufferWidthKey as String: w,
                kCVPixelBufferHeightKey as String: h,
            ])
            guard writer.canAdd(vIn) else { finish(error: "Não foi possível preparar o vídeo."); return }
            writer.add(vIn)

            if var a = cfg.audioSettings {
                a[AVEncoderBitRateKey] = cfg.audioBitrate
                var aIn: AVAssetWriterInput?
                if writer.canApply(outputSettings: a, forMediaType: .audio) {
                    aIn = AVAssetWriterInput(mediaType: .audio, outputSettings: a)
                } else if let base = cfg.audioSettings, writer.canApply(outputSettings: base, forMediaType: .audio) {
                    aIn = AVAssetWriterInput(mediaType: .audio, outputSettings: base)
                }
                if let aIn {
                    aIn.expectsMediaDataInRealTime = true
                    if writer.canAdd(aIn) { writer.add(aIn); self.aInput = aIn }
                }
            }

            guard writer.startWriting() else {
                finish(error: writer.error?.localizedDescription ?? "O gravador não iniciou.")
                return
            }
            writer.startSession(atSourceTime: pts)
            self.writer = writer
            self.vInput = vIn
            self.adaptor = ad
            startPTS = pts
            started = true
            DispatchQueue.main.async { self.state = .recording }
            captureVideo(pb, pts: pts)
        } catch {
            finish(error: error.localizedDescription)
        }
    }

    // MARK: áudio

    func captureAudio(_ sb: CMSampleBuffer) {
        guard started, !paused, !needsOffset, let writer, writer.status == .writing, let aInput else { return }
        let pts = CMSampleBufferGetPresentationTimeStamp(sb)
        guard pts >= startPTS else { return }
        let buffer: CMSampleBuffer
        if offset == .zero {
            buffer = sb
        } else {
            guard let shifted = Recorder.retimed(sb, by: offset) else { return }
            buffer = shifted
        }
        let out = CMSampleBufferGetPresentationTimeStamp(buffer)
        if lastAudioOut.isValid && out <= lastAudioOut { return }
        if aInput.isReadyForMoreMediaData {
            if aInput.append(buffer) { lastAudioOut = out }
        }
    }

    private static func retimed(_ sb: CMSampleBuffer, by offset: CMTime) -> CMSampleBuffer? {
        var count: CMItemCount = 0
        CMSampleBufferGetSampleTimingInfoArray(sb, entryCount: 0, arrayToFill: nil, entriesNeededOut: &count)
        guard count > 0 else { return nil }
        var infos = [CMSampleTimingInfo](repeating: CMSampleTimingInfo(), count: count)
        CMSampleBufferGetSampleTimingInfoArray(sb, entryCount: count, arrayToFill: &infos, entriesNeededOut: &count)
        for i in 0..<infos.count {
            infos[i].presentationTimeStamp = infos[i].presentationTimeStamp - offset
            if infos[i].decodeTimeStamp.isValid { infos[i].decodeTimeStamp = infos[i].decodeTimeStamp - offset }
        }
        var out: CMSampleBuffer?
        CMSampleBufferCreateCopyWithNewTiming(allocator: nil, sampleBuffer: sb, sampleTimingEntryCount: infos.count, sampleTimingArray: &infos, sampleBufferOut: &out)
        return out
    }

    // MARK: fim

    private func finish(error: String?) {
        guard let handler = finishHandler else {
            DispatchQueue.main.async { self.state = .idle }
            return
        }
        finishHandler = nil
        let duration = started && lastVideoPTS.isValid ? (lastVideoPTS - offset - startPTS).seconds : 0
        let result = { (err: String?) in
            let r = RecordResult(duration: max(0, duration), frames: self.frames, dropped: self.dropped, width: self.size.w, height: self.size.h, error: err)
            self.cfg = nil
            DispatchQueue.main.async {
                self.state = .idle
                handler(r)
            }
        }
        guard let writer, writer.status == .writing else {
            let e = error ?? self.writer?.error?.localizedDescription ?? (started ? nil : "A gravação não chegou a começar.")
            result(e)
            return
        }
        vInput?.markAsFinished()
        aInput?.markAsFinished()
        writer.finishWriting {
            self.queue.async {
                let e = writer.status == .failed ? (writer.error?.localizedDescription ?? "Falha ao fechar o arquivo.") : error
                result(e)
            }
        }
    }
}
