import Foundation
import AVFoundation
import AudioToolbox
import UIKit

/// Synthesizes and plays looping wake-up alarm tones alongside repeating haptic/vibration pulses.
final class AlarmAudioManager {
    static let shared = AlarmAudioManager()

    nonisolated private static let audioSessionQueue = DispatchQueue(
        label: "com.durakalarm.audioSession",
        qos: .userInitiated
    )
    nonisolated private static let wavCacheLock = NSLock()
    nonisolated(unsafe) private static var wavCache: [AlarmSoundOption: Data] = [:]
    nonisolated(unsafe) private static var volumeObservation: NSKeyValueObservation?

    private var audioPlayer: AVAudioPlayer?
    private var vibrationTimer: Timer?
    private var previewStopTask: Task<Void, Never>?
    private var playbackToken: UInt64 = 0
    private var isSessionActive = false
    private var volumeObserverToken: UInt64 = 0
    private var onVolumeChange: (@MainActor (Float) -> Void)?
    private let feedbackGenerator = UINotificationFeedbackGenerator()

    private init() {
        ensureNotificationSoundFile(for: .systemDefault)
        ensureNotificationSoundFile(for: .radarPulse)
    }

    /// Starts continuous looping alarm audio for the selected sound and repeating vibration.
    func startAlarm(sound: AlarmSoundOption = .radarPulse) {
        previewStopTask?.cancel()
        previewStopTask = nil
        stopPlaybackOnly()

        playbackToken &+= 1
        let token = playbackToken
        isSessionActive = true

        triggerVibrationPulse()
        vibrationTimer = Timer.scheduledTimer(withTimeInterval: 1.2, repeats: true) { [weak self] _ in
            Task { @MainActor [weak self] in
                self?.triggerVibrationPulse()
            }
        }

        Task { @MainActor [weak self] in
            let data = await Self.prepareSessionAndWavData(for: sound)
            guard let self, self.playbackToken == token else { return }
            self.beginAudioPlayback(data: data, loops: -1)
        }
    }

    /// Stops looping alarm audio, vibration timer, and deactivates the audio session if active.
    func stopAlarm() {
        playbackToken &+= 1
        previewStopTask?.cancel()
        previewStopTask = nil
        stopPlaybackOnly()

        if isSessionActive {
            isSessionActive = false
            Self.updateAudioSession(active: false)
        }
    }

    /// Plays one short alarm cycle (~1.85s) so the user can preview the selected sound and vibration.
    func playShortPreview(sound: AlarmSoundOption = .radarPulse, onFinish: @escaping () -> Void) {
        previewStopTask?.cancel()
        stopPlaybackOnly()

        playbackToken &+= 1
        let token = playbackToken
        isSessionActive = true

        triggerVibrationPulse()

        previewStopTask = Task { @MainActor [weak self] in
            let data = await Self.prepareSessionAndWavData(for: sound)
            guard !Task.isCancelled, let self, self.playbackToken == token else { return }
            self.beginAudioPlayback(data: data, loops: 0)
            try? await Task.sleep(for: .milliseconds(1850))
            guard !Task.isCancelled, self.playbackToken == token else { return }
            self.stopAlarm()
            onFinish()
        }
    }

    /// Ensures the chosen alarm sound file is saved in `Library/Sounds/` for local notifications.
    func ensureNotificationSoundFile(for sound: AlarmSoundOption) {
        let fileName = sound.notificationFileName
        Self.audioSessionQueue.async {
            let data = Self.cachedOrGenerateWavData(for: sound)
            Self.writeNotificationSoundFileSync(wavData: data, fileName: fileName)
        }
    }

    /// Awaits WAV generation and atomic write to `Library/Sounds/<sound.notificationFileName>` on `audioSessionQueue`.
    func prepareNotificationSoundFile(for sound: AlarmSoundOption) async {
        let fileName = sound.notificationFileName
        await withCheckedContinuation { (continuation: CheckedContinuation<Void, Never>) in
            Self.audioSessionQueue.async {
                let data = Self.cachedOrGenerateWavData(for: sound)
                Self.writeNotificationSoundFileSync(wavData: data, fileName: fileName)
                continuation.resume()
            }
        }
    }

    /// Observes system media output volume changes off the main thread and forwards updates on `MainActor`.
    func startObservingOutputVolume(onChange: @escaping @MainActor (Float) -> Void) {
        volumeObserverToken &+= 1
        let token = volumeObserverToken
        onVolumeChange = onChange

        Self.audioSessionQueue.async { [weak self] in
            Self.volumeObservation?.invalidate()
            Self.volumeObservation = AVAudioSession.sharedInstance().observe(\.outputVolume, options: [.initial, .new]) { session, change in
                let volume = change.newValue ?? session.outputVolume
                Task { @MainActor [weak self] in
                    guard let self, self.volumeObserverToken == token else { return }
                    self.onVolumeChange?(volume)
                }
            }
        }
    }

