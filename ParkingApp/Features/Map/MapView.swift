// MapView.swift
// ─────────────────────────────────────────────────────────────
// SWIFT LESSON: A SwiftUI View is a struct with a `body`
// property that describes what to display. Views are
// lightweight and recreated frequently — SwiftUI only
// re-renders the parts that changed.
//
// `@State` — local mutable state owned by this view.
// `@Environment` — value injected from a parent view.
// ─────────────────────────────────────────────────────────────

import MapKit
import SwiftUI

// MARK: - Main Map View

struct MapView: View {

    // SWIFT LESSON: @State creates storage for a value inside
    // the view. When it changes, SwiftUI re-renders this view.
    // We instantiate the ViewModel once here.
    @State private var viewModel = MapViewModel()

    var body: some View {
        // ZStack layers views on top of each other.
        // Order matters: first item is at the bottom.
        ZStack(alignment: .top) {

            // ── Layer 1: Apple Map ──────────────────────────
            ParkingMapContent(viewModel: viewModel)
                .ignoresSafeArea()  // Map fills the entire screen

            // ── Layer 2: Search bar (floating on top of map) ─
            VStack(spacing: 0) {
                SearchBarView(
                    query: $viewModel.searchQuery,
                    onSearch: {
                        Task { await viewModel.search() }
                    }
                )
                .padding(.horizontal, 16)
                .padding(.top, 8)

                Spacer()  // Push everything else down
            }

            // ── Layer 3: Bottom button row ──────────────────
            VStack {
                Spacer()
                MapControlsView(viewModel: viewModel)
                    .padding(.bottom, 16)
            }
        }
        // SWIFT LESSON: .task { } is SwiftUI's way to run async
        // code when a view appears. It automatically cancels if
        // the view disappears before the task finishes.
        .task {
            await viewModel.onAppear()
        }
        // .sheet presents a modal panel sliding up from the bottom.
        // `item:` means the sheet appears when selectedSpot != nil.
        .sheet(item: $viewModel.selectedSpot) { spot in
            ParkingDetailView(spot: spot)
                // detents control the sheet's snap heights
                .presentationDetents([.medium, .large])
                .presentationDragIndicator(.visible)
        }
        // Show a loading overlay while fetching spots
        .overlay {
            if viewModel.isLoading {
                LoadingOverlay()
            }
        }
        // Show an error banner if something goes wrong
        .overlay(alignment: .top) {
            if let error = viewModel.error {
                ErrorBanner(message: error.localizedDescription)
                    .padding(.top, 100)
                    .transition(.move(edge: .top).combined(with: .opacity))
            }
        }
        .animation(.easeInOut, value: viewModel.error != nil)
        .navigationTitle("Find Parking")
        .navigationBarTitleDisplayMode(.inline)
    }
}

// MARK: - Map Content (the actual MapKit view)

/// Wraps the new iOS 17 `Map` view with parking annotations.
struct ParkingMapContent: View {

    // SWIFT LESSON: `@Bindable` lets us create two-way bindings
    // to properties inside an @Observable class.
    @Bindable var viewModel: MapViewModel

    var body: some View {
        // iOS 17+ Map API — much more powerful than the old MKMapView.
        // `position` binds the camera position to our region state.
        Map(
            coordinateRegion: $viewModel.region,
            showsUserLocation: true,       // Blue dot for user position
            userTrackingMode: .constant(.none)
        ) {
            // Render each parking spot as a custom annotation.
            // `ForEach` iterates over the array — `id: \.id` tells
            // SwiftUI how to uniquely identify each item.
            ForEach(viewModel.spots) { spot in
                // Annotation = custom view pinned to a coordinate
                Annotation(spot.name, coordinate: spot.coordinate) {
                    ParkingPin(
                        status: spot.availabilityStatus,
                        isSelected: viewModel.selectedSpot?.id == spot.id
                    )
                    .onTapGesture {
                        viewModel.selectSpot(spot)
                    }
                }
            }
        }
    }
}

