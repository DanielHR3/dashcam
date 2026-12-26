# Dashcam

Respaldo y guía para dashcams WiFi con chip Generalplus (las que usan Viidure o GoPlus Cam).

- **PWA:** estado del respaldo, reproductor y guía. No sube ni guarda videos.
- **Mac:** `mac/Respaldar.command` copia lo nuevo de la microSD a la carpeta `Dashcam` de Google Drive, en MP4. Requiere `ffmpeg`, Python 3.10+ y Google Drive para escritorio.

Con la Mac conectada al WiFi de la cámara:

    python3 mac/dashcam.py estado
    python3 mac/dashcam.py bucle 3
    python3 mac/dashcam.py respaldar --wifi --max 10

Estos scripts nunca borran ni formatean la tarjeta. Pruebas: `cd mac && python3 test_dashcam.py`

Protocolo documentado gracias a [ActionCamWifi](https://github.com/coldoon11/ActionCamWifi) y [cammac-studio](https://github.com/henriqueCIC/cammac-studio).

Tipografía: [Overpass](https://github.com/RedHatOfficial/Overpass), licencia SIL OFL (`OFL.txt`).

## App de iPhone y iPad (`ios/`)

- Video en vivo por el WiFi de la cámara, con ventana flotante para verlo encima de Waze.
- **Tarjeta:** espacio usado y borrado de videos viejos. Antes de permitir más de uno, borra un solo video y comprueba que faltó ese y ningún otro. La limpieza semanal es opcional, borra lo de más de 7 días y respeta los protegidos. Lo borrado no se recupera.

- **Grabación:** contador y aviso si se detiene. Si la app se cerró mientras usaba la tarjeta, vuelve a poner a grabar la cámara.
- **Velocímetro:** por GPS, también en la ventana flotante. No guarda ni envía la ubicación.
- **Estéreo:** cortes de Bluetooth, prueba de bocinas y lista de ajustes para un Pioneer MVH-S325BT.
- **Claude:** botón que abre Claude Code con la cámara flotando encima.

Abre `ios/Dashcam.xcodeproj` en Xcode, elige tu equipo en Signing & Capabilities y ejecútala. No formatea la tarjeta ni toca el firmware.

El borrado de un video se comprobó con una cámara real; el de varios, con una simulada.

Pruebas de la lógica en la Mac, con una cámara simulada: `ios/Pruebas/correr.sh`

## Estéreo Pioneer (`estereo/`), experimental

Programa para la Mac que lee el modelo, el tono, el loudness y el detalle con el protocolo de Smart Sync, y puede cambiar esos tres ajustes y regresarlos. **Solo probado contra un estéreo simulado.** No toca el firmware.

    estereo/compilar.sh
    estereo/estereo leer
    estereo/estereo cambiar tono "Natural"

Cómo está armado: [docs/estereo-arquitectura.md](docs/estereo-arquitectura.md). Pruebas: `swift test --package-path estereo`

Escrito desde cero a partir de las notas de [SBH-10BT-auto](https://github.com/Jbasilious/SBH-10BT-auto). No está afiliado a Pioneer.

## Cámara propia (`propia/`), experimental

Simulación en la Mac de una cámara propia con [MediaMTX](https://github.com/bluenviron/mediamtx). Descarga aparte el programa `mediamtx` en esa carpeta, crea ahí la carpeta `t` y ejecuta `python3 prueba.py`. Requiere `ffmpeg`.
