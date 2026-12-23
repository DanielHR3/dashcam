#!/usr/bin/env python3
"""Respaldo de la dashcam a Google Drive.

  dashcam.py respaldar [--desde CARPETA]   copia lo nuevo de la microSD
  dashcam.py respaldar --wifi [--max N]    igual, por el WiFi de la cámara (lento)
  dashcam.py estado                        dice si graba y si se corta (WiFi)
  dashcam.py bucle [1|2|3]                 lee o cambia los minutos por clip (WiFi)

Para lo de WiFi, conecta antes la Mac a la red de la cámara. Nunca borra ni formatea la tarjeta.
"""
import argparse, collections, json, re, shutil, subprocess, sys, tempfile, time
from concurrent.futures import ThreadPoolExecutor
from datetime import datetime
from pathlib import Path
from camara import Camara

VIDEOS = {".avi", ".mov", ".mp4", ".ts"}
MIN_SEG, LIBRE_GB = 10, 20


def carpeta_drive():
    for base in sorted((Path.home() / "Library/CloudStorage").glob("GoogleDrive-*")):
        for n in ("Mi unidad", "My Drive"):
            if (base / n).is_dir():
                return base / n / "Dashcam"
    sys.exit("No encontré Google Drive en esta Mac. Usa --destino.")


def buscar_tarjeta():
    v = [d for d in Path("/Volumes").iterdir() if not d.is_symlink() and d.is_dir()
         and any((d / n).is_dir() for n in ("DCIM", "VIDEO", "Video", "MOVIE", "Movie"))]
    if len(v) != 1:
        sys.exit("No encontré la microSD." if not v else "Hay varias tarjetas; usa --desde.")
    return v[0]


def serie(num): return "B" if num >= 10000 else "A"


def sondear(p):
    r = subprocess.run(["ffprobe", "-v", "error", "-show_entries", "format=duration:stream=codec_type,codec_name,width,height",
                        "-of", "json", str(p)], capture_output=True, text=True)
    try:
        j = json.loads(r.stdout); v = next(s for s in j["streams"] if s["codec_type"] == "video")
        return {"seg": float(j["format"]["duration"]), "codec": v["codec_name"], "alto": v["height"]}
    except (ValueError, KeyError, StopIteration):
        return None


def convertir(origen, destino):
    """Devuelve segundos; None si se omite por corto. Solo deja el destino si salió completo."""
    i = sondear(origen)
    if not i:
        raise RuntimeError("no se puede leer")
    if i["seg"] < MIN_SEG:
        return None
    destino.parent.mkdir(parents=True, exist_ok=True)
    with tempfile.TemporaryDirectory() as t:
        sal = Path(t) / "v.mp4"
        tasa = "8M" if i["alto"] > 720 else "2500k"
        opciones = [["-c:v", "copy"]] if i["codec"] == "h264" else []
        opciones += [["-c:v", "h264_videotoolbox", "-b:v", tasa, "-pix_fmt", "yuv420p"],
                     ["-c:v", "libx264", "-preset", "veryfast", "-crf", "23", "-pix_fmt", "yuv420p"]]
        for o in opciones:
            subprocess.run(["ffmpeg", "-v", "error", "-y", "-i", str(origen), "-map", "0:v:0", "-map", "0:a:0?", *o,
                            "-c:a", "aac", "-b:a", "64k", "-movflags", "+faststart", str(sal)], capture_output=True)
            f = sondear(sal) if sal.exists() else None
            if f and abs(f["seg"] - i["seg"]) <= max(2, i["seg"] * .05):
                parcial = destino.with_suffix(".parcial")
                shutil.copyfile(sal, parcial); parcial.replace(destino)
                return round(f["seg"], 1)
    raise RuntimeError("la conversión no salió completa")


def contar_cortes(clips):
    """Un corte = la misma serie abre otro clip 10 s o menos después del anterior."""
    dias, por = collections.Counter(), collections.defaultdict(set)
    for c in clips:
        por[c["serie"]].add(c["fecha"])
    for fechas in por.values():
        f = sorted(datetime.strptime(x, "%Y-%m-%d %H:%M:%S") for x in fechas)
        for a, b in zip(f, f[1:]):
            if (b - a).total_seconds() <= 10:
                dias[b.strftime("%Y-%m-%d")] += 1
    return dias


def de_tarjeta(raiz):
    r = []
    for p in sorted(raiz.rglob("*")):
        if p.suffix.lower() in VIDEOS and not p.name.startswith(".") and p.is_file():
            m = re.search(r"(\d+)$", p.stem); st = p.stat()
            r.append({"ruta": p, "nombre": p.stem, "num": int(m[1]) if m else p.stem, "serie": serie(int(m[1]) if m else 0), "kb": st.st_size // 1024,
                      "fecha": datetime.fromtimestamp(st.st_mtime).strftime("%Y-%m-%d %H:%M:%S")})
    return r


