import Foundation

/// On-device speech recognition (`SFSpeechRecognizer` with `requiresOnDeviceRecognition`).
struct AppleSpeech: Dictating {
    func available(for locale: Locale) -> Bool { false }
    func listen(locale: Locale) -> AsyncStream<DictationEvent> {
        AsyncStream {
            $0.yield(.failed(.unavailable))
            $0.finish()
        }
    }
    func stop() async {}
}
