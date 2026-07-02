import Foundation
import AVFoundation

/// Plays the Mac's system audio: interleaved big-endian Int16 PCM off the
/// wire → Float32 AVAudioPCMBuffers scheduled on an AVAudioPlayerNode.
///
/// Jitter handling is deliberately crude and latency-first: prime ~60 ms
/// before starting, and if scheduled audio backs up past ~250 ms (clock
/// drift or a network stall burst), drop the backlog and re-prime.
final class AudioStreamPlayer {
    private let engine = AVAudioEngine()
    private let player = AVAudioPlayerNode()
    private let queue = DispatchQueue(label: "macdeck.audio.play")

    private var format: AVAudioFormat?
    private var sampleRate: Double = 48_000
    private var channels: Int = 2
    private var started = false
    private var scheduledFrames: Int64 = 0
    private var playedFramesEstimate: Int64 = 0

    func configure(sampleRate: UInt32, channels: UInt8) {
        // Reject nonsense before it can poison later math (channels == 0
        // would divide-by-zero in schedule()).
        guard (1...8).contains(Int(channels)), (8_000...192_000).contains(Int(sampleRate)) else {
            NSLog("MacDeck: rejecting audio config \(sampleRate) Hz / \(channels) ch")
            return
        }
        queue.async { [weak self] in
            guard let self = self else { return }
            self.sampleRate = Double(sampleRate)
            self.channels = Int(channels)
            self.setUpEngine()
        }
    }

    func setMuted(_ muted: Bool) {
        queue.async { [weak self] in
            self?.player.volume = muted ? 0 : 1
        }
    }

    func handleFrame(samples: Data) {
        queue.async { [weak self] in
            self?.schedule(samples: samples)
        }
    }

    func stop() {
        queue.async { [weak self] in
            guard let self = self else { return }
            self.player.stop()
            self.engine.stop()
            self.started = false
            self.scheduledFrames = 0
        }
    }

    // MARK: - Internals (all on `queue`)

    private func setUpEngine() {
        do {
            try AVAudioSession.sharedInstance().setCategory(.playback, mode: .default)
            try AVAudioSession.sharedInstance().setActive(true)
        } catch {
            NSLog("MacDeck: audio session error: \(error)")
        }
        guard let format = AVAudioFormat(standardFormatWithSampleRate: sampleRate,
                                         channels: AVAudioChannelCount(channels)) else {
            NSLog("MacDeck: could not create audio format")
            return
        }
        self.format = format
        if engine.attachedNodes.contains(player) == false {
            engine.attach(player)
        }
        // A previous session's mute leaves volume at 0; each (re)configure
        // starts audible — the controller resets its mute flag to match.
        player.volume = 1
        engine.connect(player, to: engine.mainMixerNode, format: format)
        do {
            try engine.start()
        } catch {
            NSLog("MacDeck: audio engine start failed: \(error)")
        }
        started = false
        scheduledFrames = 0
    }

    private func schedule(samples: Data) {
        guard let format = format, engine.isRunning else { return }
        let bytesPerFrame = channels * 2
        guard bytesPerFrame > 0 else { return }
        let frameCount = samples.count / bytesPerFrame
        guard frameCount > 0 else { return }
        guard let buffer = AVAudioPCMBuffer(pcmFormat: format,
                                            frameCapacity: AVAudioFrameCount(frameCount)) else { return }
        buffer.frameLength = AVAudioFrameCount(frameCount)
        guard let channelData = buffer.floatChannelData else { return }

        samples.withUnsafeBytes { (raw: UnsafeRawBufferPointer) in
            guard let base = raw.baseAddress?.assumingMemoryBound(to: UInt8.self) else { return }
            for frame in 0..<frameCount {
                for channel in 0..<channels {
                    let byteIndex = (frame * channels + channel) * 2
                    let raw = (UInt16(base[byteIndex]) << 8) | UInt16(base[byteIndex + 1])
                    let sample = Int16(bitPattern: raw)
                    channelData[channel][frame] = Float(sample) / Float(Int16.max)
                }
            }
        }

        // Backlog control: compare frames scheduled vs frames that should
        // have played by now (approximated from the player's sample time).
        if started {
            if let nodeTime = player.lastRenderTime,
               let playerTime = player.playerTime(forNodeTime: nodeTime) {
                playedFramesEstimate = Int64(playerTime.sampleTime)
            }
            let backlog = scheduledFrames - playedFramesEstimate
            let maxBacklog = Int64(sampleRate * 0.25)
            if backlog > maxBacklog {
                player.stop()
                started = false
                scheduledFrames = 0
                playedFramesEstimate = 0
            }
        }

        player.scheduleBuffer(buffer, completionHandler: nil)
        scheduledFrames += Int64(frameCount)

        // Prime ~60 ms before letting playback run.
        if !started, scheduledFrames >= Int64(sampleRate * 0.06) {
            player.play()
            started = true
        }
    }
}
