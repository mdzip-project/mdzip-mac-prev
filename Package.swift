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
        // What the thumbnails show and how. Apart from the preview, which needs WebKit.
        .target(
            name: "MDZipThumbnail",
            dependencies: [.product(name: "MDZip", package: "mdzip-core-swift")]
        ),
        // The extensions' binaries. scripts/build.sh puts each in an .appex.
        .executableTarget(name: "MDZipPreviewExtension", dependencies: ["MDZipPreview"]),
        .executableTarget(
            name: "MDZipThumbnailExtension", dependencies: ["MDZipThumbnail"],
            // As Xcode links every extension: see main.swift.
            linkerSettings: [.unsafeFlags(["-Xlinker", "-e", "-Xlinker", "_NSExtensionMain"])]
        ),
        .testTarget(name: "MDZipPreviewTests", dependencies: ["MDZipPreview"]),
        .testTarget(name: "MDZipThumbnailTests", dependencies: ["MDZipThumbnail"], exclude: ["Files"]),
    ]
)
