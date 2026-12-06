// swift-tools-version:5.9
// Flowmingo's rules: the motion, the controls and the script rows.
// No screen in here, so `swift test` checks every rule on its own.
import PackageDescription

let package = Package(
    name: "FlowmingoCore",
    platforms: [.iOS(.v17), .macOS(.v14)],
    products: [
        .library(name: "FlowmingoCore", targets: ["FlowmingoCore"])
    ],
    targets: [
        .target(name: "FlowmingoCore", path: "Sources/FlowmingoCore"),
        .testTarget(name: "FlowmingoCoreTests", dependencies: ["FlowmingoCore"], path: "Tests/FlowmingoCoreTests")
    ]
)
