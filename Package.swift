// swift-tools-version: 6.2
import PackageDescription

let package = Package(
    name: "CueframeKit",
    platforms: [.iOS(.v18), .macOS(.v15)],
    products: [.library(name: "CueframeKit", targets: ["CueframeKit"])],
    dependencies: [
        .package(
            url: "https://github.com/kitlangton/scrawl.git",
            revision: "706ea6e45ac4486781f566e0473e04d8da30101a")
    ],
    targets: [
        .target(
            name: "CueframeKit", dependencies: [.product(name: "ScrawlKit", package: "scrawl")],
            swiftSettings: [.swiftLanguageMode(.v5)])
    ]
)
