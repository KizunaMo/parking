// SearchView.swift
// ─────────────────────────────────────────────────────────────
// SWIFT LESSON: `@FocusState` controls which input field has
// keyboard focus. It's one of SwiftUI's "environment-scoped"
// state wrappers — the system manages the actual focus, we
// just declare our intention.
// ─────────────────────────────────────────────────────────────

import SwiftUI

// MARK: - SearchView

struct SearchView: View {

    // SWIFT LESSON: `@State` is used for local, view-owned state.
    // The property wrapper synthesises a getter and setter so
    // SwiftUI can observe changes.
    @State private var query = ""
    @State private var results: [ParkingSpot] = []
    @State private var isLoading = false
    @State private var searchError: Error?

    // `@FocusState` tied to a Bool — when true the text field is focused
    @FocusState private var isSearchFieldFocused: Bool

    private let service = ParkingService()

    var body: some View {
        NavigationStack {
            VStack(spacing: 0) {

                // ── Search input ─────────────────────────────
                HStack {
                    Image(systemName: "magnifyingglass")
                        .foregroundStyle(.secondary)

                    TextField("Search by name or address", text: $query)
                        .focused($isSearchFieldFocused)
                        .autocorrectionDisabled()
                        .onSubmit { Task { await performSearch() } }

                    if !query.isEmpty {
                        Button { query = ""; results = [] } label: {
                            Image(systemName: "xmark.circle.fill")
                                .foregroundStyle(.secondary)
                        }
                    }
                }
                .padding(12)
                .background(
                    Color(UIColor.secondarySystemBackground),
                    in: RoundedRectangle(cornerRadius: 12)
                )
                .padding(.horizontal, 16)
                .padding(.top, 8)

                // ── Results / States ─────────────────────────
                Group {
                    if isLoading {
                        Spacer()
                        ProgressView("Searching...")
                        Spacer()

                    } else if let error = searchError {
                        Spacer()
                        ErrorStateView(message: error.localizedDescription) {
                            Task { await performSearch() }
                        }
                        Spacer()

                    } else if results.isEmpty && !query.isEmpty {
                        Spacer()
                        NoResultsView(query: query)
                        Spacer()

                    } else {
                        SearchResultsList(results: results)
                    }
                }
            }
            .navigationTitle("Search")
            // Focus the keyboard when this tab appears
            .onAppear { isSearchFieldFocused = true }
        }
    }

    // MARK: - Search Logic

    private func performSearch() async {
        guard !query.trimmingCharacters(in: .whitespaces).isEmpty else { return }
        isLoading = true
        searchError = nil
        defer { isLoading = false }
        do {
            results = try await service.searchSpots(query: query, near: nil)
        } catch {
            searchError = error
        }
    }
}

// MARK: - Results List

struct SearchResultsList: View {
    let results: [ParkingSpot]

    var body: some View {
        List(results) { spot in
            SearchResultRow(spot: spot)
                .listRowSeparator(.hidden)
                .listRowBackground(Color.clear)
        }
        .listStyle(.plain)
        .animation(.default, value: results.map(\.id))
    }
}

// MARK: - Result Row

struct SearchResultRow: View {
    let spot: ParkingSpot
    @State private var showDetail = false

    var body: some View {
        Button { showDetail = true } label: {
            HStack(spacing: 14) {
                // Parking icon
                Image(systemName: "p.circle.fill")
                    .font(.title2)
                    .foregroundStyle(availabilityColor)

                VStack(alignment: .leading, spacing: 4) {
                    Text(spot.name)
                        .font(.headline)
                        .foregroundStyle(.primary)
                    Text(spot.address)
                        .font(.caption)
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
                    HStack(spacing: 8) {
                        Text(spot.formattedPrice)
                            .font(.caption.bold())
                            .foregroundStyle(.blue)
                        Text("•")
                            .foregroundStyle(.secondary)
                        Text(spot.availabilityStatus.label)
                            .font(.caption)
                            .foregroundStyle(availabilityColor)
                    }
                }
                Spacer()

                Image(systemName: "chevron.right")
                    .font(.caption)
                    .foregroundStyle(Color.secondary.opacity(0.5))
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

    private var availabilityColor: Color {
        switch spot.availabilityStatus {
        case .available: return .green
        case .limited:   return .orange
        case .full:       return .red
        case .unknown:   return .gray
        }
    }
}

// MARK: - Empty / Error States

struct NoResultsView: View {
    let query: String
    var body: some View {
        VStack(spacing: 16) {
            Image(systemName: "magnifyingglass")
                .font(.system(size: 48))
                .foregroundStyle(.secondary)
            Text("No results for \"\(query)\"")
                .font(.headline)
            Text("Try a different name or address.")
                .font(.subheadline)
                .foregroundStyle(.secondary)
        }
    }
}

struct ErrorStateView: View {
    let message: String
    let retry: () -> Void
    var body: some View {
        VStack(spacing: 16) {
            Image(systemName: "exclamationmark.triangle")
                .font(.system(size: 48))
                .foregroundStyle(.orange)
            Text(message)
                .font(.subheadline)
                .foregroundStyle(.secondary)
                .multilineTextAlignment(.center)
            Button("Try Again", action: retry)
                .buttonStyle(.borderedProminent)
        }
        .padding(32)
    }
}

// MARK: - Preview

#Preview {
    SearchView()
}
