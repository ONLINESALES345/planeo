import AVFoundation
import Speech

/// Dictado: termina solo tras 1.8 s de silencio.
@MainActor
final class Voice: ObservableObject {
    @Published var listening = false
    @Published var level: CGFloat = 0
    private let engine = AVAudioEngine()
    private var request: SFSpeechAudioBufferRecognitionRequest?
    private var recognition: SFSpeechRecognitionTask?
    private var silence: Task<Void, Never>?
    private var heard = ""
    private var onDone: ((String) -> Void)?
    private var onSilence: (() -> Void)?

    private static let vocabulary: [String] = {
        let apps = ["/Applications", "/System/Applications"].flatMap {
            (try? FileManager.default.contentsOfDirectory(atPath: $0)) ?? []
        }
        return ["Planeo"] + apps.filter { $0.hasSuffix(".app") }.map { String($0.dropLast(4)) }.prefix(90)
    }()

    func toggle(onText: @escaping (String) -> Void, onDone: @escaping (String) -> Void,
                onError: @escaping (String) -> Void, onSilence: @escaping () -> Void) {
        if listening { finish(send: true); return }
        Task {
            guard await Voice.authorized() else {
                onError("Falta permiso de micrófono o de reconocimiento de voz (Ajustes › Privacidad y seguridad).")
                return
            }
            guard !listening else { return }
            self.onDone = onDone
            self.onSilence = onSilence
            do { try begin(onText) }
            catch { finish(send: false); onError(error.localizedDescription) }
        }
    }

    func cancel() { finish(send: false) }

    // Los avisos del sistema llegan en otros hilos: estas funciones no heredan el hilo principal.
    nonisolated private static func authorized() async -> Bool {
        let speech = await withCheckedContinuation { (done: CheckedContinuation<Bool, Never>) in
            SFSpeechRecognizer.requestAuthorization { done.resume(returning: $0 == .authorized) }
        }
        guard speech else { return false }
        return await AVCaptureDevice.requestAccess(for: .audio)
    }

    nonisolated private static func tap(_ node: AVAudioInputNode, _ request: SFSpeechAudioBufferRecognitionRequest,
                                        _ onLevel: @escaping @Sendable (CGFloat) -> Void) {
        node.installTap(onBus: 0, bufferSize: 2048, format: node.outputFormat(forBus: 0)) { buffer, _ in
            request.append(buffer)
            guard let data = buffer.floatChannelData?[0], buffer.frameLength > 0 else { return }
            var sum: Float = 0
            for i in 0..<Int(buffer.frameLength) { sum += data[i] * data[i] }
            onLevel(CGFloat(min(sqrt(sum / Float(buffer.frameLength)) * 12, 1)))
        }
    }

    nonisolated private static func recognize(
        _ recognizer: SFSpeechRecognizer, _ request: SFSpeechAudioBufferRecognitionRequest,
        _ update: @escaping @Sendable (String?, Bool) -> Void) -> SFSpeechRecognitionTask {
        recognizer.recognitionTask(with: request) { result, error in
            update(result?.bestTranscription.formattedString, error != nil || result?.isFinal == true)
        }
    }

    private func begin(_ onText: @escaping (String) -> Void) throws {
        guard let recognizer = SFSpeechRecognizer(locale: Locale(identifier: "es-MX")), recognizer.isAvailable else {
            throw PlaneoError("El dictado no está disponible.")
        }
        let request = SFSpeechAudioBufferRecognitionRequest()
        request.requiresOnDeviceRecognition = recognizer.supportsOnDeviceRecognition
        request.taskHint = .dictation
        request.contextualStrings = Voice.vocabulary     // nombres de tus apps, para reconocerlos mejor
        self.request = request
        heard = ""
        Voice.tap(engine.inputNode, request) { level in
            Task { @MainActor [weak self] in if self?.listening == true { self?.level = level } }
        }
        engine.prepare()
        try engine.start()
        listening = true
        recognition = Voice.recognize(recognizer, request) { text, ended in
            Task { @MainActor [weak self] in
                guard let self, self.listening, self.request === request else { return }
                if let text, !text.isEmpty { self.heard = text; onText(text); self.wait(1.8) }
                if ended { self.finish(send: true) }
            }
        }
        wait(6)
    }

    private func wait(_ seconds: Double) {
        silence?.cancel()
        silence = Task {
            try? await Task.sleep(nanoseconds: UInt64(seconds * 1e9))
            if !Task.isCancelled { finish(send: true) }
        }
    }

    private func finish(send: Bool) {
        silence?.cancel()
        guard listening || request != nil else { return }
        listening = false
        level = 0
        engine.stop()
        engine.inputNode.removeTap(onBus: 0)
        request?.endAudio()
        recognition?.cancel()
        request = nil
        let said = heard
        heard = ""
        if send { if said.isEmpty { onSilence?() } else { onDone?(said) } }
    }
}
