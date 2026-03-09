// MapControlsView.swift
// ─────────────────────────────────────────────────────────────
// ARCHITECTURE LESSON:
// Pulling UI components into their own files has two benefits:
//   1. MapView.swift stays short and easy to scan
//   2. You can add/change controls here without touching the map
// ─────────────────────────────────────────────────────────────

import SwiftUI

// MARK: - Controls Row

/// The floating button row at the bottom of the map.
struct MapControlsView: View {

    // SWIFT LESSON: We pass the ViewModel as a plain `let` here
    // because MapControlsView only CALLS functions on it —
    // it doesn't need a @Binding or @Bindable because it doesn't
    // directly mutate any stored property.
    let viewModel: MapViewModel

    var body: some View {
        HStack(spacing: 12) {
            // ── My Location ──────────────────────────────────
            MapControlButton(
                icon: "location.fill",
                label: "My Location",
                color: .blue
            ) {
                viewModel.centerOnUser()
            }

            // ── Refresh nearby spots ─────────────────────────
            MapControlButton(
                icon: "arrow.clockwise",
                label: "Refresh",
                color: .blue
            ) {
                Task { await viewModel.loadNearbySpots() }
            }

            // ── Long-press hint ──────────────────────────────
            // SWIFT LESSON: A small hint label teaches new users
            // about features they might not discover on their own.
            HintBadge(text: "Hold map\nto add pin")
        }
        .padding(.horizontal, 16)
    }
}

// MARK: - Reusable Control Button

/// A single circular floating button used in MapControlsView.
/// Making this its own struct means we can add more buttons
/// later by just adding one line to MapControlsView.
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
