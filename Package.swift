// swift-tools-version: 6.2
import PackageDescription

let package = Package(
    name: "Shark",
    defaultLocalization: "en",
    platforms: [
        .macOS(.v14)
    ],
    products: [
        .executable(
            name: "Shark",
            targets: ["Shark"]
        )
    ],
    // Sparkle updates the direct download. The Mac App Store build turns it off: --disable-default-traits.
    traits: [
        .trait(name: "Sparkle"),
        .default(enabledTraits: ["Sparkle"])
    ],
    dependencies: [
        .package(url: "https://github.com/migueldeicaza/SwiftTerm.git", "1.0.7"..<"1.19.0"),
        .package(url: "https://github.com/krzysztofzablocki/Inject.git", from: "1.2.4"),
        .package(url: "https://github.com/firebase/firebase-ios-sdk.git", from: "11.0.0"),
        // File-name index (Oil Find, MIT, Lin Zhihuang): https://github.com/oil-oil/oil-find
        .package(url: "https://github.com/oil-oil/oil-find.git", from: "1.8.3"),
        .package(url: "https://github.com/sparkle-project/Sparkle.git", from: "2.7.0")
    ],
    targets: [
        .executableTarget(
            name: "Shark",
            dependencies: [
                .product(name: "SwiftTerm", package: "SwiftTerm"),
                .product(name: "Inject", package: "Inject"),
                .product(name: "FirebaseAnalytics", package: "firebase-ios-sdk"),
                .product(name: "FirebaseCrashlytics", package: "firebase-ios-sdk"),
                .product(name: "OilFindCore", package: "oil-find"),
                .product(name: "Sparkle", package: "Sparkle", condition: .when(traits: ["Sparkle"]))
            ],
            path: "Sources/Shark",
            resources: [.process("Resources")]
        ),
        .testTarget(
            name: "SharkTests",
            dependencies: ["Shark"],
            path: "Tests/SharkTests"
        )
    ]
)
