// swift-tools-version: 5.9
import PackageDescription

let package = Package(
    name: "Geomagnetism",
    platforms: [
        .iOS(.v17),
        .watchOS(.v10),
        .macOS(.v13),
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
