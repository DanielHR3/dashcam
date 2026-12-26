// swift-tools-version:5.9
import PackageDescription

let package = Package(
    name: "Estereo",
    platforms: [.macOS(.v13), .iOS(.v16)],
    products: [.library(name: "ProtocoloPioneer", targets: ["ProtocoloPioneer"])],
    targets: [
        .target(name: "ProtocoloPioneer"),
        // macOS exige el texto del permiso de Bluetooth dentro del programa; sin él, lo cierra.
        .executableTarget(name: "estereo", dependencies: ["ProtocoloPioneer"], exclude: ["Info.plist"], linkerSettings: [
            .unsafeFlags(["-Xlinker", "-sectcreate", "-Xlinker", "__TEXT", "-Xlinker", "__info_plist", "-Xlinker", "\(Context.packageDirectory)/Sources/estereo/Info.plist"]),
        ]),
        .testTarget(name: "ProtocoloPioneerTests", dependencies: ["ProtocoloPioneer"]),
    ]
)
