import AppKit
import Carbon.HIToolbox
import Combine
import SwiftUI

/// Ventana transparente que flota sobre todo, en todos los escritorios y en pantalla completa,
/// sin quitarle el foco a la app que estás usando.
final class Panel: NSPanel {
    var acceptsKeys = true
    override var canBecomeKey: Bool { acceptsKeys }
    override var canBecomeMain: Bool { false }
}

/// Los botones responden al primer clic aunque Planeo no sea la app activa.
final class FirstClickHost<Content: View>: NSHostingView<Content> {
    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }
}

@MainActor
final class AppDelegate: NSObject, NSApplicationDelegate {
    let agent = Agent()
    let voice = Voice()
    let state = OverlayState()
    private var panel: Panel!
    private var status: NSStatusItem!
    private var watchers: [Any] = []
    private var lastEscape = Date.distantPast
    private var cancellables: Set<AnyCancellable> = []
    private var hideResult: Task<Void, Never>?
    private var conversation = false          // manos libres encendido
    private var listenStart = Date.distantPast
    private var quickFailures = 0

    func applicationDidFinishLaunching(_ notification: Notification) {
        var actions = OverlayActions()
        actions.talk = { [weak self] in self?.talk() }
        actions.type = { [weak self] in self?.type() }
        actions.send = { [weak self] in self?.send() }
        actions.close = { [weak self] in self?.state.typing = false }
        actions.mute = { [weak self] in self?.toggleMute() }
        actions.stop = { [weak self] in self?.stopAll() }
        actions.resized = { [weak self] size in DispatchQueue.main.async { self?.fit(size) } }

        panel = Panel(contentRect: NSRect(x: 0, y: 0, width: 320, height: 96),
                      styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: false)
        panel.isOpaque = false
        panel.backgroundColor = .clear
        panel.hasShadow = false
        panel.level = .statusBar
        panel.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .stationary, .ignoresCycle]
        panel.isReleasedWhenClosed = false
        panel.hidesOnDeactivate = false
        let host = FirstClickHost(rootView: OverlayView(agent: agent, voice: voice, state: state, actions: actions))
        host.sizingOptions = []
        panel.contentView = host
        if let screen = NSScreen.main?.visibleFrame {
            panel.setFrameTopLeftPoint(NSPoint(x: screen.maxX - 328, y: screen.maxY - 8))
        }

        // Mientras trabaja no acepta teclado: lo que escribe va a tu app.
        agent.$running.removeDuplicates().dropFirst().sink { [weak self] running in
            guard let self else { return }
            self.panel.acceptsKeys = !running
            self.hideResult?.cancel()
            if running {
                self.state.typing = false
                self.state.showResult = false
                if self.panel.isKeyWindow { self.panel.orderOut(nil); self.panel.orderFrontRegardless() }
            } else {
                self.state.showResult = true
                self.hideResult = Task {
                    try? await Task.sleep(nanoseconds: 9_000_000_000)
                    if !Task.isCancelled { self.state.showResult = false }
                }
                self.resumeListening()
            }
        }.store(in: &cancellables)

