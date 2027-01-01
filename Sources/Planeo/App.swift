import AppKit
import Carbon.HIToolbox
import Combine
import SwiftUI

/// Panel flotante que no roba el foco a la app que estás usando.
final class Panel: NSPanel {
    var acceptsKeys = true
    override var canBecomeKey: Bool { acceptsKeys }
}

@MainActor
final class AppDelegate: NSObject, NSApplicationDelegate {
    let agent = Agent()
    let voice = Voice()
    private var panel: Panel!
    private var status: NSStatusItem!
    private var watchers: [Any] = []
    private var lastEscape = Date.distantPast
    private var cancellable: AnyCancellable?

    func applicationDidFinishLaunching(_ notification: Notification) {
        panel = Panel(contentRect: NSRect(x: 0, y: 0, width: 420, height: 320),
                      styleMask: [.titled, .closable, .nonactivatingPanel, .fullSizeContentView],
                      backing: .buffered, defer: false)
        panel.titlebarAppearsTransparent = true
        panel.titleVisibility = .hidden
        panel.level = .floating
        panel.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary]
        panel.isReleasedWhenClosed = false
        panel.hidesOnDeactivate = false
        panel.contentView = NSHostingView(rootView: PanelView(agent: agent, voice: voice, draft: Draft()))
        if let screen = NSScreen.main?.visibleFrame {
            panel.setFrameOrigin(NSPoint(x: screen.maxX - 440, y: screen.minY + 20))
        }

        status = NSStatusBar.system.statusItem(withLength: NSStatusItem.squareLength)
        status.button?.image = NSImage(systemSymbolName: "paperplane.fill", accessibilityDescription: "Planeo")
        let menu = NSMenu()
        menu.addItem(withTitle: "Abrir Planeo", action: #selector(show), keyEquivalent: "").target = self
        menu.addItem(withTitle: "Salir", action: #selector(NSApplication.terminate(_:)), keyEquivalent: "q")
        status.menu = menu

        // Mientras trabaja, el panel no acepta teclado: lo que escribe va a tu app.
        cancellable = agent.$running.sink { [weak self] running in
            guard let self else { return }
            self.panel.acceptsKeys = !running
            if running, self.panel.isKeyWindow {
                self.panel.orderOut(nil)
                self.panel.orderFrontRegardless()
            }
        }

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

        registerHotKey()
        let escape: (NSEvent) -> Void = { [weak self] event in
            guard event.keyCode == 53,
                  event.cgEvent?.getIntegerValueField(.eventSourceUserData) != Input.mark else { return }
            MainActor.assumeIsolated {
                guard let self else { return }
                if Date().timeIntervalSince(self.lastEscape) < 0.6 { self.agent.stop() }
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
        show()
    }

    @objc func show() { panel.makeKeyAndOrderFront(nil) }

    private func registerHotKey() {
        var spec = EventTypeSpec(eventClass: OSType(kEventClassKeyboard), eventKind: OSType(kEventHotKeyPressed))
        InstallEventHandler(GetApplicationEventTarget(), { _, _, pointer in
            let me = Unmanaged<AppDelegate>.fromOpaque(pointer!).takeUnretainedValue()
            MainActor.assumeIsolated { me.show() }
            return noErr
        }, 1, &spec, Unmanaged.passUnretained(self).toOpaque(), nil)
        var ref: EventHotKeyRef?
        RegisterEventHotKey(UInt32(kVK_Space), UInt32(optionKey),
                            EventHotKeyID(signature: OSType(Input.mark), id: 1),
                            GetApplicationEventTarget(), 0, &ref)
    }
}

@main
struct Main {
    @MainActor
    static func main() {
        signal(SIGPIPE, SIG_IGN)
        let args = CommandLine.arguments
        if args.contains("--selftest") { exit(SelfTest.run()) }

        // Solo planear (no necesita permisos ni toca nada): Planeo --plan "tarea" [--model id]
        if let i = args.firstIndex(of: "--plan"), args.count > i + 1 {
            var model = "claude-opus-5-6"
            if let m = args.firstIndex(of: "--model"), args.count > m + 1 { model = args[m + 1] }
            do {
                let brain = try Brain(model: model)
                defer { brain.stop() }
                let plan = try brain.ask(text: "Tarea del usuario: \(args[i + 1])\nPaso 1. App activa: Finder\nElementos: (ninguno)", jpeg: nil)
                print(plan.say)
                for action in plan.actions { print("-", action.type, action.name ?? action.keys ?? action.text ?? "") }
                exit(0)
            } catch {
                print(error.localizedDescription)
                exit(1)
            }
        }

        let app = NSApplication.shared
        app.setActivationPolicy(.accessory)
        // Modo terminal: Planeo --run "tarea" [--model id] [--no-screen]
        if let i = args.firstIndex(of: "--run"), args.count > i + 1 {
            let agent = Agent()
            if let m = args.firstIndex(of: "--model"), args.count > m + 1 { agent.model = args[m + 1] }
            agent.sendScreenshot = !args.contains("--no-screen")
            agent.start(args[i + 1])
            Task { @MainActor in
                while agent.running { try? await Task.sleep(nanoseconds: 200_000_000) }
                exit(agent.log.last == "Listo." ? 0 : 1)
            }
            RunLoop.main.run()
        }
        let delegate = AppDelegate()
        app.delegate = delegate
        app.run()
    }
}
