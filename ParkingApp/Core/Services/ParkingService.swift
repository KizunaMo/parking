// ParkingService.swift
// ─────────────────────────────────────────────────────────────
// SWIFT LESSON: The `Service` protocol comes from AMOKit.
// Conforming to it allows ParkingService to be registered in
// the ServiceLocator and have its lifecycle managed.
//
// MKLocalSearch LESSON:
// Apple Maps provides MKLocalSearch — a free, built-in API that
// searches real places on Apple Maps. No API key needed.
// We use it for the search feature so results match your real
// location (Taipei, or anywhere in the world).
// ─────────────────────────────────────────────────────────────

import AMOKit
import CoreLocation
import Foundation
import MapKit

// MARK: - Protocol

protocol ParkingServiceProtocol: Service {
    func fetchNearbySpots(
        coordinate: CLLocationCoordinate2D,
        radiusMeters: Double
    ) async throws -> [ParkingSpot]

    func fetchSpotDetail(id: UUID) async throws -> ParkingSpot
    func searchSpots(query: String, near coordinate: CLLocationCoordinate2D?) async throws -> [ParkingSpot]
}

// MARK: - Concrete Implementation

final class ParkingService: ParkingServiceProtocol {

    nonisolated var serviceID: String { "ParkingService" }

    func initialize() async throws { }
    func shutdown() async { }

    // MARK: - Fetch Nearby

    /// Returns mock parking spots near the given coordinate.
    /// SWIFT LESSON: We filter the mock list by real GPS distance
    /// using CLLocation.distance(from:) — the same formula
    /// a real API would use on the backend.
    ///
    /// If no mock spots are within range (e.g. you're in Taipei
    /// and the data is for SF) we return ALL samples so the app
    /// always shows something useful during development.
    func fetchNearbySpots(
        coordinate: CLLocationCoordinate2D,
        radiusMeters: Double
    ) async throws -> [ParkingSpot] {
        try await Task.sleep(for: .milliseconds(400))

        let userCL = CLLocation(latitude: coordinate.latitude,
                                longitude: coordinate.longitude)

        let nearby = ParkingSpot.samples.filter { spot in
            let spotCL = CLLocation(latitude: spot.latitude, longitude: spot.longitude)
            return spotCL.distance(from: userCL) <= radiusMeters
        }

        // If no spots are within range, return all samples
        // (useful during development when mock data may be far away)
        return nearby.isEmpty ? ParkingSpot.samples : nearby
    }

    // MARK: - Fetch Detail

    func fetchSpotDetail(id: UUID) async throws -> ParkingSpot {
        try await Task.sleep(for: .milliseconds(200))
        guard let spot = ParkingSpot.samples.first(where: { $0.id == id }) else {
            throw ParkingError.spotNotFound(id)
        }
        return spot
    }

    // MARK: - Search with MKLocalSearch

    /// Searches Apple Maps for real parking places near a coordinate.
    ///
    /// SWIFT LESSON: MKLocalSearch.Request lets us search the
    /// same database that Apple Maps uses — completely free,
    /// no API key, works worldwide including Taipei.
    ///
    /// We search for "parking" combined with the user's query,
    /// then convert MKMapItem results into our ParkingSpot model.
    func searchSpots(query: String, near coordinate: CLLocationCoordinate2D?) async throws -> [ParkingSpot] {

        // ── Step 1: Try Apple Maps real search ─────────────────
        let request = MKLocalSearch.Request()

        // Combine the user's query with "parking" for better results.
        // If they type "信義" we search "信義 parking".
        let searchTerm = query.isEmpty ? "parking" : "\(query) parking"
        request.naturalLanguageQuery = searchTerm

        // Bias results toward the user's current location
        if let coord = coordinate {
            request.region = MKCoordinateRegion(
                center: coord,
                span: MKCoordinateSpan(latitudeDelta: 0.1, longitudeDelta: 0.1)
            )
        }

        // pointOfInterestFilter restricts to parking-related POIs.
        // This reduces noise from unrelated results.
        request.pointOfInterestFilter = MKPointOfInterestFilter(including: [.parking])

        let search = MKLocalSearch(request: request)

        do {
            let response = try await search.start()

            // Convert MKMapItem → ParkingSpot
            // SWIFT LESSON: .compactMap is like .map but drops nil results.
            // We use it because not every MKMapItem has a name/coordinate.
            let liveSpots: [ParkingSpot] = response.mapItems.compactMap { item -> ParkingSpot? in
                guard let name = item.name else { return nil }
                let coord = item.placemark.coordinate
                // Guard against invalid coordinates (0,0)
                guard coord.latitude != 0 && coord.longitude != 0 else { return nil }

                return ParkingSpot(
                    id: UUID(),
                    name: name,
                    address: item.placemark.title ?? item.placemark.thoroughfare ?? "",
                    latitude: coord.latitude,
                    longitude: coord.longitude,
                    totalSpots: 0,           // Real-time data not available from Maps
                    availableSpots: nil,     // nil → shows "Unknown" status
                    pricePerHour: 0,
                    currency: "TWD",
                    openingHours: item.openingHours?.periods.isEmpty == false ? "See Maps" : "Unknown",
                    hasEVCharging: false,
                    isAccessible: false,
                    isCovered: false,
                    photoURL: nil
                )
            }

            if !liveSpots.isEmpty { return liveSpots }
        } catch {
            // MKLocalSearch failed (e.g. no network) — fall through to mock
            print("MKLocalSearch failed: \(error.localizedDescription)")
        }

        // ── Step 2: Fall back to mock data if search fails ─────
        let lowered = query.lowercased()
        return ParkingSpot.samples.filter {
            $0.name.lowercased().contains(lowered) ||
            $0.address.lowercased().contains(lowered)
        }
    }
}

// MARK: - Domain Errors

enum ParkingError: LocalizedError {
    case spotNotFound(UUID)
    case networkUnavailable
    case invalidCoordinate

    var errorDescription: String? {
        switch self {
        case .spotNotFound(let id):
            return "Parking spot \(id) was not found."
        case .networkUnavailable:
            return "No internet connection. Please try again."
        case .invalidCoordinate:
            return "Unable to determine your current location."
        }
    }
}
