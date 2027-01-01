import AppKit

/// Teclado y ratón sintéticos.
enum Input {
    /// Marca nuestros eventos para no confundirlos con los tuyos (doble Esc = parar).
    static let mark: Int64 = 0x504C414E

    private static func post(_ event: CGEvent?) {
        event?.setIntegerValueField(.eventSourceUserData, value: mark)
        event?.post(tap: .cghidEventTap)
        usleep(8000)
    }

    static func click(_ point: CGPoint) {
        let previous = CGEvent(source: nil)?.location
        for type in [CGEventType.leftMouseDown, .leftMouseUp] {
            post(CGEvent(mouseEventSource: nil, mouseType: type, mouseCursorPosition: point, mouseButton: .left))
        }
        // Devuelve el cursor a donde lo tenías.
        if let previous { usleep(60000); CGWarpMouseCursorPosition(previous) }
    }

    static func type(_ text: String) {
        let units = Array(text.trimmingCharacters(in: .newlines).utf16)
        var i = 0
        while i < units.count {
            var end = min(i + 20, units.count)
            if end < units.count, UTF16.isLeadSurrogate(units[end - 1]) { end -= 1 }
            let chunk = Array(units[i..<end])
            for down in [true, false] {
                let event = CGEvent(keyboardEventSource: nil, virtualKey: 0, keyDown: down)
                event?.flags = []
                event?.keyboardSetUnicodeString(stringLength: chunk.count, unicodeString: chunk)
                post(event)
            }
            i = end
        }
    }

    private static let codes: [String: CGKeyCode] = [
        "a": 0, "s": 1, "d": 2, "f": 3, "h": 4, "g": 5, "z": 6, "x": 7, "c": 8, "v": 9, "b": 11,
        "q": 12, "w": 13, "e": 14, "r": 15, "y": 16, "t": 17, "1": 18, "2": 19, "3": 20, "4": 21,
        "6": 22, "5": 23, "=": 24, "9": 25, "7": 26, "-": 27, "8": 28, "0": 29, "o": 31, "u": 32,
        "i": 34, "p": 35, "return": 36, "enter": 36, "l": 37, "j": 38, "k": 40, "n": 45, "m": 46,
        "tab": 48, "space": 49, "delete": 51, "backspace": 51, "escape": 53, "esc": 53,
        ",": 43, ".": 47, "/": 44, "left": 123, "right": 124, "down": 125, "up": 126,
    ]

    static func parse(_ combo: String) -> (CGKeyCode, CGEventFlags)? {
        var flags: CGEventFlags = []
        var code: CGKeyCode?
        for part in combo.lowercased().split(separator: "+").map({ $0.trimmingCharacters(in: .whitespaces) }) {
            switch part {
            case "cmd", "command": flags.insert(.maskCommand)
            case "shift": flags.insert(.maskShift)
            case "alt", "option", "opt": flags.insert(.maskAlternate)
            case "ctrl", "control": flags.insert(.maskControl)
            default:
                guard let value = codes[part] else { return nil }
                code = value
            }
        }
        return code.map { ($0, flags) }
    }

    static func press(_ combo: String) throws {
        guard let (code, flags) = parse(combo) else { throw PlaneoError("Tecla desconocida: \(combo)") }
        for down in [true, false] {
            let event = CGEvent(keyboardEventSource: nil, virtualKey: code, keyDown: down)
            event?.flags = flags
            post(event)
        }
    }

    static func scroll(_ direction: String) {
        let amount: Int32 = direction == "up" ? 8 : -8
        post(CGEvent(scrollWheelEvent2Source: nil, units: .line, wheelCount: 1, wheel1: amount, wheel2: 0, wheel3: 0))
    }

    static func openApp(_ name: String) async throws {
        let process = Process()
        process.executableURL = URL(fileURLWithPath: "/usr/bin/open")
        process.arguments = ["-a", name]
        try process.run()
        process.waitUntilExit()
        if process.terminationStatus != 0 {
            guard let url = Fast.find(name) else { throw PlaneoError("No encontré la app \(name).") }
            _ = try await NSWorkspace.shared.openApplication(at: url, configuration: .init())
        }
        try await Task.sleep(nanoseconds: 600_000_000)
    }
}
