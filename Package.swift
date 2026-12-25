// swift-tools-version: 6.2
import PackageDescription

let package = Package(
    name: "Pastability",
    platforms: [
        .macOS(.v14)
    ],
    products: [
        .library(name: "PastabilityCore", targets: ["PastabilityCore"]),
        .executable(name: "Pastability", targets: ["PastabilityApp"])
    ],
    targets: [
        .target(
            name: "PastabilityCore",
            path: "Sources/PastabilityCore"
        ),
        .executableTarget(
            name: "PastabilityApp",
            dependencies: ["PastabilityCore"],
            path: "Sources/PastabilityApp",
            swiftSettings: [
                .defaultIsolation(MainActor.self)
            ],
            linkerSettings: [
                .linkedFramework("AppKit"),
                .linkedFramework("SwiftUI"),
                .linkedFramework("Carbon"),
                .linkedFramework("CoreImage"),
                .linkedFramework("Vision"),
                .linkedFramework("NaturalLanguage"),
                .linkedFramework("ServiceManagement"),
                .linkedFramework("UniformTypeIdentifiers")
            ]
        ),
        .executableTarget(
            name: "PastabilityLicense",
            dependencies: ["PastabilityCore"],
            path: "Sources/PastabilityLicense"
        ),
        .executableTarget(
            name: "PastabilitySelfTest",
            dependencies: ["PastabilityCore"],
            path: "Tests/PastabilityCoreTests"
        )
    ]
)
