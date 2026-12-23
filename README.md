# Dashcam

Respaldo y guía para dashcams WiFi con chip Generalplus (las que usan Viidure o GoPlus Cam).

- **PWA:** estado del respaldo, reproductor y guía. No sube ni guarda videos.
- **Mac:** `mac/Respaldar.command` copia lo nuevo de la microSD a la carpeta `Dashcam` de Google Drive, en MP4. Requiere `ffmpeg`, Python 3.10+ y Google Drive para escritorio.

Con la Mac conectada al WiFi de la cámara:

    python3 mac/dashcam.py estado
    python3 mac/dashcam.py bucle 3
    python3 mac/dashcam.py respaldar --wifi --max 10

Nunca borra ni formatea la tarjeta. Pruebas: `cd mac && python3 test_dashcam.py`

Protocolo documentado gracias a [ActionCamWifi](https://github.com/coldoon11/ActionCamWifi) y [cammac-studio](https://github.com/henriqueCIC/cammac-studio).

Tipografía: [Overpass](https://github.com/RedHatOfficial/Overpass), licencia SIL OFL (`OFL.txt`).
