import AppKit
import ScreenCaptureKit

struct Element {
    let ref: AXUIElement
    let role: String
    let label: String
    let frame: CGRect
    let secure: Bool
}

struct Shot {
    let jpeg: Data
    let pointsPerPixel: Double
}

enum Screen {
    /// Captura la pantalla principal (sin las ventanas de Planeo), a 1280 px de ancho.
    static func capture() async throws -> Shot {
        let content = try await SCShareableContent.excludingDesktopWindows(false, onScreenWindowsOnly: true)
        guard let display = content.displays.first(where: { $0.displayID == CGMainDisplayID() })
                ?? content.displays.first else { throw PlaneoError("No hay pantalla.") }
        let mine = content.applications.filter { $0.processID == ProcessInfo.processInfo.processIdentifier }
        let filter = SCContentFilter(display: display, excludingApplications: mine, exceptingWindows: [])
        let config = SCStreamConfiguration()
        config.width = min(1024, display.width)
        config.height = config.width * display.height / display.width
        let image = try await SCScreenshotManager.captureImage(contentFilter: filter, configuration: config)
        guard let jpeg = NSBitmapImageRep(cgImage: image)
            .representation(using: .jpeg, properties: [.compressionFactor: 0.6]) else {
            throw PlaneoError("No pude codificar la captura.")
        }
        return Shot(jpeg: jpeg, pointsPerPixel: Double(display.width) / Double(config.width))
    }

    private static func attribute(_ element: AXUIElement, _ name: String) -> AnyObject? {
        var value: AnyObject?
        AXUIElementCopyAttributeValue(element, name as CFString, &value)
        return value
    }

    private static func frame(of element: AXUIElement) -> CGRect {
        var origin = CGPoint.zero
        var size = CGSize.zero
        if let p = attribute(element, kAXPositionAttribute), CFGetTypeID(p) == AXValueGetTypeID() {
            AXValueGetValue(p as! AXValue, .cgPoint, &origin)
        }
        if let s = attribute(element, kAXSizeAttribute), CFGetTypeID(s) == AXValueGetTypeID() {
            AXValueGetValue(s as! AXValue, .cgSize, &size)
        }
        return CGRect(origin: origin, size: size)
    }

    private static let interesting: Set<String> = [
        "AXButton", "AXTextField", "AXTextArea", "AXCheckBox", "AXRadioButton", "AXPopUpButton",
        "AXComboBox", "AXLink", "AXMenuItem", "AXMenuButton", "AXTab", "AXCell", "AXRow",
        "AXStaticText", "AXSlider", "AXDisclosureTriangle",
    ]

    /// Elementos de la ventana enfocada de `app`.
    static func elements(of app: NSRunningApplication, limit: Int = 180) -> [Element] {
        let root = AXUIElementCreateApplication(app.processIdentifier)
        AXUIElementSetMessagingTimeout(root, 1.0)
        // Chrome y apps Electron solo exponen su contenido si se lo pides.
        AXUIElementSetAttributeValue(root, "AXManualAccessibility" as CFString, kCFBooleanTrue)
        let window = attribute(root, kAXFocusedWindowAttribute) ?? attribute(root, kAXMainWindowAttribute)
        var found: [Element] = []
        var visited = 0

        func walk(_ element: AXUIElement, depth: Int) {
            visited += 1
            guard found.count < limit, visited < 3000, depth < 30 else { return }
            let role = attribute(element, kAXRoleAttribute) as? String ?? ""
            if interesting.contains(role) {
                let secure = (attribute(element, kAXSubroleAttribute) as? String) == "AXSecureTextField"
                var parts = [kAXTitleAttribute, kAXDescriptionAttribute, kAXPlaceholderValueAttribute]
                    .compactMap { attribute(element, $0) as? String }
                if !secure, let value = attribute(element, kAXValueAttribute) as? String { parts.append(value) }
                let label = parts.filter { !$0.isEmpty }.joined(separator: " · ")
                let rect = frame(of: element)
                if rect.width > 1, rect.height > 1, !(role == "AXStaticText" && label.isEmpty) {
                    found.append(Element(ref: element, role: String(role.dropFirst(2)),
                                         label: String(label.prefix(80)), frame: rect, secure: secure))
                }
            }
            for child in attribute(element, kAXChildrenAttribute) as? [AXUIElement] ?? [] {
                walk(child, depth: depth + 1)
            }
        }
        if let window { walk(window as! AXUIElement, depth: 0) }
        return found
    }

    static func focusedIsSecure() -> Bool {
        let system = AXUIElementCreateSystemWide()
        guard let focused = attribute(system, kAXFocusedUIElementAttribute) else { return false }
        return (attribute(focused as! AXUIElement, kAXSubroleAttribute) as? String) == "AXSecureTextField"
    }
}
