@main struct M { static func main() {
 let k = Velocidad.kmh
 precondition(k(27.78,0.5,1)==100); precondition(k(0.4,0.5,1)==0); precondition(k(-1,-1,1)==nil); precondition(k(20,8,1)==nil); precondition(k(20,0.5,9)==nil); print("velocidad: 5 de 5") } }
