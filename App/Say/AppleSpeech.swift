import AVFoundation
import Foundation
import Speech
import os

/// On-device speech recognition (`SFSpeechRecognizer` with `requiresOnDeviceRecognition`). Nothing heard leaves the
/// phone: where the locale has no on-device model, `available` is false and the bar shows no microphone.
struct AppleSpeech: Dictating {
    private let session = SpeechSession()

    /// By language.
    private static let answers = OSAllocatedUnfairLock<[String: Bool]>(initialState: [:])

    /// The system takes a fifth of a second to answer for a language, and the bar asks as it draws: it is asked once, off
    /// the caller's thread, and until it answers the microphone shows.
    func available(for locale: Locale) -> Bool {
        let language = locale.identifier
        let known = Self.answers.withLock { answers in
            let known = answers[language]
            if known == nil { answers[language] = true }
            return known
        }
        if let known { return known }
        Task.detached(priority: .userInitiated) {
            let supported = SFSpeechRecognizer(locale: locale)?.supportsOnDeviceRecognition ?? false
            Self.answers.withLock { $0[language] = supported }
        }
        return true
    }

    func listen(locale: Locale) -> AsyncStream<DictationEvent> { session.listen(locale: locale) }

    func stop() async { session.finishAudio() }
}

/// One listening run at a time. Every field is touched under `lock`, from the recognizer's and the audio tap's
/// queues as well as the caller's.
private final class SpeechSession: @unchecked Sendable {
    private let lock = NSLock()
    private var engine: AVAudioEngine?
    private var request: SFSpeechAudioBufferRecognitionRequest?
    private var task: SFSpeechRecognitionTask?
    private var continuation: AsyncStream<DictationEvent>.Continuation?
    private var heard = ""

    func listen(locale: Locale) -> AsyncStream<DictationEvent> {
        AsyncStream { continuation in
            end(with: nil)
            lock.withLock { self.continuation = continuation }
            continuation.onTermination = { [weak self] _ in self?.end(with: nil) }
            Task { await self.start(locale: locale) }
        }
    }

    /// Stops the microphone; the recognizer then delivers its last result and the stream ends.
    func finishAudio() {
        lock.withLock {
            engine?.stop()
            engine?.inputNode.removeTap(onBus: 0)
            engine = nil
            request?.endAudio()
        }
    }

    private func start(locale: Locale) async {
        guard await Self.permitted() else { return end(with: .failed(.denied)) }
        guard let recognizer = SFSpeechRecognizer(locale: locale), recognizer.supportsOnDeviceRecognition,
            recognizer.isAvailable
        else { return end(with: .failed(.unavailable)) }

        let request = SFSpeechAudioBufferRecognitionRequest()
        request.requiresOnDeviceRecognition = true
        request.shouldReportPartialResults = true
        request.addsPunctuation = false
        let engine = AVAudioEngine()
        do {
            let audio = AVAudioSession.sharedInstance()
            try audio.setCategory(.record, mode: .measurement, options: .duckOthers)
            try audio.setActive(true, options: .notifyOthersOnDeactivation)
            let input = engine.inputNode
            nonisolated(unsafe) let feed = request
            input.installTap(onBus: 0, bufferSize: 1024, format: input.outputFormat(forBus: 0)) { buffer, _ in
                feed.append(buffer)
            }
            engine.prepare()
            try engine.start()
        } catch {
            engine.inputNode.removeTap(onBus: 0)
            return end(with: .failed(.unavailable))
        }

        let stillWanted = lock.withLock { () -> Bool in
            guard continuation != nil else { return false }
            self.engine = engine
            self.request = request
            heard = ""
            return true
        }
        guard stillWanted else {
            engine.stop()
            engine.inputNode.removeTap(onBus: 0)
            return
        }
        let task = recognizer.recognitionTask(with: request) { [weak self] result, error in
            self?.receive(result.map { (words: $0.bestTranscription.formattedString, done: $0.isFinal) }, failed: error != nil)
        }
        lock.withLock { self.task = task }
    }

    private func receive(_ result: (words: String, done: Bool)?, failed: Bool) {
        if let result {
            let continuation = lock.withLock { () -> AsyncStream<DictationEvent>.Continuation? in
                heard = result.words
                return self.continuation
            }
            if result.done { return end(with: .finished(result.words)) }
            continuation?.yield(.heard(result.words))
        } else if failed {
            let words = lock.withLock { heard }
            end(with: words.isEmpty ? .failed(.nothingHeard) : .finished(words))
        }
    }

    /// Ends the run: yields `last` if given, finishes the stream, frees the microphone.
    private func end(with last: DictationEvent?) {
        let (continuation, engine, request, task) = lock.withLock {
            defer {
                self.continuation = nil
                self.engine = nil
                self.request = nil
                self.task = nil
            }
            return (self.continuation, self.engine, self.request, self.task)
        }
        engine?.stop()
        engine?.inputNode.removeTap(onBus: 0)
        request?.endAudio()
        if last == nil { task?.cancel() }
        if let last { continuation?.yield(last) }
        continuation?.finish()
        if request != nil { try? AVAudioSession.sharedInstance().setActive(false, options: .notifyOthersOnDeactivation) }
    }

    /// Asks for speech recognition and the microphone the first time; later calls return the answer given.
    private static func permitted() async -> Bool {
        let speech = await withCheckedContinuation { (done: CheckedContinuation<Bool, Never>) in
            SFSpeechRecognizer.requestAuthorization { done.resume(returning: $0 == .authorized) }
        }
        guard speech else { return false }
        return await AVAudioApplication.requestRecordPermission()
    }
}
