import AVFoundation
import Speech

#if os(macOS)
  import FlutterMacOS
#else
  import Flutter
#endif

// The Dart side is lib/say_it/speech.dart. Recognition runs on this device
// only (requiresOnDeviceRecognition): where the locale has no on-device model,
// "available" answers false and nothing listens. The recording is never kept
// or sent; only its words cross the channel, as "partial" while listening and
// "ended" once, with an error code when it failed. "speak" reads text aloud
// with the best installed voice and answers when it finished (true) or was
// stopped (false). The macOS app compiles this file too.
//
// Talk mode ("start" and "speak" with talk: true, the coach's hands-free chat)
// listens while it speaks, so the person can interrupt: the session is
// play-and-record on the loudspeaker unless a headset is connected, with
// voice processing where the engine accepts it, and ending a listen never
// deactivates the session mid-sentence.
enum SpeechChannel {
  static let channelName = "com.screendead.penchant/speech"
  private static var channel: FlutterMethodChannel?
  private static let engine = AVAudioEngine()
  private static var request: SFSpeechAudioBufferRecognitionRequest?
  private static var task: SFSpeechRecognitionTask?
  private static var lastText = ""
  private static let spokenDone = SpokenDone()
  private static let synthesizer: AVSpeechSynthesizer = {
    let synthesizer = AVSpeechSynthesizer()
    synthesizer.delegate = spokenDone
    return synthesizer
  }()
  private static var speaking: AVSpeechUtterance?

  // Listening or speaking: the session is the coach's for now.
  static var busy: Bool { engine.isRunning || synthesizer.isSpeaking }
  private static var spoken: FlutterResult?

  static func register(with registrar: FlutterPluginRegistrar) {
    #if os(macOS)
      let messenger = registrar.messenger
    #else
      let messenger = registrar.messenger()
    #endif
    let channel = FlutterMethodChannel(name: channelName, binaryMessenger: messenger)
    self.channel = channel
    channel.setMethodCallHandler { call, result in
      let args = call.arguments as? [String: Any]
      let talk = args?["talk"] as? Bool ?? false
      switch call.method {
      case "available":
        result(recognizer()?.supportsOnDeviceRecognition ?? false)
      case "requestAccess":
        requestAccess { granted in DispatchQueue.main.async { result(granted) } }
      case "start":
        result(nil)
        start(talk: talk)
      case "stop":
        stop()
        result(nil)
      case "speak":
        guard let text = args?["text"] as? String, !text.isEmpty else { return result(false) }
        speak(text, talk: talk, result)
      case "stopSpeaking":
        if synthesizer.isSpeaking { synthesizer.stopSpeaking(at: .immediate) }
        result(nil)
      default:
        result(FlutterMethodNotImplemented)
      }
    }
  }

  private static func recognizer() -> SFSpeechRecognizer? {
    SFSpeechRecognizer(locale: Locale.current)
  }

  private static var microphoneGranted: Bool {
    #if os(macOS)
      AVCaptureDevice.authorizationStatus(for: .audio) == .authorized
    #else
      AVAudioSession.sharedInstance().recordPermission == .granted
    #endif
  }

  private static func requestAccess(_ done: @escaping (Bool) -> Void) {
    SFSpeechRecognizer.requestAuthorization { status in
      guard status == .authorized else { return done(false) }
      #if os(macOS)
        AVCaptureDevice.requestAccess(for: .audio) { granted in done(granted) }
      #else
        AVAudioSession.sharedInstance().requestRecordPermission { granted in done(granted) }
      #endif
    }
  }

  private static func send(_ method: String, _ text: String, error: String? = nil) {
    var args: [String: Any] = ["text": text]
    if let error { args["error"] = error }
    DispatchQueue.main.async { channel?.invokeMethod(method, arguments: args) }
  }

  #if os(iOS)
    private static func setSession(talk: Bool, recording: Bool) throws {
      let session = AVAudioSession.sharedInstance()
      if talk {
        try session.setCategory(
          .playAndRecord, mode: .voiceChat,
          options: [.defaultToSpeaker, .allowBluetoothHFP, .allowBluetoothA2DP, .duckOthers])
      } else if recording {
        try session.setCategory(.record, mode: .measurement, options: .duckOthers)
      } else {
        try session.setCategory(.playback, mode: .spokenAudio, options: .duckOthers)
      }
      try session.setActive(true, options: .notifyOthersOnDeactivation)
    }
  #endif

  private static func startEngine(_ request: SFSpeechAudioBufferRecognitionRequest, voiceProcessing: Bool) throws {
    let input = engine.inputNode
    if input.isVoiceProcessingEnabled != voiceProcessing {
      try input.setVoiceProcessingEnabled(voiceProcessing)
    }
    let format = input.outputFormat(forBus: 0)
    input.removeTap(onBus: 0)
    input.installTap(onBus: 0, bufferSize: 1024, format: format) { buffer, _ in
      request.append(buffer)
    }
    engine.prepare()
    try engine.start()
  }

