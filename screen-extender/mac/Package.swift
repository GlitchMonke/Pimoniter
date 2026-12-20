// swift-tools-version:5.9
import PackageDescription

let package = Package(
    name: "ScreenExtender",
    platforms: [.macOS(.v13)],
    targets: [
        .target(
            name: "CVD",
            path: "Sources/CVD",
            publicHeadersPath: "include",
            cSettings: [.unsafeFlags(["-fobjc-arc"])]
        ),
        .executableTarget(
            name: "ScreenExtender",
            dependencies: ["CVD"],
            path: "Sources/ScreenExtender"
        ),
    ]
)
