# Planeo ✈️

Dile a tu Mac qué hacer, por voz o por texto, y Claude lo hace: abre apps, hace clic, escribe y usa atajos.

Proyecto independiente, inspirado en la idea de los agentes que manejan la computadora. No está afiliado a OpenAI ni a Anthropic.

Una burbuja flotante se queda encima de todo: otros escritorios, otras apps y pantalla completa.

> **Versión 0.5.0, experimental.** Versiones anteriores completaron cálculos sencillos en la Calculadora. El cursor propio no se ha probado dentro de una tarea, ni el botón de silencio con clics reales, ni la escucha continua, ni la vista de pantalla. Úsala mirando la pantalla.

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

- `⌥ Espacio` (o clic en el orbe): escucha. Se manda solo al dejar de hablar.
- Manos libres: al terminar vuelve a escucharte. Se apaga con ■, `Esc Esc`, el botón del micrófono, o diciendo "ya, gracias", "para" o "adiós". Mientras esté encendido, lo que oiga lo tomará como orden.
- `⌥ ⇧ Espacio` o el botón del teclado: escribir.
- Botón del micrófono, bajo el orbe: silenciarlo o activarlo. Silenciado (rojo), Planeo no escucha.
- El orbe es transparente mientras te escucha y oscuro cuando actúa o está en reposo.
- Arrastra el orbe para moverlo.
- `Esc Esc` o ■ lo detienen.
- Planeo tiene su propio cursor naranja, para que veas a dónde va. Casi siempre pulsa sin mover tu mouse; cuando no puede, lo usa un instante y lo regresa.
- **Modelo:** Haiku (rápido, el normal), Sonnet u Opus.
- **Ver:** *auto* solo captura la pantalla cuando hace falta, que es lo más rápido; *siempre* o *nunca*.

Las apps se abren con `⌘ Espacio`, su nombre y Enter. "Abre Safari" y órdenes así no consultan al modelo. Claude se queda encendido en segundo plano para no perder tiempo al arrancar.

## Seguridad y privacidad

- Pide permiso antes de lo que el modelo marque como riesgoso, y siempre ante botones como Enviar, Borrar o Pagar, `⌘⌫`, Return en apps de mensajes y escribir en una terminal.
- No escribe en campos de contraseña.
- No abre puertos ni acepta órdenes de otros equipos o programas. Las versiones 0.1.0 y 0.2.0 sí aceptaban órdenes de otros programas de tu Mac (`--run`): no las uses.
- Estos candados no son infalibles: un clic por coordenadas depende de que el modelo avise. No la dejes sola con cosas delicadas.
- En cada paso se envían a Claude los textos de la ventana activa y, cuando toca según **Ver**, una captura de la pantalla principal.

## Desarrollo

Los modos de terminal (`--plan`, `--run`) solo existen en compilaciones de desarrollo, no en la app.

```bash
swift run Planeo --selftest
```

## Licencia

MIT