  private static func start(talk: Bool) {
    finish(error: nil, notify: false)
    guard SFSpeechRecognizer.authorizationStatus() == .authorized, microphoneGranted
    else { return send("ended", "", error: "denied") }
    guard let recognizer = recognizer(), recognizer.supportsOnDeviceRecognition,
      recognizer.isAvailable
    else { return send("ended", "", error: "unavailable") }

    let request = SFSpeechAudioBufferRecognitionRequest()
    request.requiresOnDeviceRecognition = true
    request.shouldReportPartialResults = true
    if #available(iOS 16.0, macOS 13.0, *) { request.addsPunctuation = true }
    self.request = request
    lastText = ""

    do {
      #if os(iOS)
        try setSession(talk: talk, recording: true)
      #endif
      do {
        // Echo cancellation in talk mode, so the coach's voice is not heard as
        // the person's words; without it where the engine refuses.
        try startEngine(request, voiceProcessing: talk)
      } catch where talk {
        engine.inputNode.removeTap(onBus: 0)
        try startEngine(request, voiceProcessing: false)
      }
    } catch {
      return finish(error: "audio", notify: true)
    }

    task = recognizer.recognitionTask(with: request) { result, error in
      if let result {
        lastText = result.bestTranscription.formattedString
        if result.isFinal {
          return finish(error: nil, notify: true)
        }
        send("partial", lastText)
      }
      if error != nil {
        // A stop before any words also ends with an error; the words so far
        // are still the answer.
        finish(error: lastText.isEmpty ? "recognition" : nil, notify: true)
      }
    }
  }

  private static func stop() {
    // Ending the audio lets the recognizer give its final words.
    if engine.isRunning {
      engine.stop()
      engine.inputNode.removeTap(onBus: 0)
    }
    request?.endAudio()
  }

  private static func finish(error: String?, notify: Bool) {
    if engine.isRunning {
      engine.stop()
      engine.inputNode.removeTap(onBus: 0)
    }
    request?.endAudio()
    task?.cancel()
    let hadTask = task != nil || request != nil
    task = nil
    request = nil
    #if os(iOS)
      if !synthesizer.isSpeaking {
        try? AVAudioSession.sharedInstance().setActive(false, options: .notifyOthersOnDeactivation)
      }
    #endif
    if notify && hadTask {
      send("ended", lastText, error: error)
    } else if notify && error != nil {
      send("ended", lastText, error: error)
    }
  }

  private static func speak(_ text: String, talk: Bool, _ result: @escaping FlutterResult) {
    if synthesizer.isSpeaking { synthesizer.stopSpeaking(at: .immediate) }
    spoken?(false)
    #if os(iOS)
      // While listening the session is already set for both; changing it
      // would stop the microphone.
      if !engine.isRunning { try? setSession(talk: talk, recording: false) }
    #endif
    let utterance = AVSpeechUtterance(string: text)
    utterance.voice = bestVoice()
    speaking = utterance
    spoken = result
    synthesizer.speak(utterance)
  }

  fileprivate static func spoke(_ utterance: AVSpeechUtterance, finished: Bool) {
    DispatchQueue.main.async {
      guard utterance === speaking else { return }
      speaking = nil
      let result = spoken
      spoken = nil
      result?(finished)
      #if os(iOS)
        if !engine.isRunning {
          try? AVAudioSession.sharedInstance().setActive(false, options: .notifyOthersOnDeactivation)
        }
      #endif
    }
  }

  /// The highest-quality voice installed for the person's language: premium,
  /// then enhanced, else the system's default for it.
  static func bestVoice() -> AVSpeechSynthesisVoice? {
    let language = AVSpeechSynthesisVoice.currentLanguageCode()
    let voices = AVSpeechSynthesisVoice.speechVoices()
    let exact = voices.filter { $0.language == language }
    let pool =
      exact.isEmpty ? voices.filter { $0.language.prefix(2) == language.prefix(2) } : exact
    func rank(_ voice: AVSpeechSynthesisVoice) -> Int {
      if #available(iOS 16.0, macOS 13.0, *), voice.quality == .premium { return 3 }
      return voice.quality == .enhanced ? 2 : 1
    }
    if let best = pool.max(by: { rank($0) < rank($1) }), rank(best) > 1 { return best }
    return AVSpeechSynthesisVoice(language: language)
  }
}

private final class SpokenDone: NSObject, AVSpeechSynthesizerDelegate {
  func speechSynthesizer(_ synthesizer: AVSpeechSynthesizer, didFinish utterance: AVSpeechUtterance) {
    SpeechChannel.spoke(utterance, finished: true)
  }

  func speechSynthesizer(_ synthesizer: AVSpeechSynthesizer, didCancel utterance: AVSpeechUtterance) {
    SpeechChannel.spoke(utterance, finished: false)
  }
}
