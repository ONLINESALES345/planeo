import AppKit

/// Atajo sin modelo: "abre Safari" va directo, sin consultar a Claude.
enum Fast {
    static func appName(in command: String) -> String? {
        let text = command.trimmingCharacters(in: .whitespacesAndNewlines.union(.punctuationCharacters))
        let pattern = #"^(?i)(?:abre|abrir|ábreme|abreme|open|lanza)\s+(?:(?:la|el)\s+)?(?:(?:app|aplicación)\s+(?:de\s+)?)?(.+)$"#
        guard let regex = try? NSRegularExpression(pattern: pattern),
              let match = regex.firstMatch(in: text, range: NSRange(text.startIndex..., in: text)),
              let range = Range(match.range(at: 1), in: text) else { return nil }
        let name = String(text[range])
        let more = [" y ", " and ", ",", " en ", " con ", " para ", " luego "]
        return more.contains { name.lowercased().contains($0) } ? nil : name
    }

    /// Busca la app por su nombre de archivo o por el nombre que ves en pantalla.
    static func find(_ name: String) -> URL? {
        func fold(_ s: String) -> String {
            s.folding(options: [.caseInsensitive, .diacriticInsensitive], locale: nil)
        }
        let wanted = fold(name)
        let folders = ["/Applications", "/System/Applications", "/System/Applications/Utilities",
                       "/Applications/Utilities", "\(NSHomeDirectory())/Applications"]
        for folder in folders {
            for file in (try? FileManager.default.contentsOfDirectory(atPath: folder)) ?? [] where file.hasSuffix(".app") {
                let path = "\(folder)/\(file)"
                let shown = FileManager.default.displayName(atPath: path).replacingOccurrences(of: ".app", with: "")
                if fold(String(file.dropLast(4))) == wanted || fold(shown) == wanted { return URL(fileURLWithPath: path) }
            }
        }
        return nil
    }
}
