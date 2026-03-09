// MapView.swift
// ─────────────────────────────────────────────────────────────
// SWIFT LESSON: SwiftUI views are composable — we break the
// screen into small, focused structs and combine them.
//
// New features added:
//   - Long-press anywhere on the map to drop a custom pin
//   - Custom pins have a title + note, and are persisted
//   - "My Location" button pulses and centers on your GPS
//   - MKLocalSearch powers the search bar (real Apple Maps data)
// ─────────────────────────────────────────────────────────────

import MapKit
import SwiftUI

// MARK: - Main Map View

struct MapView: View {

    @State private var viewModel = MapViewModel()

    var body: some View {
        ZStack(alignment: .top) {

            // ── Layer 1: The Map ────────────────────────────
            ParkingMapContent(viewModel: viewModel)
                .ignoresSafeArea()

            // ── Layer 2: Search bar ─────────────────────────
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
        .task { await viewModel.onAppear() }

        // Detail sheet for tapped parking spots
        .sheet(item: $viewModel.selectedSpot) { spot in
            ParkingDetailView(spot: spot)
                .presentationDetents([.medium, .large])
                .presentationDragIndicator(.visible)
        }

        // Sheet for adding a new custom pin (long-press)
        .sheet(isPresented: $viewModel.isAddingPin) {
            AddPinSheet { title, note in
                viewModel.addPin(title: title, note: note)
            } onCancel: {
                viewModel.isAddingPin = false
                viewModel.pendingPinCoordinate = nil
            }
            .presentationDetents([.medium])
            .presentationDragIndicator(.visible)
        }

        // Sheet for editing an existing custom pin
        .sheet(item: $viewModel.editingPin) { pin in
            EditPinSheet(pin: pin) { updated in
                viewModel.updatePin(updated)
            } onDelete: {
                viewModel.deletePin(pin)
            }
            .presentationDetents([.medium])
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

struct ParkingMapContent: View {

    @Bindable var viewModel: MapViewModel

    var body: some View {
        // SWIFT LESSON: We layer two MapAnnotation types:
        //   1. ParkingPin  — spots from ParkingService
        //   2. CustomPinView — pins dropped by the user
        //
        // Because Map(coordinateRegion:annotationItems:) only accepts
        // ONE annotationItems array, we combine both lists into a
        // single array using a wrapper enum. Each case carries its
        // own data and renders a different view.
        Map(coordinateRegion: $viewModel.region,
            showsUserLocation: true,
            annotationItems: viewModel.allAnnotations) { annotation in
            MapAnnotation(coordinate: annotation.coordinate) {
                switch annotation.kind {
                case .parking(let spot):
                    ParkingPin(
                        status: spot.availabilityStatus,
                        isSelected: viewModel.selectedSpot?.id == spot.id
                    )
                    .onTapGesture { viewModel.selectSpot(spot) }

                case .custom(let pin):
                    CustomPinView(pin: pin)
                        .onTapGesture { viewModel.editPin(pin) }
                }
            }
        }
        // SWIFT LESSON: LongPressGesture detects a press held for
        // `minimumDuration` seconds. We combine it with a
        // DragGesture(minimumDistance: 0) to also capture the
        // screen position of the press.
        //
        // Note: MapKit doesn't expose the tapped coordinate directly
        // from a gesture, so we convert the screen point to a map
        // coordinate using UIKit's MKMapView underneath. Since we
        // can't access that directly in SwiftUI, we use the current
        // map region centre + an offset calculation as an approximation.
        // For a production app, use UIViewRepresentable to wrap MKMapView.
        .overlay(
            LongPressOverlay { screenPoint, size in
                let coord = screenPointToCoordinate(
                    screenPoint, size: size, region: viewModel.region
                )
                viewModel.handleLongPress(at: coord)
            }
        )
    }

    /// Converts a screen tap point to a map coordinate.
    /// SWIFT LESSON: We divide the screen into a grid based on the
    /// map's visible region span, then offset from the centre.
    private func screenPointToCoordinate(
        _ point: CGPoint,
        size: CGSize,
        region: MKCoordinateRegion
    ) -> CLLocationCoordinate2D {
        let latPerPixel  = region.span.latitudeDelta  / size.height
        let lonPerPixel  = region.span.longitudeDelta / size.width
        let lat = region.center.latitude  - (point.y - size.height / 2) * latPerPixel
        let lon = region.center.longitude + (point.x - size.width  / 2) * lonPerPixel
        return CLLocationCoordinate2D(latitude: lat, longitude: lon)
    }
}

// MARK: - Combined Annotation Model
// SWIFT LESSON: An enum with associated values is perfect here.
// One array can hold both types, each carrying its own data.

extension MapViewModel {
    struct MapAnnotationItem: Identifiable {
        let id: String
        let coordinate: CLLocationCoordinate2D
        let kind: Kind

        enum Kind {
            case parking(ParkingSpot)
            case custom(CustomPin)
        }
    }

    var allAnnotations: [MapAnnotationItem] {
        let parkingItems = spots.map {
            MapAnnotationItem(id: "p-\($0.id)", coordinate: $0.coordinate, kind: .parking($0))
        }
        let customItems = customPins.map {
            MapAnnotationItem(id: "c-\($0.id)", coordinate: $0.coordinate, kind: .custom($0))
        }
        return parkingItems + customItems
    }
}

// MARK: - Long Press Overlay
// SWIFT LESSON: We use a transparent UIViewRepresentable-free
// approach: a clear Color overlay with a simultaneous LongPressGesture
// + a GeometryReader to get the view size for coordinate math.

struct LongPressOverlay: View {
    let onLongPress: (CGPoint, CGSize) -> Void

    @State private var pressLocation: CGPoint = .zero

    var body: some View {
        GeometryReader { geo in
            Color.clear
                .contentShape(Rectangle())
                .simultaneousGesture(
                    // SWIFT LESSON: DragGesture(minimumDistance: 0) fires
                    // immediately on touch, giving us the finger position.
                    // We pair it with a long press via .simultaneously.
                    DragGesture(minimumDistance: 0)
                        .onChanged { value in
                            pressLocation = value.location
                        }
                )
                .simultaneousGesture(
                    LongPressGesture(minimumDuration: 0.6)
                        .onEnded { _ in
                            UIImpactFeedbackGenerator(style: .medium).impactOccurred()
                            onLongPress(pressLocation, geo.size)
                        }
                )
        }
    }
}

// MARK: - Parking Pin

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
                .frame(width: isSelected ? 48 : 36, height: isSelected ? 48 : 36)
            Circle()
                .fill(pinColor)
                .frame(width: isSelected ? 32 : 24, height: isSelected ? 32 : 24)
            Image(systemName: "p.circle.fill")
                .font(.system(size: isSelected ? 16 : 12))
                .foregroundStyle(.white)
        }
        .animation(.spring(response: 0.3), value: isSelected)
    }
}

// MARK: - Custom Pin View
// SWIFT LESSON: The @State `isPulsing` drives a repeating scale
// animation — this makes the pin feel "alive" on the map.

struct CustomPinView: View {
    let pin: CustomPin
    @State private var isPulsing = false

