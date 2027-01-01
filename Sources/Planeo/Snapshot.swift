import AppKit
import SwiftUI

/// Dibuja los estados de la burbuja a un PNG: `Planeo --snapshot ruta.png`. Para revisar el diseño.
@MainActor
enum Snapshot {
    static func write(to path: String) -> Int32 {
        let view = HStack(alignment: .top, spacing: 24) {
            Orb(listening: false, working: false, level: 0)
            VStack { Orb(listening: true, working: false, level: 0.5); label("Escuchando ■") }
            VStack { Orb(listening: false, working: false, level: 0); label("Trabajando ■") }
            CursorView()
            VStack { Orb(listening: false, working: false, level: 0); Controls(muted: false, mute: {}, type: {}) }
            VStack { Orb(listening: false, working: false, level: 0); Controls(muted: true, mute: {}, type: {}) }
        }
        .padding(24)
        .background(Color(white: 0.12))
        let renderer = ImageRenderer(content: view)
        renderer.scale = 2
        guard let image = renderer.cgImage,
              let png = NSBitmapImageRep(cgImage: image).representation(using: .png, properties: [:]),
              (try? png.write(to: URL(fileURLWithPath: path))) != nil else { return 1 }
        return 0
    }

    private static func label(_ text: String) -> some View {
        Text(text).font(.system(size: 13, weight: .semibold)).foregroundStyle(.white)
            .padding(.horizontal, 14).padding(.vertical, 8)
            .background(Color(white: 0.28), in: Capsule())
    }
}
