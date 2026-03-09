// swift-tools-version: 6.0
// ─────────────────────────────────────────────────────────────
// ParkingApp — Swift Package manifest
//
// This Package.swift is used so Xcode can resolve AMOKit as a
// LOCAL Swift Package dependency without needing a remote URL.
//
// HOW TO USE:
//   1. Open Xcode → File → New → Project → iOS App
//   2. Name it "ParkingApp", SwiftUI interface, Swift language
//   3. Save into /Users/amo/Swift/ParkingApp/
//   4. In Xcode: File → Add Package Dependencies…
//      → click "Add Local…" → select /Users/amo/Swift/AMOKit
//   5. In your target's "Frameworks and Libraries" add AMOKit
//   6. Copy all .swift files from ParkingApp/ folder into Xcode
//
// ALTERNATIVELY: open this folder as a Swift Package in Xcode
// and the dependency is auto-resolved.
// ─────────────────────────────────────────────────────────────

import PackageDescription

let package = Package(
    name: "ParkingApp",
    platforms: [
        .iOS(.v17)
    ],
    dependencies: [
        // LOCAL dependency — points to the sibling AMOKit folder.
        // This means changes to AMOKit are immediately reflected
        // in ParkingApp without publishing to a remote registry.
        .package(path: "../AMOKit")
    ],
    targets: [
        .executableTarget(
            name: "ParkingApp",
            dependencies: [
                // Import the full AMOKit umbrella module
                .product(name: "AMOKit", package: "AMOKit")
            ],
            path: "ParkingApp",
            swiftSettings: [
                // Strict concurrency checking — ensures we don't
                // accidentally share mutable state across threads.
                .swiftLanguageMode(.v6)
            ]
        )
    ]
)
