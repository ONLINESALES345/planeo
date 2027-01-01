import AppKit
import SwiftUI

/// El cursor propio de Planeo: se ve a dónde va antes de actuar. No recibe clics ni mueve tu mouse.
@MainActor
final class Cursor {
    static let shared = Cursor()
    private static let size = NSSize(width: 110, height: 56)
    private var panel: NSPanel?
    private(set) var position = CGPoint.zero   // coordenadas globales, origen arriba a la izquierda

    private func window() -> NSPanel {
        if let panel { return panel }
        let panel = NSPanel(contentRect: NSRect(origin: .zero, size: Cursor.size),
                            styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: false)
        panel.isOpaque = false
        panel.backgroundColor = .clear
        panel.hasShadow = false
        panel.ignoresMouseEvents = true
        panel.level = .screenSaver
        panel.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .stationary, .ignoresCycle]
        panel.isReleasedWhenClosed = false
        panel.hidesOnDeactivate = false
        let host = NSHostingView(rootView: CursorView())
        host.sizingOptions = []            // el tamaño lo fijamos nosotros: la punta depende de él
        panel.contentView = host
        self.panel = panel
        return panel
    }

    /// La punta de la flecha queda exactamente en `point`.
    private func frame(at point: CGPoint) -> NSRect {
        let height = NSScreen.screens.first?.frame.height ?? 0
        return NSRect(x: point.x - CursorView.tip, y: height - point.y - Cursor.size.height + CursorView.tip,
                      width: Cursor.size.width, height: Cursor.size.height)
    }

    func show() {
        let panel = window()
        if !panel.isVisible {
            let screen = CGDisplayBounds(CGMainDisplayID())
            position = CGPoint(x: screen.midX, y: screen.midY)
            panel.setFrame(frame(at: position), display: true)
            panel.orderFrontRegardless()
        }
    }

    func move(to point: CGPoint) async {
        show()
        let distance = hypot(point.x - position.x, point.y - position.y)
        let duration = min(0.12 + distance / 5000, 0.35)
        // Cuadro por cuadro: la animación de ventanas de AppKit no movía este panel.
        let from = position
        let frames = max(Int(duration * 60), 1)
        for i in 1...frames {
            if Task.isCancelled { return }
            let t = Double(i) / Double(frames)
            let eased = t * t * (3 - 2 * t)
            position = CGPoint(x: from.x + (point.x - from.x) * eased, y: from.y + (point.y - from.y) * eased)
            window().setFrameOrigin(frame(at: position).origin)
            try? await Task.sleep(nanoseconds: 16_000_000)
        }
    }

    func hide() { panel?.orderOut(nil) }
}

/// Flecha propia con etiqueta, en los colores del orbe.
struct CursorView: View {
    static let tip: CGFloat = 4

    struct Arrow: Shape {
        func path(in rect: CGRect) -> Path {
            var path = Path()
            path.move(to: CGPoint(x: 0, y: 0))
            path.addLine(to: CGPoint(x: rect.width, y: rect.height * 0.42))
            path.addLine(to: CGPoint(x: rect.width * 0.52, y: rect.height * 0.54))
            path.addLine(to: CGPoint(x: rect.width * 0.36, y: rect.height))
            path.closeSubpath()
            return path
        }
    }

    private let ember = LinearGradient(colors: [Color(red: 1, green: 0.72, blue: 0.3),
                                                Color(red: 0.93, green: 0.32, blue: 0.32)],
                                       startPoint: .topLeading, endPoint: .bottomTrailing)

    var body: some View {
        ZStack(alignment: .topLeading) {
            Arrow().fill(ember)
                .overlay(Arrow().stroke(.white, style: StrokeStyle(lineWidth: 1.6, lineJoin: .round)))
                .frame(width: 22, height: 24)
                .shadow(color: .black.opacity(0.35), radius: 3, y: 1)
                .offset(x: CursorView.tip, y: CursorView.tip)
            Text("Planeo").font(.system(size: 11, weight: .semibold)).foregroundStyle(.white)
                .padding(.horizontal, 7).padding(.vertical, 3)
                .background(ember, in: Capsule())
                .offset(x: 22, y: 28)
        }
        .frame(width: 110, height: 56, alignment: .topLeading)
    }
}
