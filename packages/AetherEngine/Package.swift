// swift-tools-version: 6.1

import PackageDescription

// The engine as this app uses it: the library and the tests of what was added
// here. Upstream's command line tool, SMB source and optional decoders (its
// package traits) are left out; `#if` blocks named after a trait compile to
// nothing.
let package = Package(
    name: "AetherEngine",
    platforms: [
        .iOS("17.4"),
        .tvOS("17.4"),
        .macOS("14.4"),
    ],
    products: [
        .library(name: "AetherEngine", targets: ["AetherEngine"]),
    ],
    dependencies: [
        // Pinned to the minor: these carry the prebuilt decoders.
        .package(url: "https://github.com/superuser404notfound/FFmpegBuild", .upToNextMinor(from: "4.4.0")),
        .package(url: "https://github.com/superuser404notfound/LibDovi", .upToNextMinor(from: "2.3.0")),
    ],
    targets: [
        .target(
            name: "AetherEngine",
            dependencies: [
                .product(name: "AetherFFmpegBuild", package: "FFmpegBuild"),
                .product(name: "Dovi", package: "LibDovi"),
            ],
            resources: [
                .copy("Resources/silent-atmos.mp4"),
                .copy("Resources/PrivacyInfo.xcprivacy"),
            ],
            swiftSettings: [.define("DolbyVisionFelCurves")],
            linkerSettings: [
                .linkedFramework("AVFoundation"),
                .linkedFramework("AVKit"),
                .linkedFramework("CoreMedia"),
                .linkedFramework("CoreVideo"),
                .linkedFramework("VideoToolbox"),
                .linkedFramework("AudioToolbox"),
            ]
        ),
        .testTarget(
            name: "AetherEngineTests",
            dependencies: ["AetherEngine"],
            path: "Tests/AetherEngineTests"
        ),
    ]
)
