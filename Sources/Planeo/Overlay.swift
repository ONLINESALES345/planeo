import AppKit
import SwiftUI

/// Estado propio de la burbuja. (Sin @State para compilar solo con Command Line Tools.)
final class OverlayState: ObservableObject {
    @Published var typing = false
    @Published var showResult = false
    @Published var draft = ""
    @Published var muted: Bool { didSet { UserDefaults.standard.set(muted, forKey: "muted") } }
    @Published var model: String { didSet { UserDefaults.standard.set(model, forKey: "model") } }
    @Published var vision: String { didSet { UserDefaults.standard.set(vision, forKey: "vision") } }

    init() {
        muted = UserDefaults.standard.bool(forKey: "muted")
        model = UserDefaults.standard.string(forKey: "model") ?? "claude-haiku-5-5"
        vision = UserDefaults.standard.string(forKey: "vision") ?? "auto"
    }
}

/// Lo que puede hacer la burbuja; lo implementa la app.
struct OverlayActions {
    var talk: () -> Void = {}
    var type: () -> Void = {}
    var send: () -> Void = {}
    var close: () -> Void = {}
    var mute: () -> Void = {}
    var stop: () -> Void = {}
    var resized: (CGSize) -> Void = { _ in }
}

/// El orbe: cristal naranja. Transparente mientras te escucha; oscuro en reposo o cuando actúa.
struct Orb: View {
    let listening: Bool
    let working: Bool
    let level: CGFloat

    private var glass: RadialGradient {
        let colors = listening
            ? [Color(red: 1, green: 0.80, blue: 0.55).opacity(0.30), Color(red: 1, green: 0.52, blue: 0.10).opacity(0.55)]
            : [Color(red: 0.55, green: 0.26, blue: 0.06).opacity(0.96), Color(red: 0.22, green: 0.09, blue: 0.02).opacity(0.96)]
        return RadialGradient(colors: colors, center: UnitPoint(x: 0.35, y: 0.3), startRadius: 2, endRadius: 46)
    }

    var body: some View {
        ZStack {
            if listening {
                Circle()
                    .fill(Color.orange.opacity(0.16))
                    .frame(width: 60, height: 60)
                    .scaleEffect(1.02 + level * 0.32)
            }
            Circle()
                .fill(glass)
                .frame(width: 58, height: 58)
                .overlay(Circle().strokeBorder(
                    LinearGradient(colors: [.white.opacity(0.75), .white.opacity(0.08), .orange.opacity(0.6)],
                                   startPoint: .topLeading, endPoint: .bottomTrailing), lineWidth: 1.5))
                .shadow(color: .black.opacity(0.3), radius: 6, y: 3)
                .scaleEffect(listening ? 1 + level * 0.06 : 1)
            Image(systemName: "paperplane.fill")
                .font(.system(size: 22, weight: .semibold))
                .foregroundStyle(listening ? Color(red: 0.25, green: 0.09, blue: 0) : Color(red: 1, green: 0.66, blue: 0.3))
            if working {
                TimelineView(.animation) { context in
                    Circle()
                        .trim(from: 0, to: 0.28)
                        .stroke(Color.orange, style: StrokeStyle(lineWidth: 2.5, lineCap: .round))
                        .frame(width: 66, height: 66)
                        .rotationEffect(.degrees(context.date.timeIntervalSinceReferenceDate * 360))
                }
            }
        }
        .frame(width: 80, height: 80)
        .animation(.easeInOut(duration: 0.25), value: listening)
        .animation(.easeOut(duration: 0.12), value: level)
    }
}

/// Botones bajo el orbe: silenciar el micrófono y escribir.
struct Controls: View {
    let muted: Bool
    let mute: () -> Void
    let type: () -> Void

    var body: some View {
        HStack(spacing: 8) {
            button(muted ? "mic.slash.fill" : "mic.fill", on: muted,
                   help: muted ? "Activar micrófono" : "Silenciar micrófono", action: mute)
            button("keyboard", on: false, help: "Escribir", action: type)
        }
        .frame(width: 80)
    }

    private func button(_ icon: String, on: Bool, help: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Image(systemName: icon).font(.system(size: 13, weight: .semibold))
                .foregroundStyle(.white)
                .frame(width: 32, height: 32)
                .background(on ? Color.red : Color(white: 0.22), in: Circle())
                .overlay(Circle().strokeBorder(.white.opacity(0.35), lineWidth: 1))
                .contentShape(Circle())
        }
        .buttonStyle(.plain)
        .help(help)
        .accessibilityLabel(help)
    }
}

/// Clic = hablar; arrastrar = mover la burbuja.
struct Handle: NSViewRepresentable {
    let onClick: () -> Void

    final class View: NSView {
        var onClick: () -> Void = {}
        private var start = NSPoint.zero
        private var origin = NSPoint.zero
        private var dragged = false
        override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }
        override func mouseDown(with event: NSEvent) {
            start = NSEvent.mouseLocation
            origin = window?.frame.origin ?? .zero
            dragged = false
        }
        override func mouseDragged(with event: NSEvent) {
            let now = NSEvent.mouseLocation
            let dx = now.x - start.x, dy = now.y - start.y
            if abs(dx) + abs(dy) > 4 { dragged = true }
            if dragged { window?.setFrameOrigin(NSPoint(x: origin.x + dx, y: origin.y + dy)) }
        }
        override func mouseUp(with event: NSEvent) { if !dragged { onClick() } }
    }

    func makeNSView(context: Context) -> View { View() }
    func updateNSView(_ view: View, context: Context) { view.onClick = onClick }
}