// MARK: - Parking Pin (custom annotation view)

/// The coloured circle pin shown on the map for each parking spot.
struct ParkingPin: View {

    let status: AvailabilityStatus
    let isSelected: Bool

    // Derived colour from the status
    private var pinColor: Color {
        switch status {
        case .available: return .green
        case .limited:   return .orange
        case .full:       return Color.red
        case .unknown:   return .gray
        }
    }

    var body: some View {
        ZStack {
            // Outer ring (larger when selected)
            Circle()
                .fill(pinColor.opacity(0.3))
                .frame(width: isSelected ? 48 : 36,
                       height: isSelected ? 48 : 36)

            // Inner filled circle
            Circle()
                .fill(pinColor)
                .frame(width: isSelected ? 32 : 24,
                       height: isSelected ? 32 : 24)

            // Parking "P" icon
            Image(systemName: "p.circle.fill")
                .font(.system(size: isSelected ? 16 : 12))
                .foregroundStyle(.white)
        }
        // .animation smoothly transitions between selected/deselected
        .animation(.spring(response: 0.3), value: isSelected)
    }
}

// MARK: - Search Bar

struct SearchBarView: View {
    // `Binding<String>` is a two-way connection to the parent's state.
    // The $ prefix creates a binding from a @State or @Bindable var.
    @Binding var query: String
    var onSearch: () -> Void

    var body: some View {
        HStack {
            Image(systemName: "magnifyingglass")
                .foregroundStyle(.secondary)

            // TextField with a placeholder and two-way binding
            TextField("Search parking spots...", text: $query)
                .textFieldStyle(.plain)
                .autocorrectionDisabled()
                // Submit = user tapped "Search" on the keyboard
                .onSubmit { onSearch() }

            // Clear button — only visible when there's text
            if !query.isEmpty {
                Button {
                    query = ""
                    onSearch()
                } label: {
                    Image(systemName: "xmark.circle.fill")
                        .foregroundStyle(.secondary)
                }
            }
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 10)
        .background(.regularMaterial, in: RoundedRectangle(cornerRadius: 12))
        // .shadow adds a drop shadow beneath the search bar
        .shadow(color: .black.opacity(0.1), radius: 4, y: 2)
    }
}

// MARK: - Map Controls

/// Floating action buttons in the bottom-centre of the map.
struct MapControlsView: View {
    let viewModel: MapViewModel

    var body: some View {
        HStack(spacing: 16) {
            // "My Location" button
            MapControlButton(icon: "location.fill") {
                viewModel.centerOnUser()
            }

            // "Refresh" button
            MapControlButton(icon: "arrow.clockwise") {
                Task { await viewModel.loadNearbySpots() }
            }
        }
    }
}

struct MapControlButton: View {
    let icon: String
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            Image(systemName: icon)
                .font(.system(size: 18, weight: .semibold))
                .foregroundStyle(.blue)
                .frame(width: 44, height: 44)
                .background(.regularMaterial, in: Circle())
                .shadow(color: .black.opacity(0.15), radius: 4, y: 2)
        }
    }
}

// MARK: - Loading Overlay

struct LoadingOverlay: View {
    var body: some View {
        ZStack {
            Color.black.opacity(0.2).ignoresSafeArea()
            ProgressView("Loading parking...")
                .padding(20)
                .background(.regularMaterial, in: RoundedRectangle(cornerRadius: 12))
        }
    }
}

// MARK: - Error Banner

struct ErrorBanner: View {
    let message: String

    var body: some View {
        Text(message)
            .font(.subheadline)
            .foregroundStyle(.white)
            .padding(.horizontal, 16)
            .padding(.vertical, 10)
            .background(Color.red, in: RoundedRectangle(cornerRadius: 10))
            .padding(.horizontal, 16)
    }
}

// MARK: - Preview

// SWIFT LESSON: #Preview is Xcode's canvas renderer.
// It lets you see exactly what the UI looks like without
// launching the simulator. Faster iteration!
#Preview {
    NavigationStack {
        MapView()
    }
}
