"""Cliente WiFi para dashcams Generalplus (GPSOCKET, puerto 8081). No incluye borrar, formatear ni firmware."""
import os, socket, struct

PERMITIDOS = {(0, 0), (0, 1), (0, 5), (1, 0), (3, 2), (3, 3), (3, 5), (4, 0), (4, 1)}
BUCLE = 0x03


class Camara:
    def __init__(self, host="192.168.100.1", puerto=8081, espera=12):
        self.s = socket.create_connection((host, puerto), 4)
        self.s.settimeout(espera)
        try:
            self.pedir(0, 5, os.urandom(4))
        except RuntimeError:
            pass  # algunas versiones no piden autenticación

    def __enter__(self): return self
    def __exit__(self, *_): self.s.close()

    def _leer(self, n):
        b = b""
        while len(b) < n:
            c = self.s.recv(n - len(b))
            if not c:
                raise ConnectionError("la cámara cerró la conexión")
            b += c
        return b

    def _enviar(self, g, c, datos=b""):
        if (g, c) not in PERMITIDOS or ((g, c) == (4, 1) and datos[:4] != struct.pack("<I", BUCLE)):
            raise ValueError("comando no permitido")
        self.s.sendall(b"GPSOCKET" + struct.pack("<HBB", 1, g, c) + datos)

    def _recibir(self, g, c):
        while True:
            h = self._leer(8)
            while h != b"GPSOCKET":
                h = h[1:] + self._leer(1)
            tipo, a, b = struct.unpack("<HBB", self._leer(4))
            n = struct.unpack("<H", self._leer(2))[0] if tipo in (2, 3) else 0
            datos = self._leer(n) if tipo == 2 and n else b""
            if (a, b) != (g, c):
                continue
            if tipo == 3:
                raise RuntimeError(f"la cámara rechazó el comando (0x{n:04x})")
            return datos

    def pedir(self, g, c, datos=b""):
        self._enviar(g, c, datos)
        return self._recibir(g, c)

    def estado(self):
        r = self.pedir(0, 1)
        return {"grabando": r[1] == 3, "segundos": struct.unpack("<I", r[5:9])[0] if len(r) >= 9 else 0}

    def bucle(self, minutos=None):
        if minutos is not None:
            if minutos not in (1, 2, 3):
                raise ValueError("el bucle solo acepta 1, 2 o 3 minutos")
            self.pedir(4, 1, struct.pack("<IB", BUCLE, 1) + bytes([minutos]))
        return self.pedir(4, 0, struct.pack("<I", BUCLE))[0]

    def grabar(self):
        if not self.estado()["grabando"]:
            self.pedir(1, 0)

    def modo(self, reproducir):
        self.pedir(0, 0, b"\x02" if reproducir else b"\x00")

    def archivos(self):
        n = struct.unpack("<H", self.pedir(3, 2)[:2])[0]
        r, ultimo, primero, vistos = {}, 0, 1, 0
        while vistos < n:  # pedir de más deja muda a la cámara
            d = self.pedir(3, 3, struct.pack("<BH", primero, ultimo))
            if not d or not d[0]:
                break
            ancho, antes = (len(d) - 1) // d[0], len(r)
            vistos += d[0]
            for j in range(d[0]):
                e = d[1 + j * ancho:1 + (j + 1) * ancho]
                ultimo = struct.unpack("<H", e[1:3])[0]
                clip = {"tipo": chr(e[0]), "num": ultimo, "kb": struct.unpack("<I", e[9:13])[0],
                                     "fecha": "20%02d-%02d-%02d %02d:%02d:%02d" % tuple(e[3:9])}
                r[(e[0], ultimo, clip["fecha"])] = clip
            primero = 0
            if len(r) == antes:
                break
        return list(r.values())

    def bajar(self, num, destino):
        self._enviar(3, 5, struct.pack("<H", num))
        with open(destino, "wb") as f:
            while d := self._recibir(3, 5):
                f.write(d)