        status = NSStatusBar.system.statusItem(withLength: NSStatusItem.squareLength)
        status.button?.image = NSImage(systemSymbolName: "paperplane.fill", accessibilityDescription: "Planeo")
        let menu = NSMenu()
        menu.addItem(withTitle: "Hablar  (⌥Espacio)", action: #selector(talkFromMenu), keyEquivalent: "").target = self
        menu.addItem(withTitle: "Escribir  (⌥⇧Espacio)", action: #selector(typeFromMenu), keyEquivalent: "").target = self
        menu.addItem(withTitle: "Mostrar u ocultar", action: #selector(toggleVisible), keyEquivalent: "").target = self
        menu.addItem(.separator())
        menu.addItem(withTitle: "Salir", action: #selector(NSApplication.terminate(_:)), keyEquivalent: "q")
        status.menu = menu

        NSWorkspace.shared.notificationCenter.addObserver(
            forName: NSWorkspace.didActivateApplicationNotification, object: nil, queue: .main) { [weak self] note in
            let app = note.userInfo?[NSWorkspace.applicationUserInfoKey] as? NSRunningApplication
            MainActor.assumeIsolated {
                if let app, app.processIdentifier != ProcessInfo.processInfo.processIdentifier {
                    self?.agent.lastApp = app
                }
            }
        }
        agent.lastApp = NSWorkspace.shared.frontmostApplication

        registerHotKeys()
        let escape: (NSEvent) -> Void = { [weak self] event in
            guard event.keyCode == 53,
                  event.cgEvent?.getIntegerValueField(.eventSourceUserData) != Input.mark else { return }
            MainActor.assumeIsolated {
                guard let self else { return }
                if Date().timeIntervalSince(self.lastEscape) < 0.6 {
                    self.stopAll()
                }
                self.lastEscape = Date()
            }
        }
        if let global = NSEvent.addGlobalMonitorForEvents(matching: .keyDown, handler: escape) { watchers.append(global) }
        if let local = NSEvent.addLocalMonitorForEvents(matching: .keyDown, handler: { escape($0); return $0 }) {
            watchers.append(local)
        }

        // Muestra los diálogos de permisos la primera vez.
        AXIsProcessTrustedWithOptions(["AXTrustedCheckOptionPrompt": true] as CFDictionary)
        if !CGPreflightScreenCaptureAccess() { CGRequestScreenCaptureAccess() }
        agent.prepare(model: state.model)   // Claude queda encendido: la primera tarea no espera el arranque.
        panel.orderFrontRegardless()
    }

    /// La ventana mide lo que mide su contenido (para no tapar clics), anclada arriba a la derecha.
    private func fit(_ size: CGSize) {
        let frame = panel.frame
        guard size.height > 0, abs(size.height - frame.height) > 0.5 else { return }
        panel.setFrame(NSRect(x: frame.minX, y: frame.maxY - size.height, width: frame.width, height: size.height),
                       display: true)
    }

    /// Empieza a escuchar; si ya escucha, manda lo que oyó; si está trabajando, para.
    private func talk() {
        if agent.running { stopAll(); return }
        panel.orderFrontRegardless()
        if state.muted { flash("Micrófono silenciado. Toca el botón rojo para activarlo."); return }
        if voice.listening {
            if state.draft.isEmpty { stopAll() } else { listen() }   // listen() con el micro abierto = enviar ya
            return
        }
        conversation = true
        quickFailures = 0
        state.typing = false
        state.showResult = false
        listen()
    }

    private func listen() {
        if !voice.listening { state.draft = ""; listenStart = Date() }
        voice.toggle(
            onText: { [weak self] in self?.state.draft = $0; self?.quickFailures = 0 },
            onDone: { [weak self] text in
                guard let self else { return }
                self.state.draft = text
                if Conversation.isGoodbye(text) { self.stopAll(); self.flash("Dejé de escuchar.") }
                else { self.send() }
            },
            onError: { [weak self] in self?.conversation = false; self?.flash($0) },
            onSilence: { [weak self] in
                guard let self else { return }
                // Si el dictado se corta al instante varias veces, no reintentar sin fin.
                self.quickFailures = Date().timeIntervalSince(self.listenStart) < 1.5 ? self.quickFailures + 1 : 0
                if self.quickFailures >= 3 { self.conversation = false; self.flash("El dictado no está respondiendo.") }
                else { self.resumeListening() }
            })
    }

    /// Vuelve a abrir el micrófono si la conversación sigue.
    private func resumeListening() {
        Task { @MainActor [weak self] in
            try? await Task.sleep(nanoseconds: 300_000_000)
            guard let self, self.conversation, !self.state.muted, !self.state.typing,
                  !self.agent.running, !self.voice.listening else { return }
            self.listen()
        }
    }

    /// ■, Esc Esc o una despedida: se acaba todo.
    private func stopAll() {
        conversation = false
        agent.stop()
        voice.cancel()
        state.typing = false
    }

    private func toggleMute() {
        state.muted.toggle()
        if state.muted { voice.cancel() }     // lo que se estaba oyendo se descarta
        if !agent.running { flash(state.muted ? "Micrófono silenciado." : "Micrófono activado.") }
        if !state.muted { resumeListening() }
    }

    /// Aviso corto en la burbuja.
    private func flash(_ message: String) {
        agent.show(message)
        state.typing = false
        state.showResult = true
        hideResult?.cancel()
        hideResult = Task {
            try? await Task.sleep(nanoseconds: 3_000_000_000)
            if !Task.isCancelled { state.showResult = false }
        }
    }

    private func type() {
        guard !agent.running else { return }
        conversation = false
        voice.cancel()
        state.draft = ""
        state.showResult = false
        state.typing = true
        panel.makeKeyAndOrderFront(nil)
    }

    private func send() {
        agent.model = state.model
        agent.vision = state.vision
        state.typing = false
        agent.start(state.draft)
    }

    @objc private func talkFromMenu() { talk() }
    @objc private func typeFromMenu() { type() }
    @objc private func toggleVisible() {
        if panel.isVisible { panel.orderOut(nil) } else { panel.orderFrontRegardless() }
    }

    private func registerHotKeys() {
        var spec = EventTypeSpec(eventClass: OSType(kEventClassKeyboard), eventKind: OSType(kEventHotKeyPressed))
        InstallEventHandler(GetApplicationEventTarget(), { _, event, pointer in
            var key = EventHotKeyID()
            GetEventParameter(event, EventParamName(kEventParamDirectObject), EventParamType(typeEventHotKeyID),
                              nil, MemoryLayout<EventHotKeyID>.size, nil, &key)
            let me = Unmanaged<AppDelegate>.fromOpaque(pointer!).takeUnretainedValue()
            let id = key.id
            MainActor.assumeIsolated { if id == 1 { me.talk() } else { me.type() } }
            return noErr
        }, 1, &spec, Unmanaged.passUnretained(self).toOpaque(), nil)
        for (id, modifiers) in [(UInt32(1), UInt32(optionKey)), (UInt32(2), UInt32(optionKey | shiftKey))] {
            var ref: EventHotKeyRef?
            RegisterEventHotKey(UInt32(kVK_Space), modifiers, EventHotKeyID(signature: OSType(Input.mark), id: id),
                                GetApplicationEventTarget(), 0, &ref)
        }
    }
}

@main
struct Main {
    @MainActor
    static func main() {
        signal(SIGPIPE, SIG_IGN)
        let args = CommandLine.arguments
        if args.contains("--selftest") { exit(SelfTest.run()) }
        let app = NSApplication.shared
        app.setActivationPolicy(.accessory)
        // Los modos de terminal solo existen al compilar para desarrollo (swift build). En la app instalada
        // cualquier programa podría usarlos para manejar tu Mac con los permisos de Planeo.
        #if DEBUG
        func value(_ flag: String) -> String? {
            guard let i = args.firstIndex(of: flag), args.count > i + 1 else { return nil }
            return args[i + 1]
        }
        let model = value("--model") ?? "claude-haiku-5-5"

        // Solo planear (no necesita permisos ni toca nada): Planeo --plan "tarea" [--model id]
        if let task = value("--plan") {
            do {
                let brain = try Brain(model: model)
                // --warm: espera como lo hace la app, con Claude ya encendido.
                if args.contains("--warm") { Thread.sleep(forTimeInterval: 4) }
                let start = Date()
                let plan = try brain.ask(text: "Tarea del usuario: \(task)\nPaso 1. App activa: Finder\nElementos: (ninguno)", jpeg: nil)
                print(plan.say)
                for action in plan.actions { print("-", action.type, action.name ?? action.keys ?? action.text ?? "") }
                print(String(format: "respuesta en %.2f s", Date().timeIntervalSince(start)))
                brain.stop()
                exit(0)
            } catch {
                print(error.localizedDescription)
                exit(1)
            }
        }

        if let path = value("--snapshot") { exit(Snapshot.write(to: path)) }
        // Prueba visual del cursor, sin permisos: Planeo --cursor-test
        if args.contains("--cursor-test") {
            Task { @MainActor in
                for point in [CGPoint(x: 300, y: 300), CGPoint(x: 900, y: 500), CGPoint(x: 600, y: 250)] {
                    await Cursor.shared.move(to: point)
                    try? await Task.sleep(nanoseconds: 1_200_000_000)
                }
                exit(0)
            }
            app.run()
        }
        // Modo terminal: Planeo --run "tarea" [--model id] [--no-screen]
        if let task = value("--run") {
            let agent = Agent()
            agent.terminalMode = true
            agent.model = model
            if args.contains("--no-screen") { agent.vision = "never" }
            agent.start(task)
            Task { @MainActor in
                while agent.running { try? await Task.sleep(nanoseconds: 100_000_000) }
                exit(agent.log.last == "Listo." ? 0 : 1)
            }
            app.run()
        }
        #endif
        let delegate = AppDelegate()
        app.delegate = delegate
        app.run()
    }
}
