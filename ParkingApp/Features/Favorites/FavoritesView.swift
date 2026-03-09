// FavoritesView.swift
// ─────────────────────────────────────────────────────────────
// SWIFT LESSON: This screen shows the user's saved (favorited)
// parking spots. Key concept: `@AppStorage` persists data in
// UserDefaults so it survives app restarts — no database needed
// for simple key-value data.
// ─────────────────────────────────────────────────────────────

import SwiftUI

// MARK: - FavoritesStore

/// A simple store that persists favourite spot IDs.
/// @Observable + @MainActor follows the same pattern as BaseViewModel.
@MainActor
@Observable
final class FavoritesStore {

    // SWIFT LESSON: `private(set)` means anyone can READ this
    // property, but only this class can WRITE to it.
    private(set) var favoriteIDs: Set<UUID> = []

    // The UserDefaults key we save our data under.
    private let storageKey = "favorite_spot_ids"

    init() {
        load()
    }

    // MARK: - Public API

    func isFavorite(_ spot: ParkingSpot) -> Bool {
        favoriteIDs.contains(spot.id)
    }

    func toggle(_ spot: ParkingSpot) {
        if favoriteIDs.contains(spot.id) {
            favoriteIDs.remove(spot.id)
        } else {
            favoriteIDs.insert(spot.id)
        }
        save()
    }

    // MARK: - Persistence

    /// Encode UUIDs as JSON strings and write to UserDefaults.
    private func save() {
        let strings = favoriteIDs.map { $0.uuidString }
        UserDefaults.standard.set(strings, forKey: storageKey)
    }

    /// Read UUIDs back from UserDefaults on app launch.
    private func load() {
        guard let strings = UserDefaults.standard.stringArray(forKey: storageKey) else { return }
        favoriteIDs = Set(strings.compactMap { UUID(uuidString: $0) })
    }
}

// MARK: - FavoritesView

struct FavoritesView: View {

    // SWIFT LESSON: `@Environment` reads a value injected from
    // a parent view. We inject FavoritesStore in ContentView so
    // it's available everywhere via the environment.
    @Environment(FavoritesStore.self) private var favorites

    // All sample spots filtered to favourited ones
    private var favoriteSpots: [ParkingSpot] {
        ParkingSpot.samples.filter { favorites.isFavorite($0) }
    }

    var body: some View {
        NavigationStack {
            Group {
                if favoriteSpots.isEmpty {
                    // ── Empty state ──────────────────────────
                    EmptyFavoritesView()
                } else {
                    // ── List of favourite spots ──────────────
                    List(favoriteSpots) { spot in
                        FavoriteRow(spot: spot)
                            .listRowSeparator(.hidden)
                            .listRowBackground(Color.clear)
                    }
                    .listStyle(.plain)
                }
            }
            .navigationTitle("Favourites")
        }
    }
}

// MARK: - Favourite Row Card

struct FavoriteRow: View {
    let spot: ParkingSpot

    @Environment(FavoritesStore.self) private var favorites
    @State private var showDetail = false

    var body: some View {
        Button { showDetail = true } label: {
            HStack(spacing: 14) {
                // Coloured circle indicator
                Circle()
                    .fill(statusColor)
                    .frame(width: 12, height: 12)

                VStack(alignment: .leading, spacing: 4) {
                    Text(spot.name)
                        .font(.headline)
                        .foregroundStyle(.primary)
                    Text(spot.address)
                        .font(.caption)
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
                    Text(spot.formattedPrice)
                        .font(.caption.bold())
                        .foregroundStyle(.blue)
                }

                Spacer()

                // Un-favourite heart button
                Button {
                    favorites.toggle(spot)
                } label: {
                    Image(systemName: "heart.fill")
                        .foregroundStyle(.red)
                }
                .buttonStyle(.plain)
            }
            .padding(14)
            .background(
                Color(UIColor.secondarySystemBackground),
                in: RoundedRectangle(cornerRadius: 14)
            )
        }
        .buttonStyle(.plain)
        .sheet(isPresented: $showDetail) {
            ParkingDetailView(spot: spot)
                .presentationDetents([.medium, .large])
        }
    }

    private var statusColor: Color {
        switch spot.availabilityStatus {
        case .available: return .green
        case .limited:   return .orange
        case .full:       return .red
        case .unknown:   return .gray
        }
    }
}

// MARK: - Empty State

struct EmptyFavoritesView: View {
    var body: some View {
        VStack(spacing: 20) {
            Image(systemName: "heart.slash")
                .font(.system(size: 64))
                .foregroundStyle(.secondary)

            Text("No Favourites Yet")
                .font(.title2.bold())

            Text("Tap the heart icon on any parking spot\nto save it here for quick access.")
                .font(.subheadline)
                .foregroundStyle(.secondary)
                .multilineTextAlignment(.center)
        }
        .padding(40)
    }
}

// MARK: - Preview

#Preview {
    FavoritesView()
        .environment(FavoritesStore())
}
