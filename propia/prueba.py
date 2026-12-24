import subprocess as sp,time,json,urllib.request as u,urllib.parse as up,glob,os,signal
from datetime import datetime as D
def srv(): return sp.Popen(["./mediamtx","sim.yml"],stdout=open("t/srv.log","a"),stderr=sp.STDOUT)
def cam(n,src):
    return sp.Popen(["ffmpeg","-v","error","-re","-f","lavfi","-i",src+"=s=1920x1080:r=30","-f","lavfi","-i","sine=r=48000","-c:v","h264_videotoolbox","-b:v","6M","-g","30","-pix_fmt","yuv420p","-c:a","aac","-f","rtsp","-rtsp_transport","tcp",f"rtsp://127.0.0.1:8554/{n}"],stderr=open(f"t/{n}.log","a"))
def js(x): return json.load(u.urlopen(x,timeout=8))
def dur(f):
    r=sp.run(["ffprobe","-v","error","-show_entries","format=duration:stream=codec_name,width","-of","csv=p=0",f],capture_output=True,text=True); return r.stdout.split(),r.stderr[:120]
def lista(n): return js(f"http://127.0.0.1:9996/list?path={n}")
P=[]
try:
    s=srv(); time.sleep(1); c=[cam("enfrente","testsrc2"),cam("atras","smptehdbars")]; P+=[s]+c
    time.sleep(14)
    v=[sp.Popen(["ffmpeg","-v","error","-rtsp_transport","tcp","-i",f"rtsp://127.0.0.1:8554/{n}","-t","8","-c","copy","-y",f"t/v{i}.mp4"],stderr=sp.PIPE) for i,n in enumerate(["enfrente","enfrente","enfrente","atras"])]
    P+=v; time.sleep(3); print("viendo a la vez",{p["name"]:len(p["readers"]) for p in js("http://127.0.0.1:9997/v3/paths/list")["items"]})
    l=lista("enfrente"); print("lista",[(x["start"][11:19],round(x["duration"],1)) for x in l])
    q=up.urlencode({"path":"enfrente","start":l[0]["start"],"duration":10,"format":"mp4"})
    t=time.time(); b=u.urlopen("http://127.0.0.1:9996/get?"+q,timeout=20).read(); open("t/bajado.mp4","wb").write(b)
    print("descarga MB",round(len(b)/1e6,1),"seg",round(time.time()-t,2),dur("t/bajado.mp4"))
    for i,p in enumerate(v): p.wait(20); print("vio",i,dur(f"t/v{i}.mp4"))
    print("archivos t=25",len(glob.glob("rec/enfrente/*"))); time.sleep(27)
    l=lista("enfrente"); print("tramos (un solo tramo = sin huecos)",[(x["start"][11:19],round(x["duration"],1)) for x in l]); print("archivos t=55",len(glob.glob("rec/enfrente/*")),"mas viejo s",round(time.time()-min(os.path.getmtime(f) for f in glob.glob("rec/enfrente/*"))))
    # corte
    for p in c+[s]: p.send_signal(signal.SIGKILL)
    k=time.time(); [p.wait() for p in c+[s]]
    for n in ("enfrente","atras"):
        f=max(glob.glob(f"rec/{n}/*")); d=os.path.basename(f)[:26]; ini=D.strptime(d,"%Y-%m-%d_%H-%M-%S-%f").timestamp(); dd=dur(f); print("corte",n,"real",round(k-ini,1),"guardado",dd)
    s=srv(); time.sleep(1); c=[cam("enfrente","testsrc2"),cam("atras","smptehdbars")]; P+=[s]+c; time.sleep(6)
    print("revive",[(x["name"],x["ready"]) for x in js("http://127.0.0.1:9997/v3/paths/list")["items"]],[(x["start"][11:19],round(x["duration"],1)) for x in lista("enfrente")])
finally:
    for p in P:
        if p.poll() is None: p.kill()
