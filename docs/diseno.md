# Dashcam: diseño
**Para qué:** que los videos de la dashcam no se pierdan cuando se llena la tarjeta, y saber si grabó bien.

**Piezas**
- `mac/dashcam.py`: copia lo nuevo desde la microSD (o por WiFi) a una carpeta privada de Google Drive, en MP4, por día. Lee y cambia el ajuste de bucle.
- PWA en GitHub Pages: guía, estado del respaldo y reproductor. Es pública: no lleva videos, ubicación, claves ni nombres de red.

**Reglas:** nunca borra ni formatea la tarjeta, no toca el firmware y no cambia el WiFi de la Mac por su cuenta.

**Alternativas descartadas:** PWA que controle la cámara (el navegador no puede abrir sockets TCP); app nativa de iPhone (requiere cuenta de desarrollador y ya existe Viidure).
