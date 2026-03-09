// MapViewModel.swift
// ─────────────────────────────────────────────────────────────
// SWIFT LESSON: A ViewModel is the brain of a screen.
// The View (SwiftUI) only handles visuals.
// The ViewModel handles:
//   - loading data (calls the Service)
//   - holding state the View reads
//   - handling user actions (button taps, etc.)
//
// We inherit from AMOKit's BaseViewModel which gives us
// free `isLoading` and `error` state management via `perform()`.
// ─────────────────────────────────────────────────────────────

import AMOKit
import CoreLocation
import MapKit
import Foundation

// MARK: - MapViewModel

/// ViewModel for the main map screen.
/// @Observable means SwiftUI will track which properties each
/// view reads and only re-render when those properties change.
@MainActor
final class MapViewModel: BaseViewModel {

    // MARK: - State (read by MapView)

    /// The list of parking spots shown as map annotations.
    private(set) var spots: [ParkingSpot] = []

    /// The currently selected spot (drives the detail sheet).
    var selectedSpot: ParkingSpot?

    /// The map's current visible region.
    /// `MKCoordinateRegion` combines a centre coordinate with a
    /// zoom span (how much of the map is visible).
    var region = MKCoordinateRegion(
        center: CLLocationCoordinate2D(latitude: 37.7749, longitude: -122.4194),
        span: MKCoordinateSpan(latitudeDelta: 0.05, longitudeDelta: 0.05)
    )

    /// Search query typed by the user.
    var searchQuery = ""

    // MARK: - Private Dependencies

    // SWIFT LESSON: We store the services as properties.
    // They are created eagerly here (not from ServiceLocator)
    // because ServiceLocator.shared is an actor and cannot be
    // called synchronously in an init.
    private let parkingService: ParkingServiceProtocol
    private let locationService: LocationService

    // MARK: - Init

    init(
        parkingService: ParkingServiceProtocol = ParkingService(),
        locationService: LocationService = LocationService()
    ) {
        // SWIFT LESSON: When a class inherits from another,
        // you must call super.init() to initialise the parent.
        // BaseViewModel.init() sets up isLoading and error.
        self.parkingService = parkingService
        self.locationService = locationService
        super.init()
    }

    // MARK: - Actions (called by the View)

    /// Called when the map view appears on screen.
    func onAppear() async {
        locationService.startUpdating()
        await loadNearbySpots()
    }

    /// Called when the map region changes (user pans/zooms).
    func onRegionChanged(_ newRegion: MKCoordinateRegion) {
        region = newRegion
    }

    /// Called when user taps a map annotation pin.
    func selectSpot(_ spot: ParkingSpot) {
        selectedSpot = spot
    }

    /// Called when user taps the "My Location" button.
    func centerOnUser() {
        guard let coord = locationService.userLocation else { return }
        region = MKCoordinateRegion(
            center: coord,
            span: MKCoordinateSpan(latitudeDelta: 0.02, longitudeDelta: 0.02)
        )
    }

    /// Load spots around the map's current centre.
    func loadNearbySpots() async {
        // `perform` is from BaseViewModel — it sets isLoading=true,
        // catches errors into `self.error`, and resets isLoading when done.
        await perform {
            let searchCoord = self.locationService.userLocation ?? self.region.center

            self.spots = try await self.parkingService.fetchNearbySpots(
                coordinate: searchCoord,
                radiusMeters: 5000   // 5 km radius
            )

            if let userCoord = self.locationService.userLocation {
                self.region = MKCoordinateRegion(
                    center: userCoord,
                    span: MKCoordinateSpan(latitudeDelta: 0.04, longitudeDelta: 0.04)
                )
            }
        }
    }

    /// Search spots by text query.
    func search() async {
        guard !searchQuery.trimmingCharacters(in: .whitespaces).isEmpty else {
            await loadNearbySpots()
            return
        }
        await perform {
            self.spots = try await self.parkingService.searchSpots(query: self.searchQuery)
        }
    }
}