    /// Stops observing system media output volume changes.
    func stopObservingOutputVolume() {
        volumeObserverToken &+= 1
        onVolumeChange = nil
        Self.audioSessionQueue.async {
            Self.volumeObservation?.invalidate()
            Self.volumeObservation = nil
        }
    }

    /// Reads the current system media output volume off the main thread.
    nonisolated static func readOutputVolume(completion: @escaping @Sendable (Float) -> Void) {
        audioSessionQueue.async {
            let volume = AVAudioSession.sharedInstance().outputVolume
            completion(volume)
        }
    }

    nonisolated private static func cachedOrGenerateWavData(for sound: AlarmSoundOption) -> Data {
        wavCacheLock.lock()
        if let cached = wavCache[sound] {
            wavCacheLock.unlock()
            return cached
        }
        wavCacheLock.unlock()

        let generated = generateWavData(for: sound)

        wavCacheLock.lock()
        if let existing = wavCache[sound] {
            wavCacheLock.unlock()
            return existing
        }
        wavCache[sound] = generated
        wavCacheLock.unlock()
        return generated
    }

    nonisolated private static func prepareSessionAndWavData(for sound: AlarmSoundOption) async -> Data {
        await withCheckedContinuation { continuation in
            audioSessionQueue.async {
                configureAudioSessionSync(active: true)
                let data = cachedOrGenerateWavData(for: sound)
                continuation.resume(returning: data)
            }
        }
    }

    private func beginAudioPlayback(data: Data, loops: Int) {
        do {
            let player = try AVAudioPlayer(data: data)
            player.numberOfLoops = loops
            player.volume = 1.0
            player.prepareToPlay()
            player.play()
            audioPlayer = player
        } catch {
            // Fallback to system sound alert if AVAudioPlayer initialization fails.
            AudioServicesPlaySystemSound(1005)
        }
    }

    private func stopPlaybackOnly() {
        audioPlayer?.stop()
        audioPlayer = nil
        vibrationTimer?.invalidate()
        vibrationTimer = nil
    }

    private func triggerVibrationPulse() {
        feedbackGenerator.prepare()
        feedbackGenerator.notificationOccurred(.warning)
        AudioServicesPlaySystemSound(kSystemSoundID_Vibrate)
    }

    nonisolated private static func updateAudioSession(
        active: Bool,
        completion: (@Sendable () -> Void)? = nil
    ) {
        audioSessionQueue.async {
            configureAudioSessionSync(active: active)
            completion?()
        }
    }

    nonisolated private static func configureAudioSessionSync(active: Bool) {
        let session = AVAudioSession.sharedInstance()
        do {
            if active {
                // Exclusive .playback pauses background media and rings through the silent switch at full level.
                try session.setCategory(.playback, mode: .default, options: [])
                try session.setActive(true)
            } else {
                try session.setActive(false, options: [.notifyOthersOnDeactivation])
            }
        } catch {
            // Best-effort session configuration.
        }
    }

    nonisolated private static func writeNotificationSoundFileSync(wavData: Data, fileName: String) {
        guard let libraryDir = FileManager.default.urls(for: .libraryDirectory, in: .userDomainMask).first else {
            return
        }
        let soundsDir = libraryDir.appendingPathComponent("Sounds", isDirectory: true)
        let soundURL = soundsDir.appendingPathComponent(fileName)

        do {
            try FileManager.default.createDirectory(at: soundsDir, withIntermediateDirectories: true)
            try wavData.write(to: soundURL, options: .atomic)
        } catch {
            // Notification will fall back to default sound if writing fails.
        }
    }

    // MARK: - Waveform Synthesizers

    nonisolated private static func generateWavData(for sound: AlarmSoundOption) -> Data {
        switch sound {
        case .systemDefault:
            return synthesizeSystemAlert()
        case .radarPulse:
            return synthesizeRadarPulse()
        case .digitalClock:
            return synthesizeDigitalClock()
        case .classicBell:
            return synthesizeClassicBell()
        case .urgentSiren:
            return synthesizeUrgentSiren()
        case .melodicChime:
            return synthesizeMelodicChime()
        }
    }

