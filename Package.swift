// swift-tools-version: 6.0
import PackageDescription

let package = Package(
    name: "LocalDesk",
    defaultLocalization: "zh-Hans",
    platforms: [
        .macOS(.v14)
    ],
    products: [
        .executable(name: "LocalDesk", targets: ["LocalDesk"]),
        .library(name: "DayCore", targets: ["DayCore"]),
        .library(name: "LocalStore", targets: ["LocalStore"]),
        .library(name: "DeskApp", targets: ["DeskApp"])
    ],
    targets: [
        .target(name: "DayCore"),
        .target(
            name: "LocalStore",
            dependencies: ["DayCore"],
            linkerSettings: [.linkedLibrary("sqlite3")]
        ),
        .target(
            name: "DeskApp",
            dependencies: ["DayCore", "LocalStore"]
        ),
        .executableTarget(
            name: "LocalDesk",
            dependencies: ["DayCore", "LocalStore", "DeskApp"]
        ),
        .testTarget(name: "DayCoreTests", dependencies: ["DayCore"]),
        .testTarget(
            name: "LocalStoreTests",
            dependencies: ["LocalStore", "DayCore"]
        ),
        .testTarget(
            name: "DeskAppTests",
            dependencies: ["DeskApp", "DayCore", "LocalStore"]
        )
    ],
    swiftLanguageModes: [.v5]
)
