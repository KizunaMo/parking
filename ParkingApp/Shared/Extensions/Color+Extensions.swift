// Color+Extensions.swift
// ─────────────────────────────────────────────────────────────
// SWIFT LESSON: Extensions let you add new functionality to
// existing types without modifying their source code.
// Here we add a convenience initialiser to SwiftUI's `Color`
// type so we can use CSS-style hex strings: Color(hex: "#3A7BD5")
// ─────────────────────────────────────────────────────────────

import SwiftUI

extension Color {

    /// Initialise from a hex string, e.g. "#FF5733" or "FF5733".
    init(hex: String) {
        // Strip the # prefix if present
        let hex = hex.trimmingCharacters(in: CharacterSet.alphanumerics.inverted)

        // Parse the 6-character hex into an integer
        var int: UInt64 = 0
        Scanner(string: hex).scanHexInt64(&int)

        let r = Double((int & 0xFF0000) >> 16) / 255
        let g = Double((int & 0x00FF00) >>  8) / 255
        let b = Double((int & 0x0000FF)       ) / 255

        self.init(red: r, green: g, blue: b)
    }
}

// MARK: - App-specific semantic colours

extension ShapeStyle where Self == Color {
    /// Equivalent to UIColor.secondarySystemBackground.
    /// Adapts automatically to Light / Dark mode.
    static var secondarySystemBackground: Color {
        Color(uiColor: .secondarySystemBackground)
    }
}
