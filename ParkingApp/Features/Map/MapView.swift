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

    // SWIFT LESSON: @Bindable lets us create $ bindings to an
    // @Observable class. We need this for Map(position: $...).
    @Bindable var viewModel: MapViewModel

    var body: some View {
        // SWIFT LESSON: MapReader gives us a `proxy` object.
        // proxy.convert(point, from: .local) turns a screen
        // CGPoint into a real CLLocationCoordinate2D — this is
        // how we get the map coordinate from a long-press.
        MapReader { proxy in
            Map(position: $viewModel.cameraPosition) {

                // ── User location blue dot ───────────────────
                UserAnnotation()

                // ── Parking spot pins ────────────────────────
                // SWIFT LESSON: ForEach inside Map{} creates one
                // Annotation per item. Each Annotation needs a
                // unique `anchor` point (where the pin "points to").
                ForEach(viewModel.spots) { spot in
                    Annotation(spot.name, coordinate: spot.coordinate, anchor: .bottom) {
                        ParkingPin(
                            status: spot.availabilityStatus,
                            isSelected: viewModel.selectedSpot?.id == spot.id
                        )
                        .onTapGesture {
                            viewModel.selectSpot(spot)
                        }
                    }
                }

                // ── User's custom pins ───────────────────────
                ForEach(viewModel.customPins) { pin in
                    Annotation(pin.title, coordinate: pin.coordinate, anchor: .bottom) {
                        CustomPinView(pin: pin)
                            .onTapGesture {
                                viewModel.editPin(pin)
                            }
                    }
                }
            }
            // Map style — standard is the familiar Apple Maps look.
            // You can switch to .hybrid (satellite + roads) or
            // .imagery (pure satellite) easily here.
            .mapStyle(.standard)

            // Show the compass and scale ruler on the map
            .mapControls {
                MapCompass()
                MapScaleView()
            }

            // ── Long-press to drop a pin ─────────────────────
            // SWIFT LESSON: We combine two gestures:
            //   DragGesture(minimumDistance: 0) — captures the
            //     finger position the moment it touches the screen.
            //   LongPressGesture — fires after holding 0.6 seconds.
            // `.simultaneously` means both run at the same time.
            // We save the finger position in `tapLocation` and use
            // it when the long press fires.
            .gesture(
                LongPressGesture(minimumDuration: 0.6)
                    .simultaneously(with: DragGesture(minimumDistance: 0))
                    .onEnded { value in
                        // value.second is the DragGesture's value
                        guard let dragValue = value.second else { return }

                        // Convert screen point → map coordinate
                        guard let coord = proxy.convert(
                            dragValue.startLocation, from: .local
                        ) else { return }

                        // Haptic feedback so user knows the press registered
                        UIImpactFeedbackGenerator(style: .medium).impactOccurred()
                        viewModel.handleLongPress(at: coord)
                    }
            )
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