def respaldar(clips, destino, obtener, trabajos=2, maximo=None):
    destino.mkdir(parents=True, exist_ok=True)
    reg = destino / "estado.json"
    est = json.loads(reg.read_text()) if reg.exists() else {"hechos": {}}
    hechos = est["hechos"]
    clave = lambda c: f'{c["fecha"][:10]}|{c["num"]}'  # igual por WiFi y por tarjeta
    nuevos = sorted((c for c in clips if clave(c) not in hechos), key=lambda c: c["fecha"], reverse=True)[:maximo]
    print(f"{len(clips)} clips en la cámara, {len(nuevos)} por revisar", flush=True)
    res = collections.Counter(); fallas = []

    def guardar():
        dias = {}
        for v in hechos.values():
            if v.get("archivo"):
                d = dias.setdefault(v["archivo"][:10], {"clips": 0, "minutos": 0, "series": {}})
                d["clips"] += 1; d["minutos"] = round(d["minutos"] + v["seg"] / 60, 1)
                d["series"][v["serie"]] = d["series"].get(v["serie"], 0) + 1
        cortes = dict(est.get("cortes", {})); cortes.update(contar_cortes(clips))
        est.update(version=1, ultimo_respaldo=datetime.now().isoformat(timespec="seconds"), dias=dias, cortes=cortes,
                   ultima_corrida={**res, "fallas": len(fallas)})
        t = reg.with_suffix(".tmp"); t.write_text(json.dumps(est, ensure_ascii=False, indent=1)); t.replace(reg)

    def uno(c):
        if shutil.disk_usage(Path.home()).free < LIBRE_GB * 1e9:
            raise RuntimeError(f"quedan menos de {LIBRE_GB} GB libres en la Mac")
        dia, hora = c["fecha"].split(" ")
        sal = destino / dia / f'{dia}_{hora.replace(":", "-")}_{c["serie"]}_{c["nombre"]}.mp4'
        with tempfile.TemporaryDirectory() as t:
            return sal, convertir(obtener(c, Path(t)), sal)

    with ThreadPoolExecutor(trabajos) as ex:
        for n, (c, f) in enumerate([(c, ex.submit(uno, c)) for c in nuevos], 1):
            try:
                sal, seg = f.result()
                hechos[clave(c)] = {"archivo": str(sal.relative_to(destino)), "seg": seg, "serie": c["serie"]} if seg else {"corto": True}
                res["copiados" if seg else "cortos"] += 1
            except Exception as e:
                fallas.append(c["nombre"]); print(f'  falló {c["nombre"]}: {e}', flush=True)
            if n % 10 == 0 or n == len(nuevos):
                guardar(); print(f"  {n}/{len(nuevos)}", flush=True)
    guardar()
    print(f'Listo: {res["copiados"]} copiados, {res["cortos"]} omitidos por durar menos de {MIN_SEG} s, {len(fallas)} con falla.')
    print(f"Carpeta: {destino}\nGoogle Drive los sube en segundo plano; revisa su icono antes de apagar la Mac.")
    return res, fallas


def main():
    a = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    a.add_argument("--host", default="192.168.100.1"); s = a.add_subparsers(dest="c", required=True)
    r = s.add_parser("respaldar"); r.add_argument("--desde", type=Path); r.add_argument("--destino", type=Path)
    r.add_argument("--wifi", action="store_true"); r.add_argument("--max", type=int)
    s.add_parser("estado"); b = s.add_parser("bucle"); b.add_argument("minutos", type=int, nargs="?")
    o = a.parse_args()
    try:
        if o.c == "respaldar":
            destino = o.destino or carpeta_drive()
            if not o.wifi:
                f = respaldar(de_tarjeta(o.desde or buscar_tarjeta()), destino, lambda c, _: c["ruta"], maximo=o.max)[1]
                return 1 if f else 0
            with Camara(o.host) as c:
                c.modo(True)
                try:
                    clips = [{**f, "nombre": f'CAM{f["num"]:05d}', "serie": serie(f["num"])} for f in c.archivos() if f["tipo"] != "J"]
                    def traer(k, t):
                        p = t / "c.avi"; c.bajar(k["num"], p); return p
                    f = respaldar(clips, destino, traer, trabajos=1, maximo=o.max or 10)[1]
                finally:
                    c.modo(False); time.sleep(2); c.grabar()
            return 1 if f else 0
        with Camara(o.host) as c:
            if o.c == "bucle":
                print(f"Bucle: {c.bucle(o.minutos)} min"); return 0
            ant, cortes = c.estado(), 0
            for _ in range(30):
                time.sleep(1); e = c.estado(); cortes += e["segundos"] < ant["segundos"]; ant = e
            print("No está grabando. Presiona OK en la cámara." if not ant["grabando"] else
                  f'Se corta: {cortes} cortes en 30 s. Revisa cable y cargador.' if cortes > 1 else "Grabando bien.")
            return 0
    except OSError as e:
        sys.exit(f"Sin conexión con la cámara ({e}). Conecta la Mac a su WiFi y cierra Viidure.")


if __name__ == "__main__":
    sys.exit(main())
