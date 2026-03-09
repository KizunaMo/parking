// MapViewModel.swift
// ─────────────────────────────────────────────────────────────
// ARCHITECTURE LESSON:
// The ViewModel is the "brain" of a screen. It holds all the
// state the View needs to render, and all the functions the
// View calls when the user does something.
//
// Rule: The View NEVER fetches data or makes decisions.
//       The ViewModel NEVER builds UI (no SwiftUI code here).
//
// This separation makes both sides easy to test and change.
// ─────────────────────────────────────────────────────────────

import AMOKit
import CoreLocation
import MapKit
import SwiftUI // needed for MapCameraPosition which bridges MapKit + SwiftUI

// MARK: - MapViewModel

@MainActor
final class MapViewModel: BaseViewModel {

    // ─────────────────────────────────────────────────────────
    // SWIFT LESSON: @Observable (from Observation framework)
    // means SwiftUI automatically watches WHICH properties a
    // view reads, and only re-renders that view when those
    // specific properties change. Much more efficient than the
    // old @Published/@ObservedObject pattern.
    // ─────────────────────────────────────────────────────────

    // MARK: - Map Camera
    // SWIFT LESSON: MapCameraPosition is the iOS 17+ way to
    // control where the map is looking. It replaces the old
    // MKCoordinateRegion binding approach.
    // .automatic lets the map decide its own position initially.
    var cameraPosition: MapCameraPosition = .automatic

    // MARK: - Parking Data
    private(set) var spots: [ParkingSpot] = []
    var selectedSpot: ParkingSpot?

    // MARK: - Custom Pins
    private(set) var customPins: [CustomPin] = []
    var editingPin: CustomPin?

    // Controls showing the "Add Pin" sheet
    var pendingPinCoordinate: CLLocationCoordinate2D?
    var isAddingPin = false

    // MARK: - Search
    var searchQuery = ""

    // MARK: - Private state
    private var hasCenteredOnUser = false
    private let pinsStorageKey = "custom_pins_v1"

    // MARK: - Dependencies
    // SWIFT LESSON: We inject dependencies through init parameters.
    // Default values mean callers don't need to pass anything,
    // but tests can inject mock versions easily.
    private let parkingService: ParkingServiceProtocol
    private let locationService: LocationService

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

    /// Call this when the map screen appears.
    func onAppear() async {
        locationService.startUpdating()
        await loadNearbySpots()
        // Give GPS a moment to get a fix, then auto-center once.
        try? await Task.sleep(for: .seconds(1))
        autoCenterIfNeeded()
    }

    // MARK: - Location Actions

    /// Move the camera to the user's current GPS position.
    /// Called by the "My Location" button.
    func centerOnUser() {
        guard let coord = locationService.userLocation else { return }
        cameraPosition = .region(MKCoordinateRegion(
            center: coord,
            span: MKCoordinateSpan(latitudeDelta: 0.02, longitudeDelta: 0.02)
        ))
    }

    /// Called once after the first GPS fix arrives.
    /// The `hasCenteredOnUser` flag prevents this running repeatedly.
    private func autoCenterIfNeeded() {
        guard !hasCenteredOnUser,
              let coord = locationService.userLocation else { return }
        hasCenteredOnUser = true
        cameraPosition = .region(MKCoordinateRegion(
            center: coord,
            span: MKCoordinateSpan(latitudeDelta: 0.04, longitudeDelta: 0.04)
        ))
    }

    /// The user's current GPS coordinate (used to show blue dot context).
    var userLocation: CLLocationCoordinate2D? {
        locationService.userLocation
    }

    // MARK: - Parking Spot Actions

    func selectSpot(_ spot: ParkingSpot) {
        selectedSpot = spot
    }

    // MARK: - Data Loading

    /// Fetch parking spots near the user (or map centre if no GPS).
    func loadNearbySpots() async {
        // SWIFT LESSON: `perform` is from BaseViewModel.
        // It automatically sets isLoading = true before the block
        // and isLoading = false after. Any thrown error is caught
        // and stored in `self.error`. This removes boilerplate
        // from every single async function.
        await perform {
            let coord = self.locationService.userLocation
                ?? CLLocationCoordinate2D(latitude: 25.0478, longitude: 121.5170)

            self.spots = try await self.parkingService.fetchNearbySpots(
                coordinate: coord,
                radiusMeters: 5000
            )
            self.autoCenterIfNeeded()
        }
    }

    /// Search for parking using Apple Maps data (MKLocalSearch).
    func search() async {
        let trimmed = searchQuery.trimmingCharacters(in: .whitespaces)
        guard !trimmed.isEmpty else {
            await loadNearbySpots()
            return
        }
        await perform {
            let coord = self.locationService.userLocation
            self.spots = try await self.parkingService.searchSpots(
                query: trimmed,
                near: coord
            )
            // Fly the camera to the first result
            if let first = self.spots.first {
                self.cameraPosition = .region(MKCoordinateRegion(
                    center: first.coordinate,
                    span: MKCoordinateSpan(latitudeDelta: 0.04, longitudeDelta: 0.04)
                ))
            }
        }
    }

    // MARK: - Custom Pin Actions

    /// Called when the user long-presses on the map.
    func handleLongPress(at coordinate: CLLocationCoordinate2D) {
        pendingPinCoordinate = coordinate
        isAddingPin = true
    }

    /// Save a new custom pin after the user fills in the form.
    func addPin(title: String, note: String) {
        guard let coord = pendingPinCoordinate else { return }
        let pin = CustomPin(coordinate: coord, title: title, note: note)
        customPins.append(pin)
        saveCustomPins()
        isAddingPin = false
        pendingPinCoordinate = nil
    }

    /// Open the edit form for an existing pin.
    func editPin(_ pin: CustomPin) {
        editingPin = pin
    }

    /// Save changes to an existing pin.
    func updatePin(_ updated: CustomPin) {
        guard let index = customPins.firstIndex(where: { $0.id == updated.id }) else { return }
        customPins[index] = updated
        saveCustomPins()
        editingPin = nil
    }

    /// Remove a custom pin permanently.
    func deletePin(_ pin: CustomPin) {
        customPins.removeAll { $0.id == pin.id }
        saveCustomPins()
        editingPin = nil
    }

    // MARK: - Persistence

    // SWIFT LESSON: We encode the [CustomPin] array as JSON bytes
    // and store them in UserDefaults under a string key.
    // UserDefaults is the right choice for small amounts of
    // simple user data. For large or relational data, use Core Data
    // or SwiftData instead.

    private func saveCustomPins() {
        guard let data = try? JSONEncoder().encode(customPins) else { return }
        UserDefaults.standard.set(data, forKey: pinsStorageKey)
    }

    private func loadCustomPins() {
        guard let data = UserDefaults.standard.data(forKey: pinsStorageKey),
              let pins = try? JSONDecoder().decode([CustomPin].self, from: data)
        else { return }
        customPins = pins
    }
}
