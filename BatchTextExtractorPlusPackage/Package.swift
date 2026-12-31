// swift-tools-version: 6.0
import PackageDescription

let package = Package(
    name: "BatchTextExtractorPlusPackage",
    platforms: [
        .macOS(.v14),
    ],
    products: [
        .library(
            name: "BatchTextExtractorPlusFeature",
            targets: ["BatchTextExtractorPlusFeature"]
        ),
    ],
    targets: [
        .target(
            name: "BatchTextExtractorPlusFeature",
            swiftSettings: [
                .swiftLanguageMode(.v6),
            ]
        ),
    ]
)
