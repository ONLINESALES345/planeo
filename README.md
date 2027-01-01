# Planeo ✈️

Dile a tu Mac qué hacer, por voz o por texto, y Claude lo hace: abre apps, hace clic, escribe y usa atajos.

Proyecto independiente, inspirado en la idea de los agentes que manejan la computadora. No está afiliado a OpenAI ni a Anthropic.

> **Versión 0.1.0, experimental.** Solo se ha probado de principio a fin con una tarea sencilla (una multiplicación en la Calculadora, sin captura de pantalla). La voz y la vista de pantalla aún no se han probado. Úsala mirando la pantalla.

## Requisitos

- Mac con Apple Silicon y macOS 14 o posterior
- [Claude Code](https://code.claude.com/docs) instalado y con sesión iniciada (`claude auth login`). No necesitas API key; el uso cuenta contra tu plan.

## Instalar

Descarga `Planeo.zip` de [Releases](../../releases/latest), descomprímelo y mueve `Planeo.app` a Aplicaciones. Como no está notarizada por Apple, macOS la bloqueará la primera vez: **Ajustes del Sistema → Privacidad y seguridad → Abrir de todos modos**.

O compílala tú (basta con las Command Line Tools):

```bash
git clone https://github.com/ONLINESALES345/planeo.git
cd planeo && ./scripts/build-app.sh && open dist/Planeo.app
```

Al abrirla, dale **Accesibilidad** y **Grabación de pantalla**, y ciérrala y ábrela otra vez. El micrófono y el dictado se piden al usar la voz.

## Usar

- `⌥ Espacio` abre el panel.
- Escribe la tarea o toca el micrófono.
- `Esc Esc` o **Parar** la detienen.
- Elige modelo: Opus (más listo), Sonnet o Haiku (más rápido).

## Seguridad y privacidad

- Pide permiso antes de lo que el modelo marque como riesgoso, y siempre ante botones como Enviar, Borrar o Pagar, `⌘⌫`, Return en apps de mensajes y escribir en una terminal.
- No escribe en campos de contraseña.
- Estos candados no son infalibles: un clic por coordenadas depende de que el modelo avise. No la dejes sola con cosas delicadas.
- En cada paso se envían a Claude los textos de la ventana activa y, si **Ver pantalla** está encendido, una captura de la pantalla principal.

## Terminal

```bash
dist/Planeo.app/Contents/MacOS/Planeo --selftest
```

```bash
dist/Planeo.app/Contents/MacOS/Planeo --plan "abre la Calculadora"
```

## Licencia

MIT
