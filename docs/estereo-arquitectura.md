# Software del estéreo: arquitectura

**Estado:** aprobada el 2026-12-26. Etapas 1 a 3 construidas ese día; la 4 espera al Pioneer real. Nada de esto se ha probado con un estéreo real.

## A. Contexto

**Qué debe hacer:** leer los ajustes de sonido del estéreo, cambiarlos con regreso seguro y servir igual en la Mac y en la app Dashcam. Primero el Pioneer MVH-S325BT; después, otros.

**Lo que pesa:** una sola persona lo mantiene, no hay estéreo a la mano y un error puede dejar mal un aparato ajeno a nosotros.

**Ya decidido, no se reabre:** Swift, sin tocar el firmware, sin copiar código de SBH-10BT-auto (no trae licencia) y solo tres ajustes modificables: tono, loudness y detalle.

**Qué se corrigió del código anterior**

| Antes | Problema |
|---|---|
| `Ajuste` guarda los bytes de Pioneer | Otro estéreo no cabe sin modificarlo |
| El cambio con regreso vive dentro de `Pioneer` | Cada marca tendría que repetir la regla de seguridad |
| `mac.swift` junta Bluetooth, sesión, comandos y textos | No se puede probar por partes ni usar en la app |
| La app ya tiene otro tipo `Ajuste` | Los dos chocan si se compilan juntos |
| Los errores del programa terminan con código 0 | Un script no distingue éxito de falla |

## B. Estilo

**Monolito modular:** un paquete de Swift local con módulos separados. Sin servidor, sin base de datos y sin dependencias externas.

## C. Módulos

```text
estereo/
├── Package.swift
├── Sources/
│   ├── NucleoEstereo/       Ajuste, Opcion, Falla, puerto Estereo, CambiarAjuste
│   ├── ProtocoloPioneer/    Mensaje, Oido, Enlace, EstereoPioneer, puerto Canal
│   └── estereo/             Programa de Mac: CanalBluetooth, Comando, Consola, Programa, Info.plist
└── Tests/
    ├── NucleoEstereoTests/     Reglas, con un estéreo falso
    ├── ProtocoloPioneerTests/  Protocolo, con el Pioneer simulado
    └── ProgramaTests/          Comandos, textos y códigos de salida
```

```mermaid
flowchart LR
  mac[Programa de Mac] --> nucleo[NucleoEstereo]
  mac --> pioneer[ProtocoloPioneer]
  app[App Dashcam, después] -.-> nucleo
  app -.-> pioneer
  pioneer --> nucleo
```

El núcleo no conoce marcas ni Bluetooth. Si alguien importa `ProtocoloPioneer` desde el núcleo, no compila.

| Puerto | Adaptador real | Para pruebas |
|---|---|---|
| `Estereo`: leer y escribir ajustes | `EstereoPioneer` | `EstereoFalso` |
| `Canal`: mandar y recibir bytes | `CanalBluetooth` (Mac) | `PioneerSimulado` |

## D. Datos

No hay base de datos. El valor anterior vive en memoria durante el cambio y se muestra al terminar, con el comando para regresarlo.

## E. Contratos

```swift
struct Opcion { let id, nombre: String }
struct Ajuste { let id, nombre: String; let opciones: [Opcion] }

protocol Estereo: AnyObject {
    var ajustes: [Ajuste] { get }
    func leer(_ a: Ajuste) throws -> Opcion
    func escribir(_ o: Opcion, en a: Ajuste) throws
}

protocol Canal: AnyObject {
    var alLlegar: ([UInt8]) -> Void { get set }
    var alCortar: () -> Void { get set }
    func mandar(_ bytes: [UInt8]) throws
    func cerrar()
}

enum Falla: Error {
    case sinConexion, sinRespuesta, rechazado, noPermitido, valorDesconocido
    case noQuedo(regreso: Bool)
}
```

