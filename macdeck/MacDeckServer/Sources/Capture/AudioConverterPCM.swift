import Foundation
import CoreMedia
import CoreAudio

/// Converts ScreenCaptureKit audio sample buffers (Float32, 48 kHz stereo,
/// interleaved or not) into interleaved big-endian Int16 PCM for the wire.
enum AudioConverterPCM {
    /// Returns interleaved s16be bytes, or nil if the buffer is unusable.
    static func convert(sampleBuffer: CMSampleBuffer) -> Data? {
        guard let formatDescription = CMSampleBufferGetFormatDescription(sampleBuffer),
              let asbdPointer = CMAudioFormatDescriptionGetStreamBasicDescription(formatDescription) else {
            return nil
        }
        let asbd = asbdPointer.pointee
        guard asbd.mFormatID == kAudioFormatLinearPCM,
              asbd.mFormatFlags & kAudioFormatFlagIsFloat != 0,
              asbd.mBitsPerChannel == 32 else {
            return nil
        }
        let channelCount = Int(asbd.mChannelsPerFrame)
        let isInterleaved = asbd.mFormatFlags & kAudioFormatFlagIsNonInterleaved == 0
        let frameCount = CMSampleBufferGetNumSamples(sampleBuffer)
        guard channelCount > 0, frameCount > 0 else { return nil }

        // Pull the audio out via AudioBufferList (handles both layouts).
        var blockBuffer: CMBlockBuffer?
        let listSize = MemoryLayout<AudioBufferList>.size
            + (max(channelCount, 1) - 1) * MemoryLayout<AudioBuffer>.stride
        let listPointer = UnsafeMutableRawPointer.allocate(byteCount: listSize, alignment: MemoryLayout<AudioBufferList>.alignment)
        defer { listPointer.deallocate() }
        let audioBufferList = listPointer.assumingMemoryBound(to: AudioBufferList.self)

        let status = CMSampleBufferGetAudioBufferListWithRetainedBlockBuffer(
            sampleBuffer,
            bufferListSizeNeededOut: nil,
            bufferListOut: audioBufferList,
            bufferListSize: listSize,
            blockBufferAllocator: kCFAllocatorDefault,
            blockBufferMemoryAllocator: kCFAllocatorDefault,
            flags: 0,
            blockBufferOut: &blockBuffer
        )
        guard status == noErr else { return nil }

        let buffers = UnsafeMutableAudioBufferListPointer(audioBufferList)

        // This runs ~50x/sec on the audio callback thread; write into a
        // preallocated byte array instead of growing a Data per sample.
        func toInt16BE(_ value: Float, into bytes: inout [UInt8], at index: Int) {
            let clamped = max(-1.0, min(1.0, value))
            let sample = Int16(clamped * Float(Int16.max))
            bytes[index] = UInt8(truncatingIfNeeded: Int(sample) >> 8)
            bytes[index + 1] = UInt8(truncatingIfNeeded: Int(sample))
        }

        if isInterleaved {
            guard let buffer = buffers.first, let raw = buffer.mData else { return nil }
            let samples = raw.assumingMemoryBound(to: Float.self)
            let total = min(frameCount * channelCount, Int(buffer.mDataByteSize) / 4)
            var bytes = [UInt8](repeating: 0, count: total * 2)
            for i in 0..<total {
                toInt16BE(samples[i], into: &bytes, at: i * 2)
            }
            return Data(bytes)
        } else {
            guard buffers.count >= channelCount else { return nil }
            var channels: [UnsafeMutablePointer<Float>] = []
            for c in 0..<channelCount {
                guard let raw = buffers[c].mData else { return nil }
                channels.append(raw.assumingMemoryBound(to: Float.self))
            }
            let usableFrames = min(frameCount, Int(buffers[0].mDataByteSize) / 4)
            var bytes = [UInt8](repeating: 0, count: usableFrames * channelCount * 2)
            for frame in 0..<usableFrames {
                for c in 0..<channelCount {
                    toInt16BE(channels[c][frame], into: &bytes, at: (frame * channelCount + c) * 2)
                }
            }
            return Data(bytes)
        }
    }
}
