// swift-tools-version:5.9
// Dependencies of the ShuftiPro NFC SDK, delivered through Swift Package Manager.
//
// Replaces these CocoaPods dependencies:
//   pod 'OpenSSL-Universal', '1.1.2301'           -> OpenSSL 3.6.5000 (official SPM)
//   pod 'lottie-ios', '4.5.1'                     -> lottie-spm 4.5.1 (official SPM)
//   pod 'GoogleMLKit/TextRecognition', '7.0.0'    -> Frameworks/MLKit*.xcframework (Google ships no SPM;
//                                                    rebuilt from the pods by scripts/build-xcframeworks.sh)
//
// Products:
//   ShuftiNFCBuildDependencies - for the ShuftiPro SDK project. Everything needed to compile ShuftiPro.
//                                ML Kit and its Google libraries are static, so they end up inside
//                                ShuftiPro.framework and are NOT needed again by client apps.
//   ShuftiNFCDependencies      - for client apps. The dynamic frameworks ShuftiPro.framework loads at
//                                runtime (OpenSSL, Lottie). Adding ML Kit here would duplicate its classes.
//
// ML Kit has no arm64 simulator slice: device builds and Intel (x86_64) simulators only.
import PackageDescription

let mlKitFrameworks = [
    "MLKitTextRecognition",
    "MLKitTextRecognitionCommon",
    "MLKitVision",
    "MLKitCommon",
    "MLImage",
]

let package = Package(
    name: "shufti-nfc-spm-dependencies",
    platforms: [.iOS("15.5")],
    products: [
        .library(name: "ShuftiNFCBuildDependencies", targets: ["ShuftiNFCBuildDependencies"]),
        .library(name: "ShuftiNFCDependencies", targets: ["ShuftiNFCDependencies"]),
    ],
    dependencies: [
        .package(url: "https://github.com/krzyzanowskim/OpenSSL.git", exact: "3.6.5000"),
        .package(url: "https://github.com/airbnb/lottie-spm.git", exact: "4.5.1"),
        // ML Kit 7.0.0 dependencies, pinned to the versions it was resolved with under CocoaPods.
        .package(url: "https://github.com/google/GoogleUtilities.git", exact: "8.1.2"),
        .package(url: "https://github.com/google/GoogleDataTransport.git", exact: "10.1.1"),
        .package(url: "https://github.com/google/gtm-session-fetcher.git", exact: "3.5.0"),
        .package(url: "https://github.com/google/promises.git", exact: "2.4.1"),
        .package(url: "https://github.com/firebase/nanopb.git", exact: "2.30910.0"), // = pod nanopb 3.30910.0
    ],
    targets: mlKitFrameworks.map { name in
        .binaryTarget(name: name, path: "Frameworks/\(name).xcframework")
    } + [
        .binaryTarget(name: "GoogleToolboxForMac", path: "Frameworks/GoogleToolboxForMac.xcframework"),

        .target(
            name: "ShuftiNFCBuildDependencies",
            dependencies: mlKitFrameworks.map { .target(name: $0) } + [
                "GoogleToolboxForMac",
                .product(name: "GULEnvironment", package: "GoogleUtilities"),
                .product(name: "GULLogger", package: "GoogleUtilities"),
                .product(name: "GULUserDefaults", package: "GoogleUtilities"),
                .product(name: "GoogleDataTransport", package: "GoogleDataTransport"),
                .product(name: "GTMSessionFetcherCore", package: "gtm-session-fetcher"),
                .product(name: "FBLPromises", package: "promises"),
                .product(name: "nanopb", package: "nanopb"),
                .product(name: "OpenSSL", package: "OpenSSL"),
                .product(name: "Lottie", package: "lottie-spm"),
            ],
            path: "Sources/ShuftiNFCBuildDependencies",
            // System frameworks and libraries from the ML Kit podspecs.
            linkerSettings: [
                .linkedFramework("Accelerate"),
                .linkedFramework("AVFoundation"),
                .linkedFramework("CoreGraphics"),
                .linkedFramework("CoreImage"),
                .linkedFramework("CoreLocation"),
                .linkedFramework("CoreMedia"),
                .linkedFramework("CoreVideo"),
                .linkedFramework("Foundation"),
                .linkedFramework("LocalAuthentication"),
                .linkedFramework("UIKit"),
                .linkedLibrary("c++"),
                .linkedLibrary("sqlite3"),
                .linkedLibrary("z"),
            ]
        ),

        .target(
            name: "ShuftiNFCDependencies",
            dependencies: [
                .product(name: "OpenSSL", package: "OpenSSL"),
                .product(name: "Lottie", package: "lottie-spm"),
            ],
            path: "Sources/ShuftiNFCDependencies"
        ),
    ]
)
