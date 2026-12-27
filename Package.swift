// swift-tools-version:5.9
import PackageDescription

let package = Package(
    name: "mdzip-mac-prev",
    platforms: [.macOS(.v12)],
    dependencies: [
        .package(url: "https://github.com/mdzip-project/mdzip-core-swift.git", exact: "0.2.1"),
    ],
    targets: [
        // Everything but Quick Look, so that the tests can run it.
        .target(
            name: "MDZipPreview",
            dependencies: [.product(name: "MDZip", package: "mdzip-core-swift")]
        ),
        // The extension's binary. scripts/build.sh puts it in an .appex.
        .executableTarget(name: "MDZipPreviewExtension", dependencies: ["MDZipPreview"]),
        .testTarget(name: "MDZipPreviewTests", dependencies: ["MDZipPreview"]),
    ]
)