    nonisolated private static func synthesizeSystemAlert() -> Data {
        let sampleRate = 44100
        let totalDuration = 1.70
        let totalSamples = Int(Double(sampleRate) * totalDuration)
        // Bright alternating two-tone glassy system alert (E6 -> B6 -> E6 -> B6)
        let steps: [(start: Double, duration: Double, freq: Double)] = [
            (0.00, 0.24, 1318.51), // E6
            (0.28, 0.28, 1975.53), // B6
            (0.68, 0.24, 1318.51), // E6
            (0.96, 0.36, 1975.53)  // B6
        ]
        let twoPi = 2.0 * Double.pi

        return renderPCM(sampleRate: sampleRate, totalSamples: totalSamples) { t in
            for step in steps {
                let local = t - step.start
                if local >= 0 && local <= step.duration {
                    let attack = min(1.0, local / 0.006)
                    let decay = exp(-2.4 * local)
                    let release = min(1.0, (step.duration - local) / 0.03)
                    let envelope = min(attack, release) * decay

                    let raw =
                        1.00 * sin(twoPi * step.freq * local) +
                        0.40 * sin(twoPi * (step.freq * 2.0) * local) +
                        0.18 * sin(twoPi * (step.freq * 3.0) * local)

                    return tanh(raw * 1.55) * envelope * 0.96
                }
            }
            return 0.0
        }
    }

    nonisolated private static func synthesizeDigitalClock() -> Data {
        let sampleRate = 44100
        let totalDuration = 1.70
        let totalSamples = Int(Double(sampleRate) * totalDuration)
        let beepDuration = 0.075
        let beepStarts = [0.00, 0.12, 0.24, 0.36, 0.85, 0.97, 1.09, 1.21]
        let twoPi = 2.0 * Double.pi
        let freq = 2048.0

        return renderPCM(sampleRate: sampleRate, totalSamples: totalSamples) { t in
            for start in beepStarts {
                let local = t - start
                if local >= 0 && local <= beepDuration {
                    let attack = min(1.0, local / 0.003)
                    let release = min(1.0, (beepDuration - local) / 0.008)
                    let envelope = min(attack, release)

                    // Crisp square-blended piezo buzzer harmonics (fundamental + 3rd + 5th)
                    let raw =
                        1.00 * sin(twoPi * freq * local) +
                        0.33 * sin(twoPi * (freq * 3.0) * local) +
                        0.20 * sin(twoPi * (freq * 5.0) * local)

                    return tanh(raw * 1.8) * envelope * 0.95
                }
            }
            return 0.0
        }
    }

    nonisolated private static func synthesizeRadarPulse() -> Data {
        let sampleRate = 44100
        let totalDuration = 1.75
        let totalSamples = Int(Double(sampleRate) * totalDuration)
        let pulseDuration = 0.14
        let pulseStarts = [0.00, 0.20, 0.40, 0.60, 0.90, 1.10, 1.30, 1.50]
        let attackDuration = 0.004
        let releaseDuration = 0.016
        let twoPi = 2.0 * Double.pi
        let baseFreq = 1174.66 // D6

        return renderPCM(sampleRate: sampleRate, totalSamples: totalSamples) { t in
            for start in pulseStarts {
                let local = t - start
                if local >= 0 && local <= pulseDuration {
                    let attack = min(1.0, local / attackDuration)
                    let release = min(1.0, (pulseDuration - local) / releaseDuration)
                    let envelope = min(attack, release)

                    let raw =
                        1.00 * sin(twoPi * baseFreq * local) +
                        0.65 * sin(twoPi * (baseFreq * 1.5) * local) +
                        0.70 * sin(twoPi * (baseFreq * 2.0) * local) +
                        0.45 * sin(twoPi * (baseFreq * 3.0) * local)

                    return tanh(raw * 1.9) * envelope * 0.98
                }
            }
            return 0.0
        }
    }

    nonisolated private static func synthesizeClassicBell() -> Data {
        let sampleRate = 44100
        let totalDuration = 1.75
        let totalSamples = Int(Double(sampleRate) * totalDuration)
        let burstDuration = 0.65
        let burstStarts = [0.00, 0.88]
        let twoPi = 2.0 * Double.pi

        return renderPCM(sampleRate: sampleRate, totalSamples: totalSamples) { t in
            for start in burstStarts {
                let local = t - start
                if local >= 0 && local <= burstDuration {
                    let attack = min(1.0, local / 0.008)
                    let release = min(1.0, (burstDuration - local) / 0.04)
                    // 18 Hz mechanical hammer clapper modulation
                    let hammer = 0.42 + 0.58 * abs(sin(twoPi * 9.0 * local))
                    let envelope = min(attack, release) * hammer

                    let raw =
                        0.85 * sin(twoPi * 1480.0 * local) +
                        0.75 * sin(twoPi * 2960.0 * local) +
                        0.55 * sin(twoPi * 4120.0 * local) +
                        0.35 * sin(twoPi * 5340.0 * local)

                    return tanh(raw * 1.6) * envelope * 0.96
                }
            }
            return 0.0
        }
    }

