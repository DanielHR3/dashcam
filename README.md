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

Abre `ios/Dashcam.xcodeproj` en Xcode, elige tu equipo en Signing & Capabilities y ejecútala. No formatea la tarjeta ni toca el firmware.

El borrado de un video se comprobó con una cámara real; el de varios, con una simulada.
