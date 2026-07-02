import Foundation
import AVFoundation
import CoreMedia

/// Turns wire-format H.264 into pictures: builds a CMVideoFormatDescription
/// from SPS/PPS, wraps each AVCC frame in a CMSampleBuffer, and enqueues it
/// on an AVSampleBufferDisplayLayer (which hardware-decodes and displays in
/// one step — no VTDecompressionSession needed).
final class VideoStreamRenderer {
    /// Ask the server for a fresh keyframe (after decode failure or when
    /// the layer attaches mid-stream).
    var onNeedsKeyframe: (() -> Void)?

    private let queue = DispatchQueue(label: "macdeck.video.render")
    private var displayLayer: AVSampleBufferDisplayLayer?
    private var formatDescription: CMVideoFormatDescription?
    private var awaitingKeyframe = true

    /// Called by SampleBufferView when the layer comes on screen.
    func attach(layer: AVSampleBufferDisplayLayer) {
        queue.async { [weak self] in
            guard let self = self else { return }
            self.displayLayer = layer
            self.awaitingKeyframe = true
            self.onNeedsKeyframe?()
        }
    }

    func detach() {
        queue.async { [weak self] in
            self?.displayLayer = nil
        }
    }

    func handleConfig(sps: Data, pps: Data) {
        queue.async { [weak self] in
            guard let self = self else { return }
            self.rebuildFormatDescription(sps: sps, pps: pps)
        }
    }

    func handleFrame(data: Data, isKeyframe: Bool) {
        queue.async { [weak self] in
            guard let self = self else { return }
            self.enqueue(data: data, isKeyframe: isKeyframe)
        }
    }

    // MARK: - Internals (all on `queue`)

    private func rebuildFormatDescription(sps: Data, pps: Data) {
        let spsBytes = [UInt8](sps)
        let ppsBytes = [UInt8](pps)
        var description: CMVideoFormatDescription?
        let status: OSStatus = spsBytes.withUnsafeBufferPointer { spsPointer in
            ppsBytes.withUnsafeBufferPointer { ppsPointer in
                guard let spsBase = spsPointer.baseAddress, let ppsBase = ppsPointer.baseAddress else {
                    return OSStatus(-1)
                }
                let parameterSets: [UnsafePointer<UInt8>] = [spsBase, ppsBase]
                let parameterSizes: [Int] = [spsBytes.count, ppsBytes.count]
                return CMVideoFormatDescriptionCreateFromH264ParameterSets(
                    allocator: kCFAllocatorDefault,
                    parameterSetCount: 2,
                    parameterSetPointers: parameterSets,
                    parameterSetSizes: parameterSizes,
                    nalUnitHeaderLength: 4,
                    formatDescriptionOut: &description
                )
            }
        }
        guard status == noErr, let description = description else {
            NSLog("MacDeck: format description failed: \(status)")
            return
        }
        if formatDescription != nil {
            // Mid-stream config change (e.g. display resolution changed).
            displayLayer?.flush()
            awaitingKeyframe = true
        }
        formatDescription = description
    }

    private func enqueue(data: Data, isKeyframe: Bool) {
        guard let layer = displayLayer, let formatDescription = formatDescription else { return }

        // After (re)attach or failure, wait for a keyframe so the decoder
        // never starts mid-GOP.
        if awaitingKeyframe {
            guard isKeyframe else { return }
            awaitingKeyframe = false
        }

        if layer.status == .failed {
            layer.flush()
            awaitingKeyframe = true
            onNeedsKeyframe?()
            return
        }

        guard let sampleBuffer = makeSampleBuffer(data: data, formatDescription: formatDescription) else {
            return
        }
        if layer.isReadyForMoreMediaData {
            layer.enqueue(sampleBuffer)
        } else {
            // Dropping a frame breaks the P-frame chain; resync on the next
            // keyframe rather than displaying corruption. (awaitingKeyframe
            // suppresses repeat requests until it arrives.)
            awaitingKeyframe = true
            onNeedsKeyframe?()
        }
    }

    /// Copies the AVCC bytes into a CMBlockBuffer and wraps them in a
    /// CMSampleBuffer marked for immediate display (latency-first; no
    /// timebase synchronization).
    private func makeSampleBuffer(data: Data, formatDescription: CMVideoFormatDescription) -> CMSampleBuffer? {
        var blockBuffer: CMBlockBuffer?
        var status = CMBlockBufferCreateWithMemoryBlock(
            allocator: kCFAllocatorDefault,
            memoryBlock: nil,
            blockLength: data.count,
            blockAllocator: kCFAllocatorDefault,
            customBlockSource: nil,
            offsetToData: 0,
            dataLength: data.count,
            flags: 0,
            blockBufferOut: &blockBuffer
        )
        guard status == kCMBlockBufferNoErr, let blockBuffer = blockBuffer else {
            NSLog("MacDeck: block buffer create failed: \(status)")
            return nil
        }
        status = data.withUnsafeBytes { (raw: UnsafeRawBufferPointer) -> OSStatus in
            guard let base = raw.baseAddress else { return -1 }
            return CMBlockBufferReplaceDataBytes(with: base, blockBuffer: blockBuffer,
                                                 offsetIntoDestination: 0, dataLength: data.count)
        }
        guard status == kCMBlockBufferNoErr else {
            NSLog("MacDeck: block buffer fill failed: \(status)")
            return nil
        }

        var sampleBuffer: CMSampleBuffer?
        var sampleSizes = [data.count]
        status = CMSampleBufferCreateReady(
            allocator: kCFAllocatorDefault,
            dataBuffer: blockBuffer,
            formatDescription: formatDescription,
            sampleCount: 1,
            sampleTimingEntryCount: 0,
            sampleTimingArray: nil,
            sampleSizeEntryCount: 1,
            sampleSizeArray: &sampleSizes,
            sampleBufferOut: &sampleBuffer
        )
        guard status == noErr, let sampleBuffer = sampleBuffer else {
            NSLog("MacDeck: sample buffer create failed: \(status)")
            return nil
        }

        // Display each frame as soon as it decodes.
        if let attachments = CMSampleBufferGetSampleAttachmentsArray(sampleBuffer, createIfNecessary: true) {
            let dict = unsafeBitCast(CFArrayGetValueAtIndex(attachments, 0), to: CFMutableDictionary.self)
            CFDictionarySetValue(dict,
                                 Unmanaged.passUnretained(kCMSampleAttachmentKey_DisplayImmediately).toOpaque(),
                                 Unmanaged.passUnretained(kCFBooleanTrue).toOpaque())
        }
        return sampleBuffer
    }
}
