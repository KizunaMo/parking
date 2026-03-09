// MapView.swift
// ─────────────────────────────────────────────────────────────
// ARCHITECTURE LESSON:
// MapView is a "thin" view — it only lays out UI and wires
// user actions to the ViewModel. All logic lives in MapViewModel.
//
// Structure of this file:
//   1. MapView          — the full screen (search + map + controls)
//   2. ParkingMapLayer  — just the Map + annotations + long-press
//   3. SearchBarView    — the floating search input
//   4. LoadingOverlay   — semi-transparent spinner
//   5. ErrorBanner      — red error toast
//
// Each section is separated by // MARK: comments so you can
// jump between them quickly in Xcode (use the jump bar at top).
//
// NEW iOS 17 MapKit API:
// We now use Map(position:) with MapReader instead of the old
// Map(coordinateRegion:annotationItems:) API. Benefits:
//   ✅ Fully interactive — pan, zoom, rotate work naturally
//   ✅ Annotation{} closure syntax — cleaner code
//   ✅ Long-press gives us the real map coordinate directly
//   ✅ Better performance with many annotations
// ─────────────────────────────────────────────────────────────

import MapKit
import SwiftUI

// MARK: - Map View (Main Screen)

struct MapView: View {

    // SWIFT LESSON: @State creates this ViewModel once and keeps
    // it alive for the entire time MapView is on screen.
    // When the ViewModel's @Observable properties change,
    // only the parts of the View that READ those properties
    // are re-rendered — very efficient.
    @State private var viewModel = MapViewModel()

    var body: some View {
        // SWIFT LESSON: ZStack layers views on top of each other.
        // The first child is at the bottom, last child is on top.
        ZStack(alignment: .top) {

            // ── Layer 1 (bottom): The interactive map ────────
            ParkingMapLayer(viewModel: viewModel)
                .ignoresSafeArea() // extend under status bar + home indicator

            // ── Layer 2: Floating search bar ─────────────────
            VStack(spacing: 0) {
                SearchBarView(
                    query: $viewModel.searchQuery,
                    onSearch: { Task { await viewModel.search() } }
                )
                .padding(.horizontal, 16)
                .padding(.top, 8)
                Spacer()
            }

            // ── Layer 3 (top): Floating control buttons ──────
            VStack {
                Spacer()
                MapControlsView(viewModel: viewModel)
                    .padding(.bottom, 24)
            }
        }

        // ── Lifecycle ─────────────────────────────────────────
        // .task runs when the view appears and is automatically
        // cancelled if the view disappears (e.g. tab switch).
        .task { await viewModel.onAppear() }

        // ── Sheets ────────────────────────────────────────────
        // SWIFT LESSON: `.sheet(item:)` shows a sheet when the
        // bound value is non-nil and dismisses it when set to nil.
        // This is cleaner than managing a separate Bool flag.

        .sheet(item: $viewModel.selectedSpot) { spot in
            ParkingDetailView(spot: spot)
                .presentationDetents([.medium, .large])
                .presentationDragIndicator(.visible)
        }

        .sheet(isPresented: $viewModel.isAddingPin) {
            AddPinSheet { title, note in
                viewModel.addPin(title: title, note: note)
            } onCancel: {
                viewModel.isAddingPin = false
                viewModel.pendingPinCoordinate = nil
            }
            .presentationDetents([.medium])
        }

        .sheet(item: $viewModel.editingPin) { pin in
            EditPinSheet(pin: pin) { updated in
                viewModel.updatePin(updated)
            } onDelete: {
                viewModel.deletePin(pin)
            }
            .presentationDetents([.medium])
        }

        // ── Overlays ──────────────────────────────────────────
        .overlay {
            if viewModel.isLoading {
                LoadingOverlay()
            }
        }
        .overlay(alignment: .top) {
            if let error = viewModel.error {
                ErrorBanner(message: error.localizedDescription)
                    .padding(.top, 100)
                    .transition(.move(edge: .top).combined(with: .opacity))
            }
        }
        .animation(.easeInOut, value: viewModel.error != nil)

        // ── Navigation ────────────────────────────────────────
        .navigationTitle("Find Parking")
        .navigationBarTitleDisplayMode(.inline)
    }
}

