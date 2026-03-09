// MapControlsView.swift
// ─────────────────────────────────────────────────────────────
// ARCHITECTURE LESSON:
// This file only contains our CUSTOM controls — buttons we built.
// Apple's built-in map controls (locate me, zoom, compass, scale)
// are added via .mapControls{} in MapView.swift, NOT here.
// That's the correct separation: MapKit owns its controls,
// we own ours.
//
// To add a new button to the map:
//   1. Add a MapControlButton(...) line in MapControlsView
//   2. Add the corresponding function in MapViewModel
//   Done — MapView.swift never needs to change.
// ─────────────────────────────────────────────────────────────

import SwiftUI

// MARK: - Controls Row

/// Our custom floating button row shown at the bottom of the map.
/// Apple's "locate me" arrow and zoom +/- are handled separately
/// via .mapControls{} in ParkingMapLayer — they live on the
/// right edge just like in Apple Maps.
struct MapControlsView: View {

    let viewModel: MapViewModel

    var body: some View {
        HStack(spacing: 12) {

            // ── Refresh nearby spots ─────────────────────────
            // Reloads parking spots around the current map centre.
            MapControlButton(
                icon: "arrow.clockwise",
                label: "Refresh",
                color: .blue
            ) {
                Task { await viewModel.loadNearbySpots() }
            }

            // ── Long-press hint ──────────────────────────────
            // A small discovery hint — teaches users about the
            // long-press feature without cluttering the UI.
            HintBadge(text: "Hold map\nto add pin")

            // ── Add more buttons here in the future ──────────
            // Example: filter by EV charging, covered, etc.
            // MapControlButton(icon: "bolt.car", label: "EV Only", color: .green) {
            //     viewModel.filterEVOnly()
            // }
        }
        .padding(.horizontal, 16)
    }
}

// MARK: - Reusable Control Button

/// A single labelled circular button.
/// Keeping this as its own struct means every button in the row
/// automatically looks the same — consistent design with zero effort.
struct MapControlButton: View {
    let icon: String
    let label: String
    let color: Color
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            VStack(spacing: 4) {
                Image(systemName: icon)
                    .font(.system(size: 18, weight: .semibold))
                    .foregroundStyle(color)
                    .frame(width: 44, height: 44)
                    .background(.regularMaterial, in: Circle())
                    .shadow(color: .black.opacity(0.15), radius: 4, y: 2)

                Text(label)
                    .font(.caption2)
                    .foregroundStyle(.secondary)
            }
        }
    }
}

// MARK: - Hint Badge

struct HintBadge: View {
    let text: String

    var body: some View {
        Text(text)
            .font(.caption2)
            .multilineTextAlignment(.center)
            .foregroundStyle(.secondary)
            .padding(.horizontal, 10)
            .padding(.vertical, 8)
            .background(.regularMaterial, in: RoundedRectangle(cornerRadius: 10))
            .shadow(color: .black.opacity(0.08), radius: 3, y: 1)
    }
}
