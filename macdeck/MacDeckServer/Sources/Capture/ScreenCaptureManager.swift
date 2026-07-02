import Foundation
import ScreenCaptureKit
import CoreMedia
import CoreVideo

protocol ScreenCaptureManagerDelegate: AnyObject {
    /// A complete video frame from the display, ready to encode.
    func captureManager(_ manager: ScreenCaptureManager, didCaptureVideo pixelBuffer: CVPixelBuffer, presentationTime: CMTime)
    /// System audio (Float32 PCM inside the sample buffer).
    func captureManager(_ manager: ScreenCaptureManager, didCaptureAudio sampleBuffer: CMSampleBuffer)
    func captureManager(_ manager: ScreenCaptureManager, didStopWithError error: Error)
}

/// Wraps ScreenCaptureKit: captures the main display (with cursor) and
/// system audio. Video is delivered as NV12 pixel buffers scaled so the
/// long edge is at most 2560 px, which keeps encode cost sane on Retina.
final class ScreenCaptureManager: NSObject, SCStreamOutput, SCStreamDelegate {
    weak var delegate: ScreenCaptureManagerDelegate?

    private var stream: SCStream?
    private let videoQueue = DispatchQueue(label: "macdeck.capture.video")
    private let audioQueue = DispatchQueue(label: "macdeck.capture.audio")
    private let stateLock = NSLock()
    /// Set by stop(); consulted in the async start path so a session torn
    /// down mid-startup can never leave an orphaned capture running.
    private var stopped = false

    private(set) var captureWidth = 0
    private(set) var captureHeight = 0

    static let maxLongEdge = 2560
    static let audioSampleRate = 48_000
    static let audioChannels = 2

    /// Fetches shareable content and starts the stream. Completion is
    /// called on an arbitrary queue with nil on success.
    func start(completion: @escaping (Error?) -> Void) {
        SCShareableContent.getExcludingDesktopWindows(false, onScreenWindowsOnly: false) { [weak self] content, error in
            guard let self = self else { return }
            if let error = error {
                completion(error)
                return
            }
            guard let display = content?.displays.first else {
                completion(NSError(domain: "MacDeck", code: 1,
                                   userInfo: [NSLocalizedDescriptionKey: "No display found"]))
                return
            }
            self.startStream(display: display, completion: completion)
        }
    }

    private func startStream(display: SCDisplay, completion: @escaping (Error?) -> Void) {
        stateLock.lock()
        let alreadyStopped = stopped
        stateLock.unlock()
        if alreadyStopped {
            completion(NSError(domain: "MacDeck", code: 2,
                               userInfo: [NSLocalizedDescriptionKey: "Capture stopped before start"]))
            return
        }
        // display.width/height are in points; capture at 2x, capped.
        var pixelWidth = display.width * 2
        var pixelHeight = display.height * 2
        let longEdge = max(pixelWidth, pixelHeight)
        if longEdge > ScreenCaptureManager.maxLongEdge {
            let scale = Double(ScreenCaptureManager.maxLongEdge) / Double(longEdge)
            pixelWidth = Int(Double(pixelWidth) * scale)
            pixelHeight = Int(Double(pixelHeight) * scale)
        }
        // H.264 wants even dimensions.
        pixelWidth -= pixelWidth % 2
        pixelHeight -= pixelHeight % 2
        captureWidth = pixelWidth
        captureHeight = pixelHeight

        let configuration = SCStreamConfiguration()
        configuration.width = pixelWidth
        configuration.height = pixelHeight
        configuration.minimumFrameInterval = CMTime(value: 1, timescale: 60)
        configuration.pixelFormat = kCVPixelFormatType_420YpCbCr8BiPlanarVideoRange
        configuration.queueDepth = 5
        configuration.showsCursor = true
        configuration.capturesAudio = true
        configuration.sampleRate = ScreenCaptureManager.audioSampleRate
        configuration.channelCount = ScreenCaptureManager.audioChannels

        let filter = SCContentFilter(display: display, excludingWindows: [])
        let stream = SCStream(filter: filter, configuration: configuration, delegate: self)
        stateLock.lock()
        self.stream = stream
        stateLock.unlock()

        do {
            try stream.addStreamOutput(self, type: .screen, sampleHandlerQueue: videoQueue)
            try stream.addStreamOutput(self, type: .audio, sampleHandlerQueue: audioQueue)
        } catch {
            stateLock.lock()
            self.stream = nil
            stateLock.unlock()
            completion(error)
            return
        }

        stream.startCapture { [weak self] error in
            if error == nil, let self = self {
                self.stateLock.lock()
                let raced = self.stopped
                self.stateLock.unlock()
                if raced {
                    stream.stopCapture { _ in }
                }
            }
            completion(error)
        }
    }

    func stop() {
        stateLock.lock()
        stopped = true
        let runningStream = stream
        stream = nil
        stateLock.unlock()
        runningStream?.stopCapture { _ in }
    }

    // MARK: - SCStreamOutput

    func stream(_ stream: SCStream, didOutputSampleBuffer sampleBuffer: CMSampleBuffer, of type: SCStreamOutputType) {
        guard CMSampleBufferIsValid(sampleBuffer) else { return }
        switch type {
        case .screen:
            handleVideo(sampleBuffer)
        case .audio:
            delegate?.captureManager(self, didCaptureAudio: sampleBuffer)
        default:
            break
        }
    }

    private func handleVideo(_ sampleBuffer: CMSampleBuffer) {
        // SCK delivers idle/blank status frames; only forward complete ones.
        guard let attachmentsArray = CMSampleBufferGetSampleAttachmentsArray(sampleBuffer, createIfNecessary: false) as? [[SCStreamFrameInfo: Any]],
              let attachments = attachmentsArray.first,
              let statusRaw = attachments[.status] as? Int,
              let status = SCFrameStatus(rawValue: statusRaw),
              status == .complete else {
            return
        }
        guard let pixelBuffer = CMSampleBufferGetImageBuffer(sampleBuffer) else { return }
        let pts = CMSampleBufferGetPresentationTimeStamp(sampleBuffer)
        delegate?.captureManager(self, didCaptureVideo: pixelBuffer, presentationTime: pts)
    }

    // MARK: - SCStreamDelegate

    func stream(_ stream: SCStream, didStopWithError error: Error) {
        delegate?.captureManager(self, didStopWithError: error)
    }
}
