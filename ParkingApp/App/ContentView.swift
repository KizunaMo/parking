// ContentView.swift
// ─────────────────────────────────────────────────────────────
// SWIFT LESSON: `TabView` is SwiftUI's built-in tab bar.
// We use `.tabItem` (iOS 17 compatible) instead of the newer
// `Tab {}` syntax which requires iOS 18+.
// ─────────────────────────────────────────────────────────────

import SwiftUI

struct ContentView: View {

    // FavoritesStore is created once here and injected into all
    // child views via the SwiftUI Environment.
    @State private var favorites = FavoritesStore()

    var body: some View {
        // SWIFT LESSON: TabView + .tabItem is the iOS 17-compatible
        // way to build a tab bar. The Tab {} syntax is iOS 18+ only.
        TabView {
            // ── Tab 1: Map ───────────────────────────────────
            NavigationStack {
                MapView()
            }
            .tabItem {
                Label("Map", systemImage: "map.fill")
            }

            // ── Tab 2: Search ────────────────────────────────
            SearchView()
                .tabItem {
                    Label("Search", systemImage: "magnifyingglass")
                }

            // ── Tab 3: Favourites ────────────────────────────
            FavoritesView()
                .tabItem {
                    Label("Favourites", systemImage: "heart.fill")
                }
        }
        // Inject the shared FavoritesStore into the environment
        // so all tabs can read/write the same favourites data.
        .environment(favorites)
        .tint(.blue)
    }
}

#Preview {
    ContentView()
}
