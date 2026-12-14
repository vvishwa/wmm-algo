// swift-tools-version: 5.9
import PackageDescription

let package = Package(
    name: "Geomagnetism",
    platforms: [
        .iOS(.v16),
        .watchOS(.v9),
        .macOS(.v12),
    ],
    products: [
        .library(name: "Geomagnetism", targets: ["Geomagnetism"]),
    ],
    targets: [
        .target(
            name: "Geomagnetism",
            resources: [
                .copy("Resources"),
            ]
        ),
        .testTarget(
            name: "GeomagnetismTests",
            dependencies: ["Geomagnetism"]
        ),
    ]
)
