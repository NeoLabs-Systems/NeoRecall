// swift-tools-version: 5.9

import PackageDescription

let package = Package(
    name: "desktop_audio_capture",
    platforms: [
        .macOS("13.0")
    ],
    products: [
        // Flutter requires SwiftPM product names without underscores.
        .library(name: "desktop-audio-capture", targets: ["desktop_audio_capture"])
    ],
    dependencies: [],
    targets: [
        .target(
            name: "desktop_audio_capture",
            dependencies: [],
            resources: [
                .process("PrivacyInfo.xcprivacy")
            ]
        )
    ]
)
