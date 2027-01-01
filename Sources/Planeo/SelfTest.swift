import Foundation

/// Pruebas sin permisos ni red: `Planeo --selftest`.
enum SelfTest {
    static func run() -> Int32 {
        var failed = 0
        func check(_ name: String, _ ok: Bool) {
            print("\(ok ? "✓" : "✗") \(name)")
            if !ok { failed += 1 }
        }
        let fenced = "```json\n{\"say\":\"hola\",\"actions\":[{\"type\":\"click\",\"element\":3}],\"done\":false}\n```"
        check("lee JSON dentro de bloque de código", (try? Plan.parse(fenced))?.actions.first?.element == 3)
        check("rechaza texto sin JSON", (try? Plan.parse("no sé")) == nil)
        check("cmd+l", Input.parse("cmd+l")?.0 == 37 && Input.parse("cmd+l")?.1 == .maskCommand)
        check("tecla desconocida", Input.parse("cmd+banana") == nil)

        func asks(_ json: String, label: String? = nil, bundle: String = "com.apple.finder") -> Bool {
            let action = try! JSONDecoder().decode(Action.self, from: Data(json.utf8))
            return Safety.needsConfirmation(action, label: label, bundle: bundle)
        }
        check("pide permiso para Enviar", asks(#"{"type":"click"}"#, label: "Enviar mensaje"))
        check("no confunde 'Postal' con 'post'", !asks(#"{"type":"click"}"#, label: "Código postal"))
        check("pide permiso para cmd+delete", asks(#"{"type":"key","keys":"cmd+delete"}"#))
        check("pide permiso para return en Mensajes",
              asks(#"{"type":"key","keys":"return"}"#, bundle: "com.apple.MobileSMS"))
        check("pide permiso para escribir en Terminal",
              asks(#"{"type":"type","text":"ls"}"#, bundle: "com.apple.Terminal"))
        check("return normal no pregunta", !asks(#"{"type":"key","keys":"return"}"#))
        check("atajo: abre Safari", Fast.appName(in: "Abre Safari.") == "Safari")
        check("atajo: no aplica a tareas largas", Fast.appName(in: "abre Notas y escribe hola") == nil)
        check("atajo: encuentra la Calculadora", Fast.find("Calculator") != nil)
        check("despedida: 'Ya, gracias.'", Conversation.isGoodbye("Ya, gracias."))
        check("una orden no es despedida", !Conversation.isGoodbye("para Juan escribe hola"))
        return failed == 0 ? 0 : 1
    }
}
