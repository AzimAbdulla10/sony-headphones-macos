// swift-tools-version:5.9
import PackageDescription

let package = Package(
    name: "SonyCH720N",
    platforms: [.macOS(.v13)],
    targets: [
        .executableTarget(
            name: "SonyCH720N",
            linkerSettings: [
                .linkedFramework("IOBluetooth"),
                .unsafeFlags(["-Xlinker", "-sectcreate", "-Xlinker", "__TEXT", "-Xlinker", "__info_plist", "-Xlinker", "Support/Info.plist"])
            ]
        )
    ]
)
