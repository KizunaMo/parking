// MapViewModel.swift
// ─────────────────────────────────────────────────────────────
// SWIFT LESSON: The ViewModel is the "brain" between the View
// and the Services. It holds all state the View needs and
// exposes functions the View calls in response to user actions.
// ─────────────────────────────────────────────────────────────

import AMOKit
import CoreLocation
import MapKit
import Foundation

// MARK: - MapViewModel

@MainActor
final class MapViewModel: BaseViewModel {

    // MARK: - Map State

    /// Parking spots loaded from the service.
    private(set) var spots: [ParkingSpot] = []

    /// The currently selected spot (drives the detail sheet).
    var selectedSpot: ParkingSpot?

    /// User-dropped custom pins (persisted in UserDefaults).
    private(set) var customPins: [CustomPin] = []

    /// The pin being edited (drives the edit sheet).
    var editingPin: CustomPin?

    /// Controls the "add pin" sheet when user long-presses.
    var pendingPinCoordinate: CLLocationCoordinate2D?
    var isAddingPin = false

    /// The map's current visible region.
    var region = MKCoordinateRegion(
        center: CLLocationCoordinate2D(latitude: 25.0478, longitude: 121.5170), // Taipei default
        span: MKCoordinateSpan(latitudeDelta: 0.05, longitudeDelta: 0.05)
    )

    /// Search query typed by the user.
    var searchQuery = ""

    /// Whether we have already moved the map to the user's GPS location.
    private var hasCenteredOnUser = false

    // MARK: - Private Dependencies

    private let parkingService: ParkingServiceProtocol
    private let locationService: LocationService

    // UserDefaults key for persisting custom pins between app launches.
    private let pinsKey = "custom_pins"

    // MARK: - Init

    init(
        parkingService: ParkingServiceProtocol = ParkingService(),
        locationService: LocationService = LocationService()
    ) {
        self.parkingService = parkingService
        self.locationService = locationService
        super.init()
        loadCustomPins()
    }

    // MARK: - Lifecycle

    /// Called when the map view appears.
    func onAppear() async {
        locationService.startUpdating()
        await loadNearbySpots()
        // Wait briefly for GPS to arrive, then auto-center once.
        // SWIFT LESSON: Task.sleep suspends without blocking the thread.
        try? await Task.sleep(for: .seconds(2))
        autoCenterIfNeeded()
    }

    // MARK: - Location

    /// Centers the map on the user's current GPS position.
    /// Called by the "My Location" button.
    func centerOnUser() {
        guard let coord = locationService.userLocation else { return }
        withAnimation {
            region = MKCoordinateRegion(
                center: coord,
                span: MKCoordinateSpan(latitudeDelta: 0.02, longitudeDelta: 0.02)
            )
        }
    }

    /// Automatically center once when the first GPS fix arrives.
    /// SWIFT LESSON: We use a `hasCenteredOnUser` flag so this
    /// only runs the first time — not every time location updates.
    func autoCenterIfNeeded() {
        guard !hasCenteredOnUser, let coord = locationService.userLocation else { return }
        hasCenteredOnUser = true
        region = MKCoordinateRegion(
            center: coord,
            span: MKCoordinateSpan(latitudeDelta: 0.04, longitudeDelta: 0.04)
        )
    }

    /// The user's current location (read by the View to show pulse).
    var userLocation: CLLocationCoordinate2D? {
        locationService.userLocation
    }

    // MARK: - Parking Spots

    func selectSpot(_ spot: ParkingSpot) {
        selectedSpot = spot
    }

    /// Load parking spots around the current map centre or user location.
    func loadNearbySpots() async {
        await perform {
            let coord = self.locationService.userLocation ?? self.region.center
            self.spots = try await self.parkingService.fetchNearbySpots(
                coordinate: coord,
                radiusMeters: 5000
            )
            self.autoCenterIfNeeded()
        }
    }

    /// Search by text using MKLocalSearch (real Apple Maps data).
    func search() async {
        let trimmed = searchQuery.trimmingCharacters(in: .whitespaces)
        guard !trimmed.isEmpty else {
            await loadNearbySpots()
            return
        }
        await perform {
            let coord = self.locationService.userLocation ?? self.region.center
            self.spots = try await self.parkingService.searchSpots(
                query: trimmed,
                near: coord
            )
            // If results came back, center the map on the first one.
            if let first = self.spots.first {
                self.region = MKCoordinateRegion(
                    center: first.coordinate,
                    span: MKCoordinateSpan(latitudeDelta: 0.04, longitudeDelta: 0.04)
                )
            }
        }
    }

    // MARK: - Custom Pins

    /// Called when user long-presses on the map.
    /// We store the tapped coordinate and show the "add pin" sheet.
    func handleLongPress(at coordinate: CLLocationCoordinate2D) {
        pendingPinCoordinate = coordinate
        isAddingPin = true
    }

    /// Save a new custom pin with a title and note.
    func addPin(title: String, note: String) {
        guard let coord = pendingPinCoordinate else { return }
        let pin = CustomPin(coordinate: coord, title: title, note: note)
        customPins.append(pin)
        saveCustomPins()
        isAddingPin = false
        pendingPinCoordinate = nil
    }

    /// Open the edit sheet for an existing pin.
    func editPin(_ pin: CustomPin) {
        editingPin = pin
    }

    /// Save edits to an existing pin.
    func updatePin(_ pin: CustomPin) {
        if let index = customPins.firstIndex(where: { $0.id == pin.id }) {
            customPins[index] = pin
            saveCustomPins()
        }
        editingPin = nil
    }

    /// Delete a custom pin.
    func deletePin(_ pin: CustomPin) {
        customPins.removeAll { $0.id == pin.id }
        saveCustomPins()
        editingPin = nil
    }

    // MARK: - Persistence

    // SWIFT LESSON: We encode the array as JSON and store it in
    // UserDefaults so custom pins survive app restarts.

    private func saveCustomPins() {
        if let data = try? JSONEncoder().encode(customPins) {
            UserDefaults.standard.set(data, forKey: pinsKey)
        }
    }

    private func loadCustomPins() {
        guard let data = UserDefaults.standard.data(forKey: pinsKey),
              let pins = try? JSONDecoder().decode([CustomPin].self, from: data)
        else { return }
        customPins = pins
    }
}