/// Campo de texto que toma el foco al aparecer.
struct CommandField: NSViewRepresentable {
    @Binding var text: String
    let onSubmit: () -> Void

    final class Coordinator: NSObject, NSTextFieldDelegate {
        var parent: CommandField
        init(_ parent: CommandField) { self.parent = parent }
        func controlTextDidChange(_ note: Notification) {
            parent.text = (note.object as? NSTextField)?.stringValue ?? ""
        }
        func control(_ control: NSControl, textView: NSTextView, doCommandBy selector: Selector) -> Bool {
            if selector == #selector(NSResponder.insertNewline(_:)) { parent.onSubmit(); return true }
            return false
        }
    }

    func makeCoordinator() -> Coordinator { Coordinator(self) }

    func makeNSView(context: Context) -> NSTextField {
        let field = NSTextField()
        field.placeholderString = "¿Qué hago en tu Mac?"
        field.isBordered = false
        field.drawsBackground = false
        field.focusRingType = .none
        field.font = .systemFont(ofSize: 14)
        field.delegate = context.coordinator
        DispatchQueue.main.async { field.window?.makeKey(); field.window?.makeFirstResponder(field) }
        return field
    }

    func updateNSView(_ field: NSTextField, context: Context) {
        context.coordinator.parent = self
        if field.stringValue != text { field.stringValue = text }
    }
}

private extension View {
    func glass(_ radius: CGFloat) -> some View {
        background(.regularMaterial, in: RoundedRectangle(cornerRadius: radius, style: .continuous))
            .overlay(RoundedRectangle(cornerRadius: radius, style: .continuous).strokeBorder(.white.opacity(0.18)))
    }
}

struct OverlayView: View {
    @ObservedObject var agent: Agent
    @ObservedObject var voice: Voice
    @ObservedObject var state: OverlayState
    let actions: OverlayActions

    var body: some View {
        VStack(alignment: .trailing, spacing: 6) {
            Orb(listening: voice.listening, working: agent.running && agent.pending == nil, level: voice.level)
                .overlay(Handle(onClick: actions.talk))
            Controls(muted: state.muted, mute: actions.mute, type: actions.type)
            if voice.listening {
                pill("Escuchando", icon: "stop.fill", action: actions.stop)
                if !state.draft.isEmpty { bubble(state.draft) }
                else if state.showResult, let last = agent.log.last { bubble(last) }
            } else if let pending = agent.pending {
                confirmation(pending)
            } else if agent.running {
                pill("Trabajando", icon: "stop.fill", action: actions.stop)
                if agent.log.count > 1, let last = agent.log.last { bubble(last) }
            } else if state.typing {
                composer
            } else if state.showResult, let last = agent.log.last {
                bubble(last)
            }
        }
        .padding(8)
        .frame(width: 320, alignment: .trailing)
        .fixedSize(horizontal: false, vertical: true)
        .background(GeometryReader { geometry in
            Color.clear
                .onAppear { actions.resized(geometry.size) }
                .onChange(of: geometry.size) { _, size in actions.resized(size) }
        })
        .frame(maxHeight: .infinity, alignment: .top)
    }

    private func pill(_ title: String, icon: String, action: @escaping () -> Void) -> some View {
        HStack(spacing: 8) {
            Text(title).font(.system(size: 13, weight: .semibold))
            Button(action: action) {
                Image(systemName: icon).font(.system(size: 9, weight: .bold))
                    .foregroundStyle(.black)
                    .frame(width: 22, height: 22)
                    .background(.white, in: Circle())
            }.buttonStyle(.plain)
        }
        .padding(.leading, 14).padding(.trailing, 5).padding(.vertical, 5)
        .glass(16)
    }

    private func bubble(_ text: String) -> some View {
        Text(text).font(.system(size: 13)).lineLimit(5)
            .padding(.horizontal, 12).padding(.vertical, 8)
            .glass(12)
    }

    private func confirmation(_ text: String) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            Text("¿Lo permites?").font(.system(size: 13, weight: .bold))
            Text(text).font(.system(size: 12)).lineLimit(10)
            HStack {
                Spacer()
                Button("No") { agent.resolve(false) }
                Button("Permitir") { agent.resolve(true) }.buttonStyle(.borderedProminent).tint(.orange)
            }
        }
        .padding(12).glass(14)
    }

    private var composer: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack {
                CommandField(text: $state.draft, onSubmit: actions.send).frame(height: 20)
                Button(action: actions.send) { Image(systemName: "arrow.up.circle.fill").font(.title2) }
                    .buttonStyle(.plain).foregroundStyle(.orange)
            }
            HStack(spacing: 6) {
                Picker("", selection: $state.model) {
                    Text("Haiku · rápido").tag("claude-haiku-5-5")
                    Text("Sonnet").tag("claude-sonnet-5-6")
                    Text("Opus · listo").tag("claude-opus-5-6")
                }.labelsHidden()
                Picker("", selection: $state.vision) {
                    Text("Ver: auto").tag("auto")
                    Text("Ver: siempre").tag("always")
                    Text("Ver: nunca").tag("never")
                }.labelsHidden()
                Button(action: actions.close) { Image(systemName: "xmark") }.buttonStyle(.plain)
            }.controlSize(.small)
        }
        .padding(12).glass(16)
    }
}
