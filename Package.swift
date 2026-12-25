// swift-tools-version: 6.0
import PackageDescription

let package = Package(
    name: "MacCare",
    platforms: [
        .macOS(.v14)
    ],
    products: [
        .executable(name: "Mehr", targets: ["MacCare"]),
        .library(name: "MacCareCore", targets: ["MacCareCore"])
    ],
    targets: [
        .target(
            name: "MacCareCore",
            path: "Sources/MacCareCore",
            linkerSettings: [
                .linkedFramework("IOKit")
            ]
        ),
        .executableTarget(
            name: "MacCare",
            dependencies: ["MacCareCore"],
            path: "Sources/MacCare"
        ),
        .testTarget(
            name: "MacCareCoreTests",
            dependencies: ["MacCareCore"],
            path: "Tests/MacCareCoreTests"
        )
    ]
)