**Reglas de `CambiarAjuste`, iguales para toda marca**
1. Solo acepta ajustes y opciones que el estéreo declara.
2. Lee el valor anterior. Si no lo reconoce, no cambia nada.
3. Escribe y vuelve a leer para confirmar.
4. Si no quedó, regresa el anterior y dice si lo logró.

`EstereoPioneer` conserva además su lista cerrada de mensajes: aunque el núcleo fallara, no manda otra orden de cambio.

| Comando | Qué hace | Salida |
|---|---|---|
| `estereo revisar` | Comprueba que la Mac pueda anunciarse | 0 bien, 1 falla |
| `estereo leer` | Muestra modelo y ajustes | 0 bien, 1 falla |
| `estereo cambiar tono "Natural"` | Cambia un ajuste con regreso | 0 bien, 1 falla, 2 mal escrito |

## F. Patrones

| Problema | Solución | Por qué |
|---|---|---|
| Varias marcas con mensajes distintos | Adaptador por marca | Se agrega un módulo sin modificar el núcleo |
| Bluetooth hoy, otra conexión en la app | `Canal` por composición | El protocolo no cambia con el medio |
| Probar sin estéreo | Falso y simulado | Ya funciona así en las 16 pruebas actuales |

No se usan herencia, fábrica de marcas ni sistema de plugins: con una sola marca no resuelven nada.

## G. Flujo crítico

```mermaid
sequenceDiagram
  participant U as Usuario
  participant C as CambiarAjuste
  participant E as EstereoPioneer
  U->>C: tono a Natural
  C->>E: leer tono
  E-->>C: Vocal
  C->>E: escribir Natural
  C->>E: leer tono
  alt quedó
    C-->>U: listo, antes era Vocal
  else no quedó
    C->>E: escribir Vocal
    C->>E: leer tono
    C-->>U: no se pudo, y si regresó
  end
```

## H. Decisiones

### ADR-001: paquete de Swift en vez de archivos sueltos
- **Alternativa:** seguir con `swiftc` y carpetas. Es más simple, pero nada impide mezclar capas y los nombres chocan con la app.
- **Se gana:** fronteras que revisa el compilador, `swift test` y uso desde Xcode.
- **Cuesta:** marcar como `public` lo que cruza módulos y una opción especial del enlazador para incluir el permiso de Bluetooth.

### ADR-002: el regreso seguro vive en el núcleo
- **Alternativa:** dejarlo en cada marca, que permitiría aprovechar funciones propias del aparato.
- **Se gana:** una sola regla, probada una vez.
- **Cuesta:** cada cambio hace al menos dos lecturas.

### ADR-003: llamadas síncronas por ahora
- **Alternativa:** `async/await`, más natural para la app, pero obliga a reescribir `Enlace` sin un estéreo real para comprobarlo.
- **Se gana:** se conserva la lógica que ya pasa sus pruebas.
- **Cuesta:** la app no debe llamarlo desde el hilo principal porque congelaría la pantalla. Se revisa en la etapa 4.

## I. Etapas

| Etapa | Qué | Terminada cuando |
|---|---|---|
| 1 ✅ | Paquete y mudanza del código, sin cambiar lo que hace | Pasan las 16 pruebas actuales |
| 2 ✅ | Núcleo con `CambiarAjuste` y `EstereoPioneer` como adaptador | Pasan las 16 y las nuevas del núcleo |
| 3 ✅ | Programa de Mac separado del Bluetooth, con códigos de salida | `revisar` funciona y los errores devuelven 1 o 2 |
| 4 | Integración en la app | Requiere antes una lectura con el Pioneer real |

## J. Riesgos abiertos

- **Que el MVH-S325BT no hable este protocolo.** Todo se basa en notas de otro modelo. Por eso no conviene pasar de la etapa 3 sin una lectura real.
- **`leer` no es del todo pasivo.** El saludo le manda al estéreo la fecha y la hora de la Mac; podría ajustarle el reloj.
- **Conexión en iPhone sin resolver.** Falta saber qué nombre de protocolo anuncia el estéreo y si iOS nos deja usarlo.
