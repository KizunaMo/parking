// ParkingPin.swift
// ─────────────────────────────────────────────────────────────
// ARCHITECTURE LESSON:
// This is a "dumb" component — it receives data and renders UI.
// It has no logic, no networking, no state beyond animation.
// Small focused files like this are easy to read and reuse.
// ─────────────────────────────────────────────────────────────

import SwiftUI

/// The coloured circle pin shown on the map for each parking spot.
///
/// Color meaning:
///   Green  = spaces available
///   Orange = limited (< 10 spaces)
///   Red    = full
///   Gray   = real-time data unknown
struct ParkingPin: View {

    let status: AvailabilityStatus
    let isSelected: Bool

    private var pinColor: Color {
        switch status {
        case .available: return .green
        case .limited:   return .orange
        case .full:      return .red
        case .unknown:   return .gray
        }
    }

    var body: some View {
        ZStack {
            // Outer glow ring — larger when selected
            Circle()
                .fill(pinColor.opacity(0.25))
                .frame(width: isSelected ? 52 : 38,
                       height: isSelected ? 52 : 38)

            // Solid colour core
            Circle()
                .fill(pinColor)
                .frame(width: isSelected ? 34 : 26,
                       height: isSelected ? 34 : 26)
                // Drop shadow makes pin pop off the map
                .shadow(color: pinColor.opacity(0.4), radius: 4, y: 2)

            // "P" parking icon
            Image(systemName: "p.circle.fill")
                .font(.system(size: isSelected ? 18 : 13, weight: .bold))
                .foregroundStyle(.white)
        }
        // SWIFT LESSON: .animation(_:value:) watches `isSelected` and
        // smoothly transitions the sizes when it changes.
        .animation(.spring(response: 0.3, dampingFraction: 0.7), value: isSelected)
    }
}

#Preview {
    HStack(spacing: 20) {
        ParkingPin(status: .available, isSelected: false)
        ParkingPin(status: .limited,   isSelected: true)
        ParkingPin(status: .full,      isSelected: false)
        ParkingPin(status: .unknown,   isSelected: false)
    }
    .padding()
}
