import Foundation
import CoreMedia
import CoreVideo
import VideoToolbox

protocol VideoEncoderDelegate: AnyObject {
    /// Called when SPS/PPS become available or change (keyframes only).
    func videoEncoder(_ encoder: VideoEncoder, didProduceParameterSets sps: Data, pps: Data, width: Int, height: Int)
    /// AVCC-format sample data (4-byte length-prefixed NALUs), ready for the wire.
    func videoEncoder(_ encoder: VideoEncoder, didEncodeFrame data: Data, ptsMicros: UInt64, isKeyframe: Bool)
}

/// Low-latency H.264 hardware encoder. Output stays in AVCC format
/// end-to-end (VideoToolbox emits AVCC; AVSampleBufferDisplayLayer on the
/// phone consumes AVCC), so no bitstream conversion happens anywhere.
final class VideoEncoder {
    weak var delegate: VideoEncoderDelegate?

    private var session: VTCompressionSession?
    private let width: Int
    private let height: Int
    private var bitrate: Int
    private var lastSPS: Data?
    private var lastPPS: Data?
    private var forceKeyframe = true

    init(width: Int, height: Int, bitrate: Int = 15_000_000) {
        self.width = width
        self.height = height
        self.bitrate = bitrate
    }

    deinit {
        invalidate()
    }

    func prepare() -> Bool {
        var newSession: VTCompressionSession?
        let status = VTCompressionSessionCreate(
            allocator: kCFAllocatorDefault,
            width: Int32(width),
            height: Int32(height),
            codecType: kCMVideoCodecType_H264,
            encoderSpecification: nil,
            imageBufferAttributes: nil,
            compressedDataAllocator: nil,
            outputCallback: videoEncoderOutputCallback,
            refcon: UnsafeMutableRawPointer(Unmanaged.passUnretained(self).toOpaque()),
            compressionSessionOut: &newSession
        )
        guard status == noErr, let session = newSession else {
            NSLog("MacDeck: VTCompressionSessionCreate failed: \(status)")
            return false
        }

        VTSessionSetProperty(session, key: kVTCompressionPropertyKey_RealTime, value: kCFBooleanTrue)
        VTSessionSetProperty(session, key: kVTCompressionPropertyKey_ProfileLevel, value: kVTProfileLevel_H264_High_AutoLevel)
        // No B-frames: decode order == display order, minimal latency.
        VTSessionSetProperty(session, key: kVTCompressionPropertyKey_AllowFrameReordering, value: kCFBooleanFalse)
        VTSessionSetProperty(session, key: kVTCompressionPropertyKey_AllowTemporalCompression, value: kCFBooleanTrue)
        VTSessionSetProperty(session, key: kVTCompressionPropertyKey_MaxKeyFrameInterval, value: NSNumber(value: 120))
        VTSessionSetProperty(session, key: kVTCompressionPropertyKey_MaxKeyFrameIntervalDuration, value: NSNumber(value: 2.0))
        VTSessionSetProperty(session, key: kVTCompressionPropertyKey_AverageBitRate, value: NSNumber(value: bitrate))
        // Hard cap: bitrate * 1.25 bytes over any 1-second window.
        let limits: [NSNumber] = [NSNumber(value: bitrate / 8 + bitrate / 32), NSNumber(value: 1.0)]
        VTSessionSetProperty(session, key: kVTCompressionPropertyKey_DataRateLimits, value: limits as CFArray)
        VTSessionSetProperty(session, key: kVTCompressionPropertyKey_ExpectedFrameRate, value: NSNumber(value: 60))

        VTCompressionSessionPrepareToEncodeFrames(session)
        self.session = session
        forceKeyframe = true
        return true
    }

    func invalidate() {
        if let session = session {
            VTCompressionSessionCompleteFrames(session, untilPresentationTimeStamp: .invalid)
            VTCompressionSessionInvalidate(session)
        }
        session = nil
        lastSPS = nil
        lastPPS = nil
    }

    /// Request that the next encoded frame be an IDR keyframe (stream start,
    /// after backpressure drops, or when the client reports decode failure).
    func requestKeyframe() {
        forceKeyframe = true
    }

