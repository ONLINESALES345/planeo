import SwiftUI

/// Texto del cuadro. (Sin @State para poder compilar solo con Command Line Tools.)
final class Draft: ObservableObject {
    @Published var goal = ""
}

struct PanelView: View {
    @ObservedObject var agent: Agent
    @ObservedObject var voice: Voice
    @ObservedObject var draft: Draft
    @AppStorage("model") private var model = "claude-opus-5-6"
    @AppStorage("screenshot") private var screenshot = true

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack {
                Image(systemName: "paperplane.fill").foregroundStyle(.teal)
                Text("Planeo").font(.headline)
                Spacer()
                Text("⌥Espacio").font(.caption).foregroundStyle(.secondary)
            }
            HStack {
                TextField("¿Qué hago en tu Mac?", text: $draft.goal)
                    .textFieldStyle(.roundedBorder)
                    .onSubmit(send)
                    .disabled(agent.running)
                Button {
                    voice.toggle(onText: { draft.goal = $0 }, onDone: { draft.goal = $0; send() },
                                 onError: { agent.log.append($0) })
                } label: { Image(systemName: voice.listening ? "waveform" : "mic.fill") }
                    .disabled(agent.running)
                if agent.running {
                    Button("Parar", role: .destructive) { agent.stop() }
                } else {
                    Button("Ir", action: send).tint(.teal).buttonStyle(.borderedProminent)
                }
            }
            if let pending = agent.pending {
                VStack(alignment: .leading, spacing: 8) {
                    Text("¿Lo permites?").font(.subheadline.bold())
                    Text(pending).font(.callout)
                    HStack {
                        Button("No") { agent.resolve(false) }
                        Button("Permitir") { agent.resolve(true) }.tint(.orange).buttonStyle(.borderedProminent)
                    }
                }
                .padding(10)
                .background(.orange.opacity(0.12), in: RoundedRectangle(cornerRadius: 8))
            }
            ScrollViewReader { proxy in
                ScrollView {
                    VStack(alignment: .leading, spacing: 4) {
                        ForEach(Array(agent.log.enumerated()), id: \.offset) { item in
                            Text(item.element).font(.callout).textSelection(.enabled).id(item.offset)
                        }
                    }.frame(maxWidth: .infinity, alignment: .leading)
                }
                .onChange(of: agent.log.count) { _, count in proxy.scrollTo(count - 1) }
            }
            HStack {
                Picker("", selection: $model) {
                    Text("Opus (más listo)").tag("claude-opus-5-6")
                    Text("Sonnet").tag("claude-sonnet-5-6")
                    Text("Haiku (más rápido)").tag("claude-haiku-5-5")
                }.labelsHidden().frame(width: 170)
                Toggle("Ver pantalla", isOn: $screenshot)
                Spacer()
                Text("Esc Esc = parar").font(.caption).foregroundStyle(.secondary)
            }.disabled(agent.running)
        }
        .padding(14)
        .frame(width: 420, height: 320)
    }

    private func send() {
        agent.model = model
        agent.sendScreenshot = screenshot
        agent.start(draft.goal)
    }
}
