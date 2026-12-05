// swift-tools-version: 6.0
import PackageDescription

let package = Package(
    name: "DisplayMenu",
    platforms: [
        .macOS(.v14)
    ],
    products: [
        .executable(name: "DisplayMenu", targets: ["DisplayMenu"])
    ],
    targets: [
        .executableTarget(
            name: "DisplayMenu",
            path: "Sources/DisplayMenu"
        )
    ]
)
