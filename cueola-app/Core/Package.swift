// swift-tools-version:5.9
// Cueola's rules: the show record, the rundown's rows and cues, the words
// each department uses, and the clocks. No screen in here, so `swift test`
// checks every rule on its own.
import PackageDescription

let package = Package(
    name: "CueolaCore",
    platforms: [.iOS(.v17), .macOS(.v14)],
    products: [
        .library(name: "CueolaCore", targets: ["CueolaCore"])
    ],
    targets: [
        .target(name: "CueolaCore", path: "Sources/CueolaCore"),
        .testTarget(name: "CueolaCoreTests", dependencies: ["CueolaCore"], path: "Tests/CueolaCoreTests")
    ]
)
