// swift-tools-version:5.9
import PackageDescription

let package = Package(
    name: "Estrattore",
    platforms: [.macOS(.v13)],
    targets: [
        .executableTarget(
            name: "Estrattore",
            path: "Sources/Estrattore",
            linkerSettings: [
                .linkedFramework("AppKit"),
                .linkedFramework("Metal"),
                .linkedFramework("IOKit")
            ]
        )
    ]
)
