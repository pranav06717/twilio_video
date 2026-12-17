// swift-tools-version: 5.9
// The swift-tools-version declares the minimum version of Swift required to build this package.

import PackageDescription

let package = Package(
    name: "twilio_video",
    platforms: [
        .iOS("15.0")
    ],
    products: [
        .library(name: "twilio-video", targets: ["twilio_video"])
    ],
    dependencies: [
        .package(name: "FlutterFramework", path: "../FlutterFramework"),
        .package(url: "https://github.com/twilio/twilio-video-ios", from: "5.11.3")
    ],
    targets: [
        .target(
            name: "twilio_video",
            dependencies: [
                .product(name: "FlutterFramework", package: "FlutterFramework"),
                .product(name: "TwilioVideo", package: "twilio-video-ios")
            ],
            resources: [
                .process("PrivacyInfo.xcprivacy")
            ]
        )
    ]
)
