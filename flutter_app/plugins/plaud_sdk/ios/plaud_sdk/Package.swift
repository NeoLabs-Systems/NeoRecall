// swift-tools-version: 5.9

import PackageDescription

let package = Package(
    name: "plaud_sdk",
    platforms: [
        .iOS("15.1")
    ],
    products: [
        // Flutter requires SwiftPM product names without underscores.
        .library(name: "plaud-sdk", targets: ["plaud_sdk"])
    ],
    dependencies: [],
    targets: [
        .binaryTarget(
            name: "PlaudBleSDK",
            path: "../Frameworks/PlaudBleSDK.xcframework"
        ),
        .binaryTarget(
            name: "PlaudWiFiSDK",
            path: "../Frameworks/PlaudWiFiSDK.xcframework"
        ),
        .binaryTarget(
            name: "PlaudDeviceBasicSDK",
            path: "../Frameworks/PlaudDeviceBasicSDK.xcframework"
        ),
        .target(
            name: "plaud_sdk",
            dependencies: [
                "PlaudBleSDK",
                "PlaudWiFiSDK",
                "PlaudDeviceBasicSDK",
            ]
        )
    ]
)