    nonisolated private static func synthesizeUrgentSiren() -> Data {
        let sampleRate = 44100
        let totalDuration = 1.60
        let totalSamples = Int(Double(sampleRate) * totalDuration)
        let twoPi = 2.0 * Double.pi
        var phase = 0.0

        var pcm = Data(capacity: totalSamples * 2)
        for index in 0..<totalSamples {
            let t = Double(index) / Double(sampleRate)
            // Sweep smoothly between 960 Hz and 1520 Hz twice per cycle
            let cycle = 0.5 - 0.5 * cos(twoPi * (t / 0.8))
            let freq = 960.0 + 560.0 * cycle
            phase += twoPi * freq / Double(sampleRate)

            let raw =
                1.00 * sin(phase) +
                0.55 * sin(phase * 2.0) +
                0.30 * sin(phase * 3.0)

            let fadeEdge = min(1.0, min(t / 0.015, (totalDuration - t) / 0.015))
            let amplitude = tanh(raw * 1.7) * fadeEdge * 0.96
            var sample = Int16(max(-1.0, min(1.0, amplitude)) * Double(Int16.max)).littleEndian
            withUnsafeBytes(of: &sample) { pcm.append(contentsOf: $0) }
        }

        return wrapWavHeader(pcmData: pcm, sampleRate: sampleRate, channels: 1, bitsPerSample: 16)
    }

    nonisolated private static func synthesizeMelodicChime() -> Data {
        let sampleRate = 44100
        let totalDuration = 1.80
        let totalSamples = Int(Double(sampleRate) * totalDuration)
        let notes: [(start: Double, duration: Double, freq: Double)] = [
            (0.00, 0.24, 1046.50), // C6
            (0.24, 0.24, 1318.51), // E6
            (0.48, 0.24, 1567.98), // G6
            (0.72, 0.50, 2093.00)  // C7
        ]
        let twoPi = 2.0 * Double.pi

        return renderPCM(sampleRate: sampleRate, totalSamples: totalSamples) { t in
            for note in notes {
                let local = t - note.start
                if local >= 0 && local <= note.duration {
                    let attack = min(1.0, local / 0.006)
                    let decay = exp(-3.6 * local)
                    let release = min(1.0, (note.duration - local) / 0.025)
                    let envelope = min(attack, release) * decay

                    let raw =
                        1.00 * sin(twoPi * note.freq * local) +
                        0.50 * sin(twoPi * (note.freq * 2.0) * local) +
                        0.25 * sin(twoPi * (note.freq * 3.0) * local)

                    return tanh(raw * 1.65) * envelope * 0.96
                }
            }
            return 0.0
        }
    }

    nonisolated private static func renderPCM(
        sampleRate: Int,
        totalSamples: Int,
        sampleAt: (Double) -> Double
    ) -> Data {
        var pcm = Data(capacity: totalSamples * 2)
        for index in 0..<totalSamples {
            let t = Double(index) / Double(sampleRate)
            let clamped = max(-1.0, min(1.0, sampleAt(t)))
            var sample = Int16(clamped * Double(Int16.max)).littleEndian
            withUnsafeBytes(of: &sample) { pcm.append(contentsOf: $0) }
        }
        return wrapWavHeader(pcmData: pcm, sampleRate: sampleRate, channels: 1, bitsPerSample: 16)
    }

    nonisolated private static func wrapWavHeader(
        pcmData: Data,
        sampleRate: Int,
        channels: Int,
        bitsPerSample: Int
    ) -> Data {
        let dataSize = UInt32(pcmData.count)
        let chunkSize = UInt32(36) + dataSize
        let byteRate = UInt32(sampleRate * channels * (bitsPerSample / 8))
        let blockAlign = UInt16(channels * (bitsPerSample / 8))

        var wav = Data(capacity: 44 + pcmData.count)
        wav.append("RIFF".data(using: .ascii)!)
        wav.appendLittleEndian(chunkSize)
        wav.append("WAVE".data(using: .ascii)!)
        wav.append("fmt ".data(using: .ascii)!)
        wav.appendLittleEndian(UInt32(16)) // PCM subchunk size
        wav.appendLittleEndian(UInt16(1))  // Audio format: PCM
        wav.appendLittleEndian(UInt16(channels))
        wav.appendLittleEndian(UInt32(sampleRate))
        wav.appendLittleEndian(byteRate)
        wav.appendLittleEndian(blockAlign)
        wav.appendLittleEndian(UInt16(bitsPerSample))
        wav.append("data".data(using: .ascii)!)
        wav.appendLittleEndian(dataSize)
        wav.append(pcmData)
        return wav
    }
}

private extension Data {
    nonisolated mutating func appendLittleEndian<T: FixedWidthInteger>(_ value: T) {
        var le = value.littleEndian
        Swift.withUnsafeBytes(of: &le) { append(contentsOf: $0) }
    }
}
