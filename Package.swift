// swift-tools-version: 5.9

import PackageDescription

let package = Package(
    name: "TransparentClock",
    platforms: [
        .macOS(.v12)
    ],
    dependencies: [
        // In-app updates (https://sparkle-project.org). build.sh copies Sparkle.framework into
        // Contents/Frameworks; the rpath below lets the executable find it there.
        .package(url: "https://github.com/sparkle-project/Sparkle", from: "2.6.0"),
    ],
    targets: [
        .executableTarget(
            name: "TransparentClock",
            dependencies: [
                .product(name: "Sparkle", package: "Sparkle"),
            ],
            linkerSettings: [
                .unsafeFlags(["-Xlinker", "-rpath", "-Xlinker", "@executable_path/../Frameworks"]),
            ]
        ),
    ]
)
