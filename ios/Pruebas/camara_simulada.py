import socket,threading,struct,sys
# camara simulada: solo 127.0.0.1
st={"modo":0,"graba":True,"log":[]}
clips=[(b"A",i,(26,12,1 if i<4 else 23,10,i,0),50) for i in range(1,9)]
clips[1]=(b"L",2,(26,12,1,10,2,0),50)
def env(c,g,o,d=b"",t=2): c.sendall(b"GPSOCKET"+bytes([t,0,g,o])+struct.pack("<H",len(d))+d)
def at(c):
  try:
    while True:
      h=b""
      while len(h)<12:
        x=c.recv(12-len(h))
        if not x:return
        h+=x
      g,o=h[10],h[11]; n={(0,5):4,(0,0):1,(3,3):3,(3,4):2,(3,5):2,(3,8):2}.get((g,o),0)
      d=b""
      while len(d)<n:d+=c.recv(n-len(d))
      if (g,o)==(0,0):
        st["modo"]=d[0]
        if d[0]==2: st["graba"]=False
        env(c,g,o)
      elif (g,o)==(0,1): env(c,g,o,bytes([st["modo"],3 if st["graba"] else 2,0,0,0,7,0,0,0,0]))
      elif (g,o)==(1,0): st["graba"]=not st["graba"]; env(c,g,o)
      elif (g,o)==(3,2): env(c,g,o,struct.pack("<H",len(clips)))
      elif (g,o)==(3,3):
        u=struct.unpack("<H",d[1:])[0]; r=clips if d[0] else [x for x in clips if x[1]>u]
        r=r[:3]; env(c,g,o,bytes([len(r)])+b"".join(t+struct.pack("<H",i)+bytes(f)+struct.pack("<I",k) for t,i,f,k in r))
      elif (g,o)==(3,5):
        for _ in range(50): env(c,g,o,b"x"*1000)
        env(c,g,o)
      elif (g,o)==(3,8):
        i=struct.unpack("<H",d)[0]; clips[:]=[x for x in clips if x[1]!=i]; env(c,g,o)
      else: env(c,g,o)
  except OSError: pass
s=socket.create_server(("127.0.0.1",18081)); print("ok",flush=True)
while True:
  c,_=s.accept(); at(c); c.close()   # una sola conexion a la vez
