import Foundation
var mal = 0
func v(_ n: String, _ b: Bool) { print(b ? "BIEN " : "FALLA", n); if !b { mal += 1 } }
let t0 = Date()
func r(_ modo: UInt8,_ e: UInt8,_ s: UInt8 = 7)->[UInt8]{ Array("GPSOCKET".utf8)+[2,0,0,1,9,0,modo,e,0,0,0,s,0,0,0] }
var g = Vigia(); _ = g.turno(t0); _ = g.llego(r(0,3),t0); v("detecta grabando", g.estado == .si(segundos:7))
_ = g.turno(t0+2); _ = g.llego(r(0,2),t0+2); v("pausa entre clips no alarma", g.estado == .si(segundos:7))
_ = g.turno(t0+9); _ = g.llego(r(0,2),t0+9); v("detenida 7 s avisa", g.estado == .no)
g.pedirGrabar(); _ = g.turno(t0+12); v("boton grabar manda la orden", g.llego(r(0,2),t0+12) == Vigia.alternar)
var h1 = Vigia(); h1.pedirGrabar(); _ = h1.turno(t0); v("si ya graba, no la detiene", h1.llego(r(0,3),t0) == nil)
var p = Vigia(); _ = p.turno(t0); let m = r(0,3); _ = p.llego(Array(m[0..<5]),t0); _ = p.llego(Array(m[5...]),t0); v("respuesta partida", p.estado == .si(segundos:7))
var q = Vigia(); _ = q.turno(t0); _ = q.turno(t0+9); v("camara muda: desconocida, no 'grabando'", q.estado == .desconocida)
var h = Historial(); h.cambio(conectado:false,t0); h.cambio(conectado:true,t0+5); v("corte de 5 s se anota", h.cortes.count==1 && h.cortes[0].segundos==5)
h.cambio(conectado:false,t0+10); h.cambio(conectado:true,t0+600); v("apagar el coche no cuenta", h.cortes.count==1)
func graba() -> Bool { let t = try! Tarjeta(host:"127.0.0.1",puerto:18081); let x = Mirror(reflecting:t).children.first{$0.label=="grababa"}!.value as! Bool; t.cerrar(); return x }
do {
  let ahora = Calendar(identifier:.gregorian).date(from:DateComponents(year:2026,month:12,day:23,hour:17))!
  var t: Tarjeta? = try Tarjeta(host:"127.0.0.1",puerto:18081)
  let l = try t!.lista(); v("lista completa", l.count==8)
  let vj = Limpieza.viejos(l,dias:7,ahora:ahora); v("limpieza respeta protegido", vj.map(\.num)==[1,3])
  v("reloj reiniciado: no borra", Limpieza.viejos(l,dias:7,ahora:ahora+30*86400).isEmpty)
  try t!.probar(vj[0]); try t!.borrar([vj[1]]){_ in true}; v("borra solo esos", try t!.lista().map(\.num)==[2,4,5,6,7,8])
  let f = URL(fileURLWithPath:"b.avi"); try t!.bajar(l[5],a:f){_ in true}; v("descarga completa", try Data(contentsOf:f).count==50000)
  t!.cerrar(); t=nil; v("vuelve a grabar al terminar", graba())
  t = try Tarjeta(host:"127.0.0.1",puerto:18081); do { try t!.bajar(l[5],a:f){$0<5000}; v("corta",false) } catch { v("descarga cancelada", t!.cortada) }
  t!.cerrar(); t=nil; v("vuelve a grabar tras cancelar", graba())
  v("sin pausa pendiente al terminar", !PausaNuestra.pendiente)
  t = try Tarjeta(host:"127.0.0.1",puerto:18081); t=nil; v("app muere: queda anotado", PausaNuestra.pendiente)
  v("reabrir la tarjeta tambien recupera", graba() && !PausaNuestra.pendiente && graba())
} catch { v("excepcion \(error)", false) }
var z = Vigia(reanudar:true); _ = z.turno(t0); v("reanudar espera a confirmar", z.llego(r(0,2),t0)==nil)
_ = z.turno(t0+3); v("a los 3 s aun no", z.llego(r(0,2),t0+3)==nil)
_ = z.turno(t0+7); v("a los 7 s manda grabar", z.llego(r(0,2),t0+7)==Vigia.alternar)
_ = z.llego(Array("GPSOCKET".utf8)+[2,0,1,0,0,0],t0+7); _ = z.turno(t0+10); v("no insiste dos veces", z.llego(r(0,2),t0+10)==nil)
var y = Vigia(reanudar:true); _ = y.turno(t0); _ = y.llego(r(0,3),t0); _ = y.turno(t0+3); _ = y.llego(r(0,2),t0+3); _ = y.turno(t0+10); v("si ya grababa, no reanuda despues", y.llego(r(0,2),t0+10)==nil)
var w = Vigia(); _ = w.turno(t0); _ = w.llego(r(0,2),t0); _ = w.turno(t0+9); v("si la detuviste tu, no la enciende", w.llego(r(0,2),t0+9)==nil)
PausaNuestra.pendiente = false
print("fallas:",mal)
