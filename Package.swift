// swift-tools-version: 6.0
import Foundation
import PackageDescription

// This machine has Command Line Tools rather than a full Xcode install. The
// Swift Testing framework ships with the CLT but lives outside the default
// search paths, so teach the test target where to find it when necessary.
// With a full Xcode installation these flags are omitted.
let cltFrameworks = "/Library/Developer/CommandLineTools/Library/Developer/Frameworks"
let cltUserLib = "/Library/Developer/CommandLineTools/Library/Developer/usr/lib"
let hasStandaloneTesting = FileManager.default.fileExists(atPath: cltFrameworks + "/Testing.framework")

var testSwiftSettings: [SwiftSetting] = [.swiftLanguageMode(.v5)]
var testLinkerSettings: [LinkerSetting] = []
if hasStandaloneTesting {
    testSwiftSettings.append(.unsafeFlags(["-F", cltFrameworks]))
    testLinkerSettings.append(.unsafeFlags([
        "-F", cltFrameworks,
        "-framework", "Testing",
        "-Xlinker", "-rpath", "-Xlinker", cltFrameworks,
        "-Xlinker", "-rpath", "-Xlinker", cltUserLib
    ]))
}

let package = Package(
    name: "Slate",
    defaultLocalization: "en",
    platforms: [
        // macOS 14 (Sonoma) gives us Observation, MenuBarExtra,
        // ContentUnavailableView and the modern SwiftUI APIs we rely on.
        .macOS(.v14)
    ],
    products: [
        .executable(name: "Slate", targets: ["Slate"]),
        .library(name: "SlateCore", targets: ["SlateCore"]),
        .library(name: "SlateUI", targets: ["SlateUI"])
    ],
    targets: [
        // Domain, application logic and persistence. No SwiftUI.
        .target(
            name: "SlateCore",
            swiftSettings: [.swiftLanguageMode(.v5)]
        ),
        // Design system, navigation and feature views.
        .target(
            name: "SlateUI",
            dependencies: ["SlateCore"],
            resources: [.process("Resources")],
            swiftSettings: [.swiftLanguageMode(.v5)]
        ),
        // The shipped app and platform integration shell.
        .executableTarget(
            name: "Slate",
            dependencies: ["SlateCore", "SlateUI"],
            swiftSettings: [.swiftLanguageMode(.v5)]
        ),
        // Internal tool used to render off-screen snapshots while developing
        // on a machine without Xcode previews. Never shipped.
        .executableTarget(
            name: "SlateSnapshot",
            dependencies: ["SlateCore", "SlateUI"],
            path: "Tools/SlateSnapshot",
            swiftSettings: [.swiftLanguageMode(.v5)]
        ),
        // Test suites are a plain library plus a tiny runner because this
        // Command Line Tools installation has no XCTest and no `xctest`
        // launcher, which is what `swift test` needs. `swift run SlateTests`
        // executes the same Swift Testing suites. With full Xcode installed the
        // target can be switched back to `.testTarget` unchanged.
        .target(
            name: "SlateCoreTests",
            dependencies: ["SlateCore"],
            path: "Tests/SlateCoreTests",
            swiftSettings: testSwiftSettings,
            linkerSettings: testLinkerSettings
        ),
        .executableTarget(
            name: "SlateTestRunner",
            dependencies: ["SlateCoreTests"],
            path: "Tools/SlateTestRunner",
            swiftSettings: testSwiftSettings,
            linkerSettings: testLinkerSettings
        )
    ]
)
