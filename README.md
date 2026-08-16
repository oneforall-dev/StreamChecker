# Stream Pulse para JW Stream

Panel flotante para Brave/Chrome que muestra la salud real de una transmisión WebRTC en `stream.jw.org`. Resume bitrate, FPS, latencia, pérdida de paquetes, CPU, RAM, Ethernet, GPU, codificación, NACK, PLI, FIR, retransmisiones y señales preventivas.

No contiene datos de demostración. Las cifras provienen de `RTCPeerConnection.getStats()`, del navegador y del monitor local de Windows.

## Funciones principales

- Semáforos individuales y salud general en directo.
- Calificación acumulada de 1 a 5 estrellas durante la transmisión.
- Vista Transmisor y vista Receptor.
- Receptor con métricas WebRTC o equivalentes HTTP: descarga estimada, variación, descargas lentas y reserva de reproducción.
- Detección de frames detenidos, congelamientos y pantalla negra visible en el receptor.
- Análisis pasivo de audio en el receptor: dBFS, LUFS momentáneo estimado, clipping y posibles interrupciones.
- Historial local de incidentes.
- Informe HTML descargable al final de la sesión con mínimos, promedios, máximos, eventos, análisis y recomendaciones.
- Panel flotante, movible, redimensionable y plegable.
- Alertas opcionales por Telegram:
  - 🟢 inicio de transmisión;
  - 🟡 60 segundos continuos en vigilancia;
  - 🔴 2 segundos continuos en estado crítico.
- Alerta del receptor cuando mantiene riesgo preventivo durante 10 segundos.
- No envía mensajes de recuperación.

## Requisitos

- Windows 10 u 11.
- Brave o Google Chrome de escritorio con soporte para extensiones Manifest V3.
- PowerShell incluido con Windows.
- Para Telegram: un bot creado con `@BotFather`.

> Chrome y Brave para Android normalmente no permiten instalar extensiones sin empaquetar. Para una tablet se necesita un navegador compatible con extensiones Chromium o una implementación diferente.

## Instalación rápida

1. Descarga o clona este repositorio.
2. Ejecuta `INSTALAR-O-ACTUALIZAR.bat`.
3. Abre `brave://extensions` o `chrome://extensions`.
4. Activa **Modo desarrollador**.
5. Pulsa **Cargar extensión sin empaquetar**.
6. Selecciona `%LOCALAPPDATA%\StreamPulse\Extension`.
7. Inicia el monitor con `INICIAR-MONITOR-WINDOWS.bat`.
8. Abre una reunión de `stream.jw.org` y recarga la pestaña.

`ABRIR-REUNION.bat` y `ABRIR-BRAVE-MONITOREADO.bat` solicitan la URL de la reunión al ejecutarse. El repositorio no incluye enlaces privados.

## Configurar Telegram con BotFather

### 1. Crear el bot

1. Abre Telegram y entra al chat oficial [`@BotFather`](https://t.me/BotFather).
2. Envía `/newbot`.
3. Escribe un nombre visible para el bot.
4. Escribe un nombre de usuario que termine en `bot`, por ejemplo `mi_stream_alertas_bot`.
5. BotFather entregará un **token**. Trátalo como una contraseña: no lo publiques ni lo subas a GitHub.

Para permitir que el bot entre a grupos:

1. En BotFather usa `/mybots`.
2. Selecciona el bot.
3. Entra en **Bot Settings → Allow Groups**.
4. Confirma que los grupos estén habilitados.

### 2. Preparar un chat privado

1. Abre el bot recién creado.
2. Pulsa **Iniciar** o envía `/start`.
3. Obtén el `chat_id` siguiendo la sección «Obtener el chat_id».

### 3. Preparar un grupo

1. Abre el grupo de Telegram.
2. Entra en **Miembros → Añadir miembro**.
3. Añade `@nombre_de_tu_bot` como miembro normal. No necesita ser administrador.
4. Dentro del grupo envía `/start@nombre_de_tu_bot`.
5. Obtén el `chat_id` siguiendo la sección siguiente. Los identificadores de grupo suelen ser negativos.

El texto «no tiene acceso a los mensajes» es normal cuando el modo privacidad está activo. Stream Pulse solo necesita que el bot pueda enviar mensajes.

### 4. Obtener el chat_id con la API oficial

Después de enviar `/start`, abre PowerShell y ejecuta:

```powershell
$token = Read-Host "Token entregado por BotFather"
$updates = Invoke-RestMethod "https://api.telegram.org/bot$token/getUpdates"
$updates.result.message.chat | Select-Object id,type,title,username,first_name
```

Busca el chat privado o grupo deseado y copia su valor `id` completo, incluido el signo negativo si aparece.

### 5. Guardar los datos en Stream Pulse

1. Abre el panel de Stream Pulse.
2. Despliega **Notificaciones Telegram**.
3. Activa **Enviar alertas por Telegram**.
4. Pega el token del bot.
5. Pega el `chat_id`.
6. Pulsa **Guardar cambios**.
7. Pulsa **Enviar prueba**.

El token se guarda únicamente en:

```text
%LOCALAPPDATA%\StreamPulse\notificaciones.json
```

La extensión nunca devuelve ni muestra el token ya guardado. Si el campo de token se deja vacío al guardar, conserva el token existente.

## Seguridad y privacidad

- Este repositorio no contiene tokens, `chat_id`, URLs de reuniones ni datos personales predeterminados.
- No subas `notificaciones.json` a GitHub.
- Si un token se expone, revócalo o genéralo nuevamente desde BotFather.
- Las estadísticas y el historial permanecen en el equipo, salvo los textos de alerta enviados a Telegram.
- El monitor solo escucha en `127.0.0.1:43781`.

## Archivos importantes

- `manifest.json`: configuración Manifest V3.
- `page-hook.js`: captura estadísticas WebRTC dentro de la página.
- `content.js`: interfaz flotante.
- `session-report.js`: registro acumulado e informe HTML descargable.
- `background.js`: coordinación entre pestaña, sistema y monitor.
- `windows-monitor.ps1`: CPU, red, GPU y notificaciones Telegram.
- `webrtc-internals-monitor.ps1`: integración opcional con `brave://webrtc-internals`.

## Solución de problemas

### La extensión dice que fue actualizada

Recarga la extensión desde `brave://extensions` y después pulsa `Ctrl+R` en la reunión.

### No aparecen datos de Windows

Ejecuta `INICIAR-MONITOR-WINDOWS.bat` y confirma que ningún firewall bloquee el puerto local `43781`.

### Telegram no envía

1. Abre **Notificaciones Telegram**.
2. Comprueba que esté activado.
3. Revisa token y `chat_id`.
4. Pulsa **Enviar prueba**.
5. En un grupo, confirma que el bot todavía sea miembro.

### `CHAT_ID_INVALID`

No agregues inicialmente el bot desde la sección de administradores. Añádelo desde **Miembros → Añadir miembro**, envía un comando dentro del grupo y vuelve a consultar `getUpdates`.

## Aviso

La predicción es técnica y reduce el tiempo de reacción, pero no garantiza anticipar todos los casos de pantalla negra. Siempre conviene confirmar visualmente con un receptor remoto.