    var body: some View {
        VStack(spacing: 2) {
            ZStack {
                // Pulsing ring behind the pin
                Circle()
                    .fill(Color.purple.opacity(0.2))
                    .frame(width: 40, height: 40)
                    .scaleEffect(isPulsing ? 1.3 : 1.0)
                    .animation(.easeInOut(duration: 1.2).repeatForever(autoreverses: true),
                               value: isPulsing)

                Circle()
                    .fill(Color.purple)
                    .frame(width: 28, height: 28)

                Image(systemName: "mappin")
                    .font(.system(size: 14, weight: .bold))
                    .foregroundStyle(.white)
            }

            // Small label below the pin showing its title
            Text(pin.title)
                .font(.caption2.bold())
                .foregroundStyle(.white)
                .padding(.horizontal, 6)
                .padding(.vertical, 2)
                .background(Color.purple, in: Capsule())
                .lineLimit(1)
        }
        .onAppear { isPulsing = true }
    }
}

// MARK: - Add Pin Sheet

struct AddPinSheet: View {
    let onSave: (String, String) -> Void
    let onCancel: () -> Void

    @State private var title = ""
    @State private var note  = ""
    @FocusState private var titleFocused: Bool

    var body: some View {
        NavigationStack {
            Form {
                Section("Pin Details") {
                    // SWIFT LESSON: TextField bound to @State var
                    // updates the string every keystroke.
                    TextField("Title (e.g. My Parking Spot)", text: $title)
                        .focused($titleFocused)
                    TextField("Note (optional)", text: $note, axis: .vertical)
                        .lineLimit(3...5)
                }

                Section {
                    // Info explaining what this pin is
                    Label("Long-press anywhere on the map to drop a pin.", systemImage: "info.circle")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
            }
            .navigationTitle("Add Pin")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel", action: onCancel)
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Save") {
                        onSave(title.isEmpty ? "My Pin" : title, note)
                    }
                }
            }
            .onAppear { titleFocused = true }
        }
    }
}

