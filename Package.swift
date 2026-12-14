// swift-tools-version:5.9
import PackageDescription

let package = Package(
    name: "SonyHeadphones",
    platforms: [.macOS(.v13)],
    targets: [
        .executableTarget(
            name: "SonyHeadphones",
            linkerSettings: [
                .linkedFramework("IOBluetooth"),
                .unsafeFlags(["-Xlinker", "-sectcreate", "-Xlinker", "__TEXT", "-Xlinker", "__info_plist", "-Xlinker", "Support/Info.plist"])
            ]
        ),
        .testTarget(name: "SonyHeadphonesTests", dependencies: ["SonyHeadphones"]),
    ]
)
