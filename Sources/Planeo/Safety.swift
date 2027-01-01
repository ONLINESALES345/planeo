import Foundation

/// Candados que no dependen del modelo: estas acciones siempre piden permiso.
enum Safety {
    static let words = ["enviar", "send", "eliminar", "borrar", "delete", "comprar", "buy", "pagar",
                        "pay", "publicar", "publish", "post", "transferir", "vaciar", "empty trash",
                        "confirmar pedido", "place order", "checkout"]
    static let messaging = ["com.apple.mail", "com.apple.MobileSMS", "net.whatsapp.WhatsApp",
                            "com.tinyspeck.slackmacgap", "ru.keepcoder.Telegram", "com.hnc.Discord"]
    static let terminals = ["com.apple.Terminal", "com.googlecode.iterm2", "dev.warp.Warp-Stable",
                            "com.mitchellh.ghostty", "net.kovidgoyal.kitty"]

    static func needsConfirmation(_ action: Action, label: String?, bundle: String) -> Bool {
        let keys = (action.keys ?? "").lowercased()
        let isReturn = keys.hasSuffix("return") || keys.hasSuffix("enter")
        switch action.type {
        case "click":
            return matches(label ?? "")
        case "click_at":
            // Sin etiqueta no sabemos qué hay debajo: en apps de mensajes, preguntar.
            return messaging.contains(bundle)
        case "key":
            if keys.contains("cmd") && (keys.contains("delete") || keys.contains("backspace")) { return true }
            return isReturn && (messaging.contains(bundle) || terminals.contains(bundle))
        case "type":
            return terminals.contains(bundle)
        default:
            return false
        }
    }

    static func matches(_ label: String) -> Bool {
        let tokens = " " + label.lowercased()
            .components(separatedBy: CharacterSet.alphanumerics.inverted)
            .filter { !$0.isEmpty }.joined(separator: " ") + " "
        return words.contains { tokens.contains(" \($0) ") }
    }
}
