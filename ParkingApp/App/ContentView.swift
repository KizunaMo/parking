// ContentView.swift
// ─────────────────────────────────────────────────────────────
// SWIFT LESSON: `TabView` is SwiftUI's built-in tab bar.
// Each `Tab` has a label (shown at the bottom) and content.
// The `.tabItem` modifier provides the icon and text.
// ─────────────────────────────────────────────────────────────

import SwiftUI

struct ContentView: View {

    // FavoritesStore is created once here and shared down to all
    // child views via the SwiftUI Environment.
    // Any child view can access it with:
    //   @Environment(FavoritesStore.self) private var favorites
    @State private var favorites = FavoritesStore()

    var body: some View {
        TabView {
            // ── Tab 1: Map ───────────────────────────────────
            Tab("Map", systemImage: "map.fill") {
                NavigationStack {
                    MapView()
                }
            }

            // ── Tab 2: Search ────────────────────────────────
            Tab("Search", systemImage: "magnifyingglass") {
                SearchView()
            }

            // ── Tab 3: Favourites ────────────────────────────
            Tab("Favourites", systemImage: "heart.fill") {
                FavoritesView()
            }
        }
        // Inject the shared store so all tabs see the same data
        .environment(favorites)
        // Use the iOS 17 tab bar style
        .tint(.blue)
    }
}

#Preview {
    ContentView()
}
