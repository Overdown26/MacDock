// swift-tools-version: 5.9
import PackageDescription

let package = Package(
    name: "MacDock",
    platforms: [
        .macOS(.v13)
    ],
    products: [
        .executable(
            name: "MacDock",
            targets: ["MacDock"])
    ],
    targets: [
        .executableTarget(
            name: "MacDock",
            path: "Sources",
            exclude: ["Info.plist"],
            resources: [
                .copy("../Resources/Languages")
            ]),
        .testTarget(
            name: "MacDockTests",
            dependencies: ["MacDock"],
            path: "Tests/MacDockTests")
    ]
)
