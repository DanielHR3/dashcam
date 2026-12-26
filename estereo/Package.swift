// swift-tools-version:5.9
import PackageDescription

let package = Package(
    name: "Estereo",
    platforms: [.macOS(.v13), .iOS(.v16)],
    products: [.library(name: "NucleoEstereo", targets: ["NucleoEstereo"]), .library(name: "ProtocoloPioneer", targets: ["ProtocoloPioneer"])],
    targets: [
        .target(name: "NucleoEstereo"),
        .target(name: "ProtocoloPioneer", dependencies: ["NucleoEstereo"]),
        // macOS exige el texto del permiso de Bluetooth dentro del programa; sin él, lo cierra.
        .executableTarget(name: "estereo", dependencies: ["NucleoEstereo", "ProtocoloPioneer"], exclude: ["Info.plist"], linkerSettings: [
            .unsafeFlags(["-Xlinker", "-sectcreate", "-Xlinker", "__TEXT", "-Xlinker", "__info_plist", "-Xlinker", "\(Context.packageDirectory)/Sources/estereo/Info.plist"]),
        ]),
        .testTarget(name: "NucleoEstereoTests", dependencies: ["NucleoEstereo"]),
        .testTarget(name: "ProgramaTests", dependencies: ["estereo", "NucleoEstereo", "ProtocoloPioneer"]),
        .testTarget(name: "ProtocoloPioneerTests", dependencies: ["NucleoEstereo", "ProtocoloPioneer"]),
    ]
)
