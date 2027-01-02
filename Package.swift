// swift-tools-version: 6.4

import PackageDescription

let package = Package(
    name: "BellpullWorkspace",
    defaultLocalization: "en",
    platforms: [.macOS(.v26)],
    products: [
        .library(name: "BellpullKit", targets: ["BellpullKit"]),
        .executable(name: "BellpullHello", targets: ["BellpullHello"]),
        .executable(name: "UUIDGenerator", targets: ["UUIDGenerator"]),
        .library(name: "FileIndexing", targets: ["FileIndexing"]),
        .library(name: "DictationCore", targets: ["DictationCore"]),
        .library(name: "ProcessIO", targets: ["ProcessIO"])
    ],
    dependencies: [
        .package(path: "Packages/CalculatorEngine"),
        .package(path: "Packages/SyntaxHighlighting")
    ],
    targets: [
        .target(name: "BellpullKit", dependencies: ["ProcessIO"]),
        .executableTarget(name: "BellpullHello", dependencies: ["BellpullKit"]),
        .executableTarget(name: "UUIDGenerator", dependencies: ["BellpullKit"], path: "Helpers/UUIDGenerator"),
        .target(name: "FileIndexing"),
        .target(name: "DictationCore"),
        .target(name: "ProcessIO"),
        .target(
            name: "Bellpull",
            dependencies: [
                "CalculatorEngine", "SyntaxHighlighting", "FileIndexing", "DictationCore", "ProcessIO", "BellpullKit"
            ],
            path: "Bellpull",
            exclude: [
                "Assets.xcassets", "bellpull.icon", "Info.plist", "Bellpull.entitlements"
            ],
            resources: [
                .process("Resources/Localizable.xcstrings"), .process("Resources/InfoPlist.xcstrings"),
                .process("Resources/ServicesMenu.xcstrings"),
                .copy("Resources/EmojiKeywords"), .copy("Resources/RaycastExtensions"),
                .copy("Resources/NowPlaying.js"), .copy("Resources/RaycastRuntime.generated.js")
            ]),
        .executableTarget(name: "ClipboardTextHelper", path: "Helpers/ClipboardTextHelper"),
        .executableTarget(
            name: "FileIndexHelper", dependencies: ["FileIndexing"], path: "Helpers/FileIndexHelper"),
        .executableTarget(
            name: "DictationHelper", dependencies: ["DictationCore", "ProcessIO"],
            path: "Helpers/DictationHelper", exclude: ["Info.plist"]),
        .testTarget(
            name: "BellpullTests",
            dependencies: [
                "Bellpull", "CalculatorEngine", "FileIndexing", "DictationCore", "ProcessIO",
                "ClipboardTextHelper", "DictationHelper", "UUIDGenerator"
            ],
            resources: [.copy("Fixtures")]),
        .testTarget(
            name: "BellpullEndToEndTests", exclude: ["Fixtures", "BellpullEndToEndTests.entitlements"]),
        .testTarget(
            name: "CalculatorEngineTests", dependencies: ["CalculatorEngine"],
            path: "Packages/CalculatorEngine/Tests/CalculatorEngineTests"),
        .testTarget(
            name: "SyntaxHighlightingTests", dependencies: ["SyntaxHighlighting"],
            path: "Packages/SyntaxHighlighting/Tests/SyntaxHighlightingTests")
    ]
)
