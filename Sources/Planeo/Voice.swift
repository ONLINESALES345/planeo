import AVFoundation
import Speech

/// Dictado: termina solo tras 1.5 s de silencio.
@MainActor
final class Voice: ObservableObject {
    @Published var listening = false
    private let engine = AVAudioEngine()
    private var request: SFSpeechAudioBufferRecognitionRequest?
    private var recognition: SFSpeechRecognitionTask?
    private var silence: Task<Void, Never>?
    private var heard = ""
    private var onDone: ((String) -> Void)?

    func toggle(onText: @escaping (String) -> Void, onDone: @escaping (String) -> Void,
                onError: @escaping (String) -> Void) {
        if listening { finish(); return }
        SFSpeechRecognizer.requestAuthorization { status in
            AVCaptureDevice.requestAccess(for: .audio) { mic in
                Task { @MainActor in
                    guard status == .authorized, mic else {
                        onError("Falta permiso de micrófono o de reconocimiento de voz.")
                        return
                    }
                    self.onDone = onDone
                    do { try self.begin(onText) }
                    catch { self.finish(); onError(error.localizedDescription) }
                }
            }
        }
    }

    private func begin(_ onText: @escaping (String) -> Void) throws {
        guard let recognizer = SFSpeechRecognizer(locale: Locale(identifier: "es-MX")), recognizer.isAvailable else {
            throw PlaneoError("El dictado no está disponible.")
        }
        let request = SFSpeechAudioBufferRecognitionRequest()
        request.requiresOnDeviceRecognition = recognizer.supportsOnDeviceRecognition
        self.request = request
        heard = ""
        let node = engine.inputNode
        node.installTap(onBus: 0, bufferSize: 1024, format: node.outputFormat(forBus: 0)) { buffer, _ in
            request.append(buffer)
        }
        engine.prepare()
        try engine.start()
        listening = true
        recognition = recognizer.recognitionTask(with: request) { result, error in
            let text = result?.bestTranscription.formattedString
            Task { @MainActor in
                guard self.listening else { return }
                if let text { self.heard = text; onText(text); self.wait(1.5) }
                if error != nil || result?.isFinal == true { self.finish() }
            }
        }
        wait(6)
    }

    private func wait(_ seconds: Double) {
        silence?.cancel()
        silence = Task {
            try? await Task.sleep(nanoseconds: UInt64(seconds * 1e9))
            if !Task.isCancelled { finish() }
        }
    }

    private func finish() {
        guard listening else { return }
        listening = false
        silence?.cancel()
        engine.stop()
        engine.inputNode.removeTap(onBus: 0)
        request?.endAudio()
        recognition?.cancel()
        if !heard.isEmpty { onDone?(heard) }
    }
}
