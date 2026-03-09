// MapView.swift
// ─────────────────────────────────────────────────────────────
// SWIFT LESSON: A SwiftUI View is a struct with a `body`
// property that describes what to display. Views are
// lightweight value types recreated frequently by SwiftUI.
//
// iOS 17 MapKit notes:
//   - Use Map(coordinateRegion:) with a Binding<MKCoordinateRegion>
//   - MapAnnotation is deprecated; use Annotation {} instead
//   - showsUserLocation + userTrackingMode are still available
// ─────────────────────────────────────────────────────────────

import MapKit
import SwiftUI

// MARK: - Main Map View

struct MapView: View {

    // @State creates storage owned by this view.
    // MapViewModel is @Observable so SwiftUI re-renders
    // any view that reads its properties when they change.
    @State private var viewModel = MapViewModel()

    var body: some View {
        ZStack(alignment: .top) {

            // ── Layer 1: Apple Map ──────────────────────────
            ParkingMapContent(viewModel: viewModel)
                .ignoresSafeArea()

            // ── Layer 2: Search bar floating over the map ───
            VStack(spacing: 0) {
                SearchBarView(
                    query: $viewModel.searchQuery,
                    onSearch: { Task { await viewModel.search() } }
                )
                .padding(.horizontal, 16)
                .padding(.top, 8)
                Spacer()
            }

            // ── Layer 3: Floating control buttons ───────────
            VStack {
                Spacer()
                MapControlsView(viewModel: viewModel)
                    .padding(.bottom, 16)
            }
        }
        // .task runs async code when the view appears and
        // automatically cancels it if the view disappears.
        .task { await viewModel.onAppear() }

        // .sheet presents a modal panel from the bottom.
        // `item:` means the sheet is shown when selectedSpot != nil
        // and dismissed when it becomes nil.
        .sheet(item: $viewModel.selectedSpot) { spot in
            ParkingDetailView(spot: spot)
                .presentationDetents([.medium, .large])
                .presentationDragIndicator(.visible)
        }
        .overlay {
            if viewModel.isLoading { LoadingOverlay() }
        }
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

// MARK: - Map Content

/// Wraps the iOS 17 Map view with parking spot annotations.
struct ParkingMapContent: View {

    // SWIFT LESSON: @Bindable creates two-way bindings to an
    // @Observable class without needing @StateObject or @ObservedObject.
    // It is available in iOS 17+.
    @Bindable var viewModel: MapViewModel

    var body: some View {
        // Map(coordinateRegion:) — iOS 14–17 compatible API.
        // The $ prefix creates a Binding so the map can write
        // back to viewModel.region when the user scrolls.
        // SWIFT LESSON: Map(coordinateRegion:annotationItems:annotationContent:)
        // is the iOS 14–16 compatible annotation API. The newer Annotation{}
        // closure syntax only works with Map(initialPosition:) on iOS 17+.
        //
        // annotationItems: takes any RandomAccessCollection of Identifiable items.
        // annotationContent: returns a MapAnnotationProtocol value per item.
        // MapAnnotation lets us embed any SwiftUI View as a custom pin.
        Map(coordinateRegion: $viewModel.region,
            showsUserLocation: true,
            annotationItems: viewModel.spots) { spot in
            MapAnnotation(coordinate: spot.coordinate) {
                ParkingPin(
                    status: spot.availabilityStatus,
                    isSelected: viewModel.selectedSpot?.id == spot.id
                )
                .onTapGesture { viewModel.selectSpot(spot) }
            }
        }
    }
}

// MARK: - Parking Pin

/// The coloured circle shown on the map for each parking spot.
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
            Circle()
                .fill(pinColor.opacity(0.3))
                .frame(width: isSelected ? 48 : 36,
                       height: isSelected ? 48 : 36)

            Circle()
                .fill(pinColor)
                .frame(width: isSelected ? 32 : 24,
                       height: isSelected ? 32 : 24)

            Image(systemName: "p.circle.fill")
                .font(.system(size: isSelected ? 16 : 12))
                .foregroundStyle(.white)
        }
        .animation(.spring(response: 0.3), value: isSelected)
    }
}

// MARK: - Search Bar

struct SearchBarView: View {
    @Binding var query: String
    var onSearch: () -> Void

    var body: some View {
        HStack {
            Image(systemName: "magnifyingglass")
                .foregroundStyle(.secondary)

            TextField("Search parking spots...", text: $query)
                .textFieldStyle(.plain)
                .autocorrectionDisabled()
                .onSubmit { onSearch() }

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
        .shadow(color: .black.opacity(0.1), radius: 4, y: 2)
    }
}

// MARK: - Map Controls

struct MapControlsView: View {
    let viewModel: MapViewModel

    var body: some View {
        HStack(spacing: 16) {
            MapControlButton(icon: "location.fill") {
                viewModel.centerOnUser()
            }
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

// MARK: - Overlays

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

#Preview {
    NavigationStack {
        MapView()
    }
}