    func encode(pixelBuffer: CVPixelBuffer, presentationTime: CMTime) {
        guard let session = session else { return }
        var frameProperties: CFDictionary?
        if forceKeyframe {
            forceKeyframe = false
            frameProperties = [kVTEncodeFrameOptionKey_ForceKeyFrame: kCFBooleanTrue!] as CFDictionary
        }
        let status = VTCompressionSessionEncodeFrame(
            session,
            imageBuffer: pixelBuffer,
            presentationTimeStamp: presentationTime,
            duration: .invalid,
            frameProperties: frameProperties,
            sourceFrameRefcon: nil,
            infoFlagsOut: nil
        )
        if status != noErr {
            NSLog("MacDeck: encode frame failed: \(status)")
        }
    }

    // Called from the VideoToolbox output callback.
    fileprivate func handleEncodedFrame(status: OSStatus, sampleBuffer: CMSampleBuffer?) {
        guard status == noErr, let sampleBuffer = sampleBuffer,
              CMSampleBufferDataIsReady(sampleBuffer) else {
            if status != noErr {
                NSLog("MacDeck: encoder output error: \(status)")
            }
            return
        }

        // A frame is a keyframe when the NotSync attachment is absent.
        var isKeyframe = true
        if let attachments = CMSampleBufferGetSampleAttachmentsArray(sampleBuffer, createIfNecessary: false) as? [[CFString: Any]],
           let first = attachments.first,
           let notSync = first[kCMSampleAttachmentKey_NotSync] as? Bool {
            isKeyframe = !notSync
        }

        if isKeyframe {
            emitParameterSetsIfChanged(sampleBuffer: sampleBuffer)
        }

        guard let blockBuffer = CMSampleBufferGetDataBuffer(sampleBuffer) else { return }
        let length = CMBlockBufferGetDataLength(blockBuffer)
        guard length > 0 else { return }
        var frameData = Data(count: length)
        let copyStatus = frameData.withUnsafeMutableBytes { (raw: UnsafeMutableRawBufferPointer) -> OSStatus in
            guard let base = raw.baseAddress else { return -1 }
            return CMBlockBufferCopyDataBytes(blockBuffer, atOffset: 0, dataLength: length, destination: base)
        }
        guard copyStatus == noErr else {
            NSLog("MacDeck: CMBlockBufferCopyDataBytes failed: \(copyStatus)")
            return
        }

        let pts = CMSampleBufferGetPresentationTimeStamp(sampleBuffer)
        let ptsMicros: UInt64
        if pts.isNumeric && pts.seconds > 0 {
            ptsMicros = UInt64(pts.seconds * 1_000_000)
        } else {
            ptsMicros = 0
        }
        delegate?.videoEncoder(self, didEncodeFrame: frameData, ptsMicros: ptsMicros, isKeyframe: isKeyframe)
    }

    private func emitParameterSetsIfChanged(sampleBuffer: CMSampleBuffer) {
        guard let formatDescription = CMSampleBufferGetFormatDescription(sampleBuffer) else { return }

        func parameterSet(at index: Int) -> Data? {
            var pointer: UnsafePointer<UInt8>?
            var size = 0
            let status = CMVideoFormatDescriptionGetH264ParameterSetAtIndex(
                formatDescription,
                parameterSetIndex: index,
                parameterSetPointerOut: &pointer,
                parameterSetSizeOut: &size,
                parameterSetCountOut: nil,
                nalUnitHeaderLengthOut: nil
            )
            guard status == noErr, let pointer = pointer, size > 0 else { return nil }
            return Data(bytes: pointer, count: size)
        }

        guard let sps = parameterSet(at: 0), let pps = parameterSet(at: 1) else { return }
        if sps != lastSPS || pps != lastPPS {
            lastSPS = sps
            lastPPS = pps
            let dimensions = CMVideoFormatDescriptionGetDimensions(formatDescription)
            delegate?.videoEncoder(self, didProduceParameterSets: sps, pps: pps,
                                   width: Int(dimensions.width), height: Int(dimensions.height))
        }
    }
}

/// C-convention output callback; refcon carries the unretained encoder.
private func videoEncoderOutputCallback(
    outputCallbackRefCon: UnsafeMutableRawPointer?,
    sourceFrameRefCon: UnsafeMutableRawPointer?,
    status: OSStatus,
    infoFlags: VTEncodeInfoFlags,
    sampleBuffer: CMSampleBuffer?
) {
    guard let refCon = outputCallbackRefCon else { return }
    let encoder = Unmanaged<VideoEncoder>.fromOpaque(refCon).takeUnretainedValue()
    encoder.handleEncodedFrame(status: status, sampleBuffer: sampleBuffer)
}
