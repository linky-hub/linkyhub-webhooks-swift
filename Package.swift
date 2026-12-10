// swift-tools-version:5.9
import PackageDescription

let package = Package(
    name: "LinkyHubWebhooks",
    platforms: [.iOS(.v13), .macOS(.v10_15), .tvOS(.v13), .watchOS(.v6)],
    products: [
        .library(name: "LinkyHubWebhooks", targets: ["LinkyHubWebhooks"]),
    ],
    dependencies: [
        // Only used on Linux; Apple platforms use CryptoKit.
        .package(url: "https://github.com/apple/swift-crypto.git", "3.0.0"..<"5.0.0"),
    ],
    targets: [
        .target(
            name: "LinkyHubWebhooks",
            dependencies: [.product(name: "Crypto", package: "swift-crypto", condition: .when(platforms: [.linux]))]
        ),
        .testTarget(
            name: "LinkyHubWebhooksTests",
            dependencies: ["LinkyHubWebhooks"],
            resources: [.copy("vectors.json")]
        ),
    ]
)
