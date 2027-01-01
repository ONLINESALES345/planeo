import Foundation

/// El "cerebro": un proceso de Claude Code en modo stream-json.
/// Usa la sesión que ya tienes iniciada, así que no hace falta API key.
/// Un proceso por tarea, para que recuerde los pasos anteriores.
final class Brain {
    private let process = Process()
    private let input = Pipe()
    private let output = Pipe()
    private var buffer = Data()

    static func findClaude() -> String? {
        let home = NSHomeDirectory()
        return ["\(home)/.local/bin/claude", "/opt/homebrew/bin/claude",
                "/usr/local/bin/claude", "\(home)/.claude/local/claude"]
            .first { FileManager.default.isExecutableFile(atPath: $0) }
    }

    init(model: String) throws {
        guard let claude = Brain.findClaude() else {
            throw PlaneoError("No encontré Claude Code. Instálalo y ejecuta `claude` para iniciar sesión.")
        }
        process.executableURL = URL(fileURLWithPath: claude)
        process.arguments = [
            "-p", "--input-format", "stream-json", "--output-format", "stream-json", "--verbose",
            "--model", model, "--effort", "low",
            "--system-prompt", Prompt.system,
            "--tools", "",                 // sin herramientas propias: solo decide, la app ejecuta
            "--strict-mcp-config", "--setting-sources", "",
            "--disable-slash-commands", "--no-session-persistence",
        ]
        var env = ProcessInfo.processInfo.environment
        env.removeValue(forKey: "CLAUDECODE")
        process.environment = env
        process.currentDirectoryURL = FileManager.default.temporaryDirectory
        process.standardInput = input
        process.standardOutput = output
        process.standardError = FileHandle.nullDevice
        try process.run()
    }

    var isRunning: Bool { process.isRunning }

    func stop() {
        if process.isRunning { process.terminate() }
    }

    /// Manda una observación y espera el plan. Bloquea: llamar fuera del hilo principal.
    func ask(text: String, jpeg: Data?) throws -> Plan {
        var content: [[String: Any]] = [["type": "text", "text": text]]
        if let jpeg {
            content.append(["type": "image", "source": [
                "type": "base64", "media_type": "image/jpeg", "data": jpeg.base64EncodedString()]])
        }
        let message: [String: Any] = ["type": "user", "message": ["role": "user", "content": content]]
        var line = try JSONSerialization.data(withJSONObject: message)
        line.append(0x0A)
        try input.fileHandleForWriting.write(contentsOf: line)

        let watchdog = DispatchWorkItem { [weak self] in self?.stop() }
        DispatchQueue.global().asyncAfter(deadline: .now() + 120, execute: watchdog)
        defer { watchdog.cancel() }

        while let raw = readLine() {
            guard let object = try? JSONSerialization.jsonObject(with: raw) as? [String: Any],
                  object["type"] as? String == "result" else { continue }
            let result = object["result"] as? String ?? ""
            if object["is_error"] as? Bool == true {
                if result.localizedCaseInsensitiveContains("authenticat") || result.contains("/login") {
                    throw PlaneoError("Tu sesión de Claude Code venció. En Terminal escribe `claude auth login` y vuelve a intentar.")
                }
                throw PlaneoError(result.isEmpty ? "Claude devolvió un error." : result)
            }
            return try Plan.parse(result)
        }
        throw PlaneoError("Claude se cerró sin responder (revisa tu sesión con `claude`).")
    }

    private func readLine() -> Data? {
        while true {
            if let newline = buffer.firstIndex(of: 0x0A) {
                let line = Data(buffer[buffer.startIndex..<newline])
                buffer = Data(buffer[buffer.index(after: newline)...])
                return line
            }
            let chunk = output.fileHandleForReading.availableData
            if chunk.isEmpty { return nil }
            buffer.append(chunk)
        }
    }
}

struct PlaneoError: LocalizedError {
    let errorDescription: String?
    init(_ message: String) { errorDescription = message }
}
