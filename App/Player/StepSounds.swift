import AVFoundation
import AudioToolbox

/// The sound and the few spoken words at each step of a session. Each step's word sounds once, whichever of the phone's
/// own clock or the Watch's marks brings it first. It borrows the audio for the moment it needs, ducking music and
/// podcasts, and plays with the ring switch off: the switches in Training settings are its control. The words are spoken
/// only to headphones unless the person allowed the speaker.
@MainActor final class StepSounds: NSObject {
    enum Word: String { case soon, now }

    /// The frozen app's keys, so what was chosen there stands.
    enum Key {
        static let sounds = "train.cues.sounds"
        static let voice = "train.cues.voice"
        static let speaker = "train.cues.speaker"
        static let taps = "train.cues.taps"
    }

    nonisolated private static func on(_ key: String, unset: Bool) -> Bool {
        UserDefaults.standard.object(forKey: key) as? Bool ?? unset
    }
    nonisolated static var soundsOn: Bool { on(Key.sounds, unset: true) }
    static var voiceOn: Bool { on(Key.voice, unset: true) }
    /// The Watch's taps at each step.
    static var tapsOn: Bool { on(Key.taps, unset: true) }
    static var speakerOn: Bool { on(Key.speaker, unset: false) }

    /// Tests run whole sessions, on a Mac someone is using.
    private static let mute = ProcessInfo.processInfo.environment["XCTestConfigurationFilePath"] != nil

    private let synthesizer = AVSpeechSynthesizer()
    private let engine = AVAudioEngine()
    private let player = AVAudioPlayerNode()
    private let format = AVAudioFormat(standardFormatWithSampleRate: 44_100, channels: 1)!
    private var sounded: [String: Date] = [:]
    private var quiet: Task<Void, Never>?

    /// Two rising notes and what the step is as it begins; one soft, lower note and what comes next before it ends.
    func play(_ step: String?, _ word: Word, _ words: String?) {
        guard let step else { return }
        let now = Date()
        sounded = sounded.filter { now.timeIntervalSince($0.value) < 60 }
        guard sounded["\(step)|\(word.rawValue)"] == nil else { return }
        sounded["\(step)|\(word.rawValue)"] = now
        let speaks = Self.voiceOn && words?.isEmpty == false && (Self.speakerOn || Self.headphones)
        guard Self.soundsOn || speaks, borrow() else { return }
        if Self.soundsOn { chime(word == .soon ? [(660, 0.14)] : [(784, 0.12), (1175, 0.22)], loud: word == .soon ? 0.35 : 0.5) }
        let delay = !Self.soundsOn ? 0 : word == .soon ? 0.25 : 0.45
        if speaks, let words {
            let utterance = AVSpeechUtterance(string: words)
            utterance.voice = Self.voice
            utterance.preUtteranceDelay = delay
            if synthesizer.isSpeaking { synthesizer.stopSpeaking(at: .word) }
            synthesizer.speak(utterance)
        }
        giveBack(after: delay + 0.6)
    }

    /// One of a countdown's last seconds; `twice` as a get-ready ends. A system sound: it follows the ring switch and never
    /// dips the music under it.
    func tick(twice: Bool = false) {
        guard Self.soundsOn, !Self.mute else { return }
        AudioServicesPlaySystemSound(1057)
        if twice { DispatchQueue.main.asyncAfter(deadline: .now() + 0.15) { AudioServicesPlaySystemSound(1057) } }
    }

    /// A limit broken: it sounds whatever the switches say.
    func alarm() {
        guard borrow() else { return }
        chime([(880, 0.16), (587, 0.16), (880, 0.16), (587, 0.24)], loud: 0.7)
        giveBack(after: 1.2)
    }

    private static let voice: AVSpeechSynthesisVoice? = {
        let mine = AVSpeechSynthesisVoice.speechVoices().filter { $0.language == AVSpeechSynthesisVoice.currentLanguageCode() }
        return mine.max { $0.quality.rawValue < $1.quality.rawValue } ?? AVSpeechSynthesisVoice(language: "en-GB")
    }()

    private static var headphones: Bool {
        let kinds: Set<AVAudioSession.Port> = [.headphones, .bluetoothA2DP, .bluetoothHFP, .bluetoothLE]
        return AVAudioSession.sharedInstance().currentRoute.outputs.contains { kinds.contains($0.portType) }
    }

    private func borrow() -> Bool {
        guard !Self.mute else { return false }
        quiet?.cancel()
        let session = AVAudioSession.sharedInstance()
        do {
            try session.setCategory(.playback, mode: .voicePrompt, options: [.duckOthers, .interruptSpokenAudioAndMixWithOthers])
            try session.setActive(true)
        } catch { return false }
        if !engine.isRunning {
            if !engine.attachedNodes.contains(player) { engine.attach(player) }
            engine.connect(player, to: engine.mainMixerNode, format: format)
            try? engine.start()
        }
        return true
    }

    private func chime(_ notes: [(pitch: Double, length: Double)], loud: Double) {
        let rate = format.sampleRate
        let frames = notes.reduce(0) { $0 + Int(rate * $1.length) }
        guard engine.isRunning, let buffer = AVAudioPCMBuffer(pcmFormat: format, frameCapacity: AVAudioFrameCount(frames)),
            let samples = buffer.floatChannelData?[0]
        else { return }
        var i = 0
        for note in notes {
            for k in 0..<Int(rate * note.length) {
                let t = Double(k) / rate
                samples[i] = Float(sin(2 * .pi * note.pitch * t) * min(1, t / 0.008) * exp(-t * 13) * loud)
                i += 1
            }
        }
        buffer.frameLength = AVAudioFrameCount(frames)
        player.scheduleBuffer(buffer)
        if !player.isPlaying { player.play() }
    }

    /// Other audio comes back up once, after the last sound and its words.
    private func giveBack(after seconds: TimeInterval) {
        quiet?.cancel()
        quiet = Task { [weak self] in
            try? await Task.sleep(for: .seconds(seconds))
            while let self, !Task.isCancelled, synthesizer.isSpeaking { try? await Task.sleep(for: .milliseconds(200)) }
            guard let self, !Task.isCancelled else { return }
            player.stop()
            engine.stop()
            try? AVAudioSession.sharedInstance().setActive(false, options: .notifyOthersOnDeactivation)
        }
    }
}
