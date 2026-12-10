import Foundation
import AVFoundation
import UIKit

/// Geiger-counter style feedback for searching without watching the
/// screen: a short beep plus a haptic tap, repeated faster as the
/// signal gets stronger. (The replaced app made no sound at all,
/// which reviewers complained about.)
@MainActor
final class FeedbackPlayer {
    private var player: AVAudioPlayer?
    private let haptic = UIImpactFeedbackGenerator(style: .medium)

    init() {
        preparePlayer()
        haptic.prepare()
    }

    func beep(sound: Bool, haptics: Bool) {
        if sound {
            player?.currentTime = 0
            player?.play()
        }
        if haptics {
            haptic.impactOccurred()
            haptic.prepare()
        }
    }

    private func preparePlayer() {
        // Play through the silent switch is NOT forced; use ambient so
        // the beep respects the user's ring/silent setting.
        try? AVAudioSession.sharedInstance().setCategory(.ambient, mode: .default)
        try? AVAudioSession.sharedInstance().setActive(true)
        player = try? AVAudioPlayer(data: Self.makeBeepWAV())
        player?.prepareToPlay()
    }

    /// 70 ms 880 Hz sine burst with a short fade, as 16-bit PCM WAV.
    private static func makeBeepWAV() -> Data {
        let sampleRate = 44100
        let duration = 0.07
        let frameCount = Int(Double(sampleRate) * duration)
        var samples = Data()
        samples.reserveCapacity(frameCount * 2)
        for frame in 0..<frameCount {
            let t = Double(frame) / Double(sampleRate)
            let envelope = sin(Double.pi * Double(frame) / Double(frameCount))
            let value = sin(2 * Double.pi * 880 * t) * envelope * 0.6
            var int16 = Int16(max(-1.0, min(1.0, value)) * 32767)
            withUnsafeBytes(of: &int16) { samples.append(contentsOf: $0) }
        }

        var wav = Data()
        func appendString(_ string: String) { wav.append(Data(string.utf8)) }
        func appendUInt32(_ value: UInt32) {
            var little = value.littleEndian
            withUnsafeBytes(of: &little) { wav.append(contentsOf: $0) }
        }
        func appendUInt16(_ value: UInt16) {
            var little = value.littleEndian
            withUnsafeBytes(of: &little) { wav.append(contentsOf: $0) }
        }

        appendString("RIFF")
        appendUInt32(UInt32(36 + samples.count))
        appendString("WAVE")
        appendString("fmt ")
        appendUInt32(16)                 // fmt chunk size
        appendUInt16(1)                  // PCM
        appendUInt16(1)                  // mono
        appendUInt32(UInt32(sampleRate))
        appendUInt32(UInt32(sampleRate * 2))  // byte rate
        appendUInt16(2)                  // block align
        appendUInt16(16)                 // bits per sample
        appendString("data")
        appendUInt32(UInt32(samples.count))
        wav.append(samples)
        return wav
    }
}
