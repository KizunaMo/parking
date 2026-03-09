// ParkingService.swift
// ─────────────────────────────────────────────────────────────
// SWIFT LESSON: The `Service` protocol comes from AMOKit.
// Conforming to it allows ParkingService to be registered in
// the ServiceLocator (the DI container) and have its lifecycle
// (initialize / shutdown) managed automatically.
//
// SWIFT CONCURRENCY LESSON:
// `actor` is a special class that protects its own state —
// only one task can access its internals at a time, preventing
// data races. This is Swift's answer to mutex locks.
// ─────────────────────────────────────────────────────────────

import AMOKit
import CoreLocation
import Foundation

// MARK: - Protocol (the "contract")

/// Defines what a parking service can do.
/// Using a protocol means we can swap implementations
/// (e.g. use a mock in tests, real API in production).
protocol ParkingServiceProtocol: Service {
    func fetchNearbySpots(
        coordinate: CLLocationCoordinate2D,
        radiusMeters: Double
    ) async throws -> [ParkingSpot]

    func fetchSpotDetail(id: UUID) async throws -> ParkingSpot
    func searchSpots(query: String) async throws -> [ParkingSpot]
}

// MARK: - Concrete Implementation

/// The real parking service that talks to your backend API.
/// Currently returns mock data so you can build the UI first
/// and wire the real API later.
final class ParkingService: ParkingServiceProtocol {

    // SWIFT LESSON: `nonisolated` means this computed property
    // can be accessed without crossing into the actor's isolation
    // domain. Required by the Service protocol.
    nonisolated var serviceID: String { "ParkingService" }

    // MARK: - Service Lifecycle (AMOKit)

    func initialize() async throws {
        // Future: load cached spots from disk, connect to API, etc.
        print("ParkingService initialized")
    }

    func shutdown() async {
        // Future: flush caches, cancel network requests, etc.
        print("ParkingService shutdown")
    }

    // MARK: - Fetch Nearby Spots

    /// Fetches parking spots within `radiusMeters` of a coordinate.
    ///
    /// SWIFT LESSON: `async throws` means this function:
    ///   - runs asynchronously (doesn't block the main thread)
    ///   - can fail and throw an error
    /// You call it with `try await parkingService.fetchNearbySpots(...)`
    func fetchNearbySpots(
        coordinate: CLLocationCoordinate2D,
        radiusMeters: Double
    ) async throws -> [ParkingSpot] {

        // Simulate a network delay so the UI loading states work
        try await Task.sleep(for: .milliseconds(600))

        // Return mock data filtered by rough distance
        // In production, replace this with a real URLSession API call
        return ParkingSpot.samples.filter { spot in
            let spotLocation = CLLocation(latitude: spot.latitude,
                                         longitude: spot.longitude)
            let userLocation = CLLocation(latitude: coordinate.latitude,
                                          longitude: coordinate.longitude)
            return spotLocation.distance(from: userLocation) <= radiusMeters
        }
    }

    // MARK: - Fetch Detail

    /// Fetches detailed info for a single parking spot by ID.
    func fetchSpotDetail(id: UUID) async throws -> ParkingSpot {
        try await Task.sleep(for: .milliseconds(300))

        guard let spot = ParkingSpot.samples.first(where: { $0.id == id }) else {
            throw ParkingError.spotNotFound(id)
        }
        return spot
    }

    // MARK: - Search

    /// Full-text search over spot names and addresses.
    func searchSpots(query: String) async throws -> [ParkingSpot] {
        try await Task.sleep(for: .milliseconds(400))

        let lowered = query.lowercased()
        return ParkingSpot.samples.filter {
            $0.name.lowercased().contains(lowered) ||
            $0.address.lowercased().contains(lowered)
        }
    }
}

// MARK: - Domain Errors

/// Typed errors for the parking feature.
/// Using an enum for errors is idiomatic Swift — it's explicit,
/// exhaustive, and provides associated values for context.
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
