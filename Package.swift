// swift-tools-version:5.9
import PackageDescription

let package = Package(
    name: "AirPodsFix",
    platforms: [.macOS(.v13)],
    targets: [
        .executableTarget(
            name: "AirPodsFix",
            path: "Sources/AirPodsFix",
            linkerSettings: [
                .linkedFramework("IOBluetooth"),
                .linkedFramework("CoreAudio"),
                .linkedFramework("Carbon"),
                .linkedFramework("ServiceManagement"),
            ]
        )
    ]
)
