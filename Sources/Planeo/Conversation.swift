import Foundation

/// Manos libres: después de cada orden Planeo vuelve a escuchar, hasta que lo pares.
enum Conversation {
    static let goodbyes: Set<String> = ["para", "ya", "detente", "alto", "adios", "gracias", "ya gracias",
                                        "deja de escuchar", "eso es todo", "silencio"]

    /// Solo cuenta si la frase completa es una despedida ("para Juan escribe…" no lo es).
    static func isGoodbye(_ text: String) -> Bool {
        let words = text.folding(options: [.caseInsensitive, .diacriticInsensitive], locale: nil)
            .components(separatedBy: CharacterSet.alphanumerics.inverted)
            .filter { !$0.isEmpty }.joined(separator: " ")
        return goodbyes.contains(words)
    }
}