// MARK: - Map Layer

/// Renders the interactive map with all annotations and handles
/// long-press to drop custom pins.
///
/// Separated from MapView so the map code stays focused.
struct ParkingMapLayer: View {

    @Bindable var viewModel: MapViewModel

    // SWIFT LESSON: This @State stores the finger's screen position
    // while the user is holding down. It lives here (in the View)
    // because it is purely about tracking a touch — not business logic.
    @State private var pressLocation: CGPoint = .zero

    var body: some View {
        // MapReader gives us `proxy` — the bridge between screen
        // pixels and real GPS coordinates on the map.
        MapReader { proxy in
            Map(position: $viewModel.cameraPosition) {

                // ── Built-in blue GPS dot ────────────────────
                // UserAnnotation() renders Apple's standard blue
                // pulsing circle that shows "you are here".
                UserAnnotation()

                // ── Parking spot pins ────────────────────────
                ForEach(viewModel.spots) { spot in
                    Annotation(spot.name, coordinate: spot.coordinate, anchor: .bottom) {
                        ParkingPin(
                            status: spot.availabilityStatus,
                            isSelected: viewModel.selectedSpot?.id == spot.id
                        )
                        .onTapGesture { viewModel.selectSpot(spot) }
                    }
                }

                // ── User's custom pins ───────────────────────
                ForEach(viewModel.customPins) { pin in
                    Annotation(pin.title, coordinate: pin.coordinate, anchor: .bottom) {
                        CustomPinView(pin: pin)
                            .onTapGesture { viewModel.editPin(pin) }
                    }
                }
            }
            .mapStyle(.standard)

            // ── Built-in MapKit UI controls ──────────────────
            // SWIFT LESSON: .mapControls{} is the correct way to
            // add Apple's native map controls. They are rendered
            // by MapKit itself, so they never block map gestures.
            //
            // MapUserLocationButton — the arrow icon that centers
            //   the map on your GPS position (just like Apple Maps).
            // MapZoomStepper        — the + / - zoom buttons.
            // MapCompass            — appears when map is rotated.
            // MapScaleView          — distance scale in the corner.
            .mapControls {
                MapUserLocationButton() // ← "locate me" arrow icon (iOS)
                MapCompass()            // ← appears when map is rotated
                MapScaleView()          // ← distance scale indicator
                // Note: MapZoomStepper is macOS-only.
                // On iOS, use pinch gesture to zoom in/out.
            }

            // ── Long-press to drop a custom pin ─────────────
            // SWIFT LESSON: Why not .gesture()?
            // Attaching a .gesture() to the Map directly BLOCKS
            // the map's own pan/zoom gestures — that's why zoom
            // was broken before.
            //
            // The correct approach is TWO separate modifiers:
            //   1. .onContinuousHover — tracks finger position
            //      as it moves (so we know WHERE the press is)
            //   2. .onLongPressGesture — fires after 0.7s hold
            //      WITHOUT stealing pan/zoom from the map.
            //
            // We store the finger position in @State pressLocation
            // and read it when the long press fires.
            .onContinuousHover { phase in
                if case .active(let location) = phase {
                    pressLocation = location
                }
            }
            .onLongPressGesture(minimumDuration: 0.7) {
                // Convert stored screen point → GPS coordinate
                guard let coord = proxy.convert(pressLocation, from: .local) else { return }
                UIImpactFeedbackGenerator(style: .medium).impactOccurred()
                viewModel.handleLongPress(at: coord)
            }
        }
    }
}

// MARK: - Search Bar

struct SearchBarView: View {
    @Binding var query: String
    var onSearch: () -> Void

    var body: some View {
        HStack(spacing: 8) {
            Image(systemName: "magnifyingglass")
                .foregroundStyle(.secondary)

            TextField("Search parking near you…", text: $query)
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

// MARK: - Loading Overlay

struct LoadingOverlay: View {
    var body: some View {
        ZStack {
            // Semi-transparent backdrop dims the map
            Color.black.opacity(0.15)
                .ignoresSafeArea()

            ProgressView("Loading parking…")
                .padding(20)
                .background(.regularMaterial, in: RoundedRectangle(cornerRadius: 14))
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

#Preview {
    NavigationStack {
        MapView()
    }
}