// MARK: - Edit Pin Sheet

struct EditPinSheet: View {
    let pin: CustomPin
    let onSave: (CustomPin) -> Void
    let onDelete: () -> Void

    @State private var title: String
    @State private var note: String
    @State private var showDeleteConfirm = false

    init(pin: CustomPin, onSave: @escaping (CustomPin) -> Void, onDelete: @escaping () -> Void) {
        self.pin = pin
        self.onSave = onSave
        self.onDelete = onDelete
        _title = State(initialValue: pin.title)
        _note  = State(initialValue: pin.note)
    }

    var body: some View {
        NavigationStack {
            Form {
                Section("Pin Details") {
                    TextField("Title", text: $title)
                    TextField("Note", text: $note, axis: .vertical)
                        .lineLimit(3...5)
                }

                Section {
                    Button(role: .destructive) {
                        showDeleteConfirm = true
                    } label: {
                        Label("Delete Pin", systemImage: "trash")
                    }
                }
            }
            .navigationTitle("Edit Pin")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("Save") {
                        var updated = pin
                        // SWIFT LESSON: `var updated = pin` makes a copy
                        // of the struct so we can mutate it safely.
                        // We then pass it back via the onSave callback.
                        // CustomPin is a struct (value type), so this is safe.
                        onSave(CustomPin(
                            id: pin.id,
                            coordinate: pin.coordinate,
                            title: title.isEmpty ? "My Pin" : title,
                            note: note
                        ))
                    }
                }
            }
            .confirmationDialog("Delete this pin?",
                                isPresented: $showDeleteConfirm,
                                titleVisibility: .visible) {
                Button("Delete", role: .destructive, action: onDelete)
                Button("Cancel", role: .cancel) { }
            }
        }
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
            TextField("Search parking near you...", text: $query)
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
        HStack(spacing: 12) {
            // Center on user location
            MapControlButton(icon: "location.fill", color: .blue) {
                viewModel.centerOnUser()
            }
            // Refresh nearby spots
            MapControlButton(icon: "arrow.clockwise", color: .blue) {
                Task { await viewModel.loadNearbySpots() }
            }
            // Hint label for long-press feature
            Text("Long-press map\nto add a pin")
                .font(.caption2)
                .foregroundStyle(.secondary)
                .multilineTextAlignment(.center)
                .padding(.horizontal, 8)
                .padding(.vertical, 6)
                .background(.regularMaterial, in: RoundedRectangle(cornerRadius: 8))
        }
    }
}

struct MapControlButton: View {
    let icon: String
    let color: Color
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            Image(systemName: icon)
                .font(.system(size: 18, weight: .semibold))
                .foregroundStyle(color)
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
