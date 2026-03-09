// FavoriteButton.swift
// ─────────────────────────────────────────────────────────────
// SWIFT LESSON: This is a reusable component — a small building
// block used in multiple places (map sheet, search results, etc.)
//
// Design pattern: "single source of truth"
//   - FavoritesStore holds the state
//   - This button reads and writes to it
//   - Every view that shows this button sees the same state
// ─────────────────────────────────────────────────────────────

import SwiftUI

/// A heart button that toggles a parking spot's favourite status.
struct FavoriteButton: View {

    let spot: ParkingSpot

    // Read the shared FavoritesStore from the environment
    @Environment(FavoritesStore.self) private var favorites

    private var isFav: Bool { favorites.isFavorite(spot) }

    var body: some View {
        Button {
            // Toggle with a haptic feedback tap
            let impact = UIImpactFeedbackGenerator(style: .light)
            impact.impactOccurred()
            favorites.toggle(spot)
        } label: {
            // SWIFT LESSON: Ternary operator `condition ? a : b`
            // picks between two values. Here it swaps the icon
            // and colour based on whether the spot is favourited.
            Image(systemName: isFav ? "heart.fill" : "heart")
                .font(.title3)
                .foregroundStyle(isFav ? .red : .secondary)
                // symbolEffect animates system symbol transitions
                .symbolEffect(.bounce, value: isFav)
        }
        .buttonStyle(.plain)
        // Accessibility label so VoiceOver describes the button correctly
        .accessibilityLabel(isFav ? "Remove from favourites" : "Add to favourites")
    }
}
