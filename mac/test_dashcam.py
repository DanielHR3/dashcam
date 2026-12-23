import json, os, subprocess, tempfile, unittest
from pathlib import Path
import dashcam as d
from camara import Camara


def video(p, seg, fecha):
    p.parent.mkdir(parents=True, exist_ok=True)
    subprocess.run(["ffmpeg", "-v", "error", "-y", "-f", "lavfi", "-i", f"testsrc=s=640x480:r=30:d={seg}", "-f", "lavfi", "-i",
                    f"sine=r=16000:d={seg}", "-c:v", "mjpeg", "-pix_fmt", "yuvj422p", "-c:a", "pcm_s16le", str(p)], check=True)
    t = d.datetime.strptime(fecha, "%Y-%m-%d %H:%M:%S").timestamp(); os.utime(p, (t, t))


class T(unittest.TestCase):
    def test_respaldo(self):
        with tempfile.TemporaryDirectory() as t:
            sd, dr = Path(t) / "sd", Path(t) / "dr"
            video(sd / "DCIM/MOVI0001.avi", 12, "2026-01-02 10:00:00")
            video(sd / "DCIM/MOVI10001.avi", 12, "2026-01-02 10:00:00")
            video(sd / "DCIM/MOVI0002.avi", 3, "2026-01-02 10:00:04")
            (sd / "DCIM/MOVI0003.avi").write_bytes(b"roto")
            antes = {p: p.read_bytes() for p in sd.rglob("*.avi")}
            r, f = d.respaldar(d.de_tarjeta(sd), dr, lambda c, _: c["ruta"])
            self.assertEqual((r["copiados"], r["cortos"], f), (2, 1, ["MOVI0003"]))
            e = json.loads((dr / "estado.json").read_text())
            self.assertEqual(e["dias"]["2026-01-02"]["series"], {"A": 1, "B": 1})
            self.assertEqual(e["cortes"], {"2026-01-02": 1})
            for m in dr.rglob("*.mp4"):
                self.assertEqual(d.sondear(m)["codec"], "h264")
            r, f = d.respaldar(d.de_tarjeta(sd), dr, lambda c, _: c["ruta"])
            self.assertEqual((r["copiados"], f), (0, ["MOVI0003"]))  # lo fallido se reintenta
            self.assertEqual(antes, {p: p.read_bytes() for p in sd.rglob("*.avi")})

    def test_comandos_peligrosos_bloqueados(self):
        c = Camara.__new__(Camara)
        for g, k, x in ((3, 8, b"\1\0"), (3, 7, b"\1\0"), (5, 0, b""), (4, 1, b"\x07\x02\0\0\1\0")):
            with self.assertRaises(ValueError): c._enviar(g, k, x)

    def test_lista_con_numeros_repetidos(self):
        def e(num, seg): return b"A" + num.to_bytes(2, "little") + bytes([26, 1, 2, 3, 4, seg]) + (50).to_bytes(4, "little")
        tandas = [b"\2" + e(1, 0) + e(2, 1), b"\1" + e(1, 9)]
        c = Camara.__new__(Camara)
        c.pedir = lambda g, k, x=b"": b"\3\0" if k == 2 else tandas.pop(0)
        self.assertEqual([f["num"] for f in c.archivos()], [1, 2, 1])


unittest.main()
