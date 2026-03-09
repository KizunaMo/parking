// ParkingSpot.swift
// ─────────────────────────────────────────────────────────────
// SWIFT LESSON: A `struct` is a VALUE type — when you assign it
// to a variable or pass it to a function, Swift makes a copy.
// This is different from a `class` (reference type) where
// multiple variables can point to the same object.
//
// Structs are preferred in SwiftUI because they are safe,
// predictable, and work great with the @Observable / @State
// system.
// ─────────────────────────────────────────────────────────────

import CoreLocation
import Foundation
import MapKit

// MARK: - Availability Status

/// Represents how many spots are free in a parking lot.
/// Using an enum guarantees we never have an invalid state
/// (e.g. a string typo like "availabel").
enum AvailabilityStatus: String, Codable, Sendable {
    case available     // Some spots are free
    case limited       // < 10 spots remaining
    case full          // No spots available
    case unknown       // We don't have real-time data

    // A human-readable label used in the UI
    var label: String {
        switch self {
        case .available: return "Available"
        case .limited:   return "Limited"
        case .full:       return "Full"
        case .unknown:   return "Unknown"
        }
    }

    // Color name from our asset catalog (or system colors)
    var colorName: String {
        switch self {
        case .available: return "StatusGreen"
        case .limited:   return "StatusOrange"
        case .full:       return "StatusRed"
        case .unknown:   return "StatusGray"
        }
    }
}

// MARK: - Parking Spot Model

/// The core data model for a single parking location.
///
/// `Identifiable` — gives every spot a unique `id` so
///   SwiftUI's `ForEach` can track them efficiently.
/// `Codable`      — enables JSON encode/decode (for API or cache).
/// `Sendable`     — safe to pass across Swift concurrency
///   boundaries (between actors / async tasks).
/// `Equatable`    — lets us compare two spots with `==`.
struct ParkingSpot: Identifiable, Codable, Sendable, Equatable {

    // MARK: Properties

    /// Unique identifier. Using UUID ensures no two spots
    /// accidentally share the same ID.
    let id: UUID

    /// Display name shown on the map pin and detail sheet.
    let name: String

    /// Street address for display.
    let address: String

    /// GPS latitude (north-south position on Earth).
    let latitude: Double

    /// GPS longitude (east-west position on Earth).
    let longitude: Double

    /// Total number of parking spots in this facility.
    let totalSpots: Int

    /// How many spots are currently free (nil if unknown).
    let availableSpots: Int?

    /// Cost per hour in the local currency.
    let pricePerHour: Double

    /// Currency code, e.g. "USD", "EUR", "TWD".
    let currency: String

    /// Opening hours as a human-readable string.
    let openingHours: String

    /// Whether the spot has EV charging stations.
    let hasEVCharging: Bool

    /// Whether the facility is wheelchair accessible.
    let isAccessible: Bool

    /// Whether the facility is covered / indoors.
    let isCovered: Bool

    /// URL string for a photo of the facility (optional).
    let photoURL: String?

    /// Real-time availability derived from availableSpots.
    var availabilityStatus: AvailabilityStatus {
        guard let available = availableSpots else { return .unknown }
        switch available {
        case 0:             return .full
        case 1...10:        return .limited
        default:            return .available
        }
    }

    // MARK: - Computed Helpers

    /// A CLLocationCoordinate2D for use with MapKit APIs.
    /// `CLLocationCoordinate2D` is the standard Apple type for
    /// a GPS coordinate (latitude + longitude pair).
    var coordinate: CLLocationCoordinate2D {
        CLLocationCoordinate2D(latitude: latitude, longitude: longitude)
    }

    /// Formatted price string, e.g. "USD 2.50 / hr"
    var formattedPrice: String {
        let formatter = NumberFormatter()
        formatter.numberStyle = .decimal
        formatter.minimumFractionDigits = 2
        formatter.maximumFractionDigits = 2
        let amount = formatter.string(from: NSNumber(value: pricePerHour)) ?? "\(pricePerHour)"
        return "\(currency) \(amount) / hr"
    }

    // MARK: - Equatable

    // Two spots are equal if they share the same UUID.
    static func == (lhs: ParkingSpot, rhs: ParkingSpot) -> Bool {
        lhs.id == rhs.id
    }
}

// MARK: - Sample / Mock Data

extension ParkingSpot {

    /// Sample data used in SwiftUI Previews and unit tests.
    /// Previews let you see the UI in Xcode without running
    /// the simulator — super useful during development!
    static let samples: [ParkingSpot] = [
        ParkingSpot(
            id: UUID(),
            name: "Central Parking Garage",
            address: "123 Main St, San Francisco, CA",
            latitude: 37.7749,
            longitude: -122.4194,
            totalSpots: 200,
            availableSpots: 45,
            pricePerHour: 3.50,
            currency: "USD",
            openingHours: "24/7",
            hasEVCharging: true,
            isAccessible: true,
            isCovered: true,
            photoURL: nil
        ),
        ParkingSpot(
            id: UUID(),
            name: "Mission District Lot",
            address: "456 Valencia St, San Francisco, CA",
            latitude: 37.7636,
            longitude: -122.4214,
            totalSpots: 80,
            availableSpots: 5,
            pricePerHour: 2.00,
            currency: "USD",
            openingHours: "6 AM – 10 PM",
            hasEVCharging: false,
            isAccessible: true,
            isCovered: false,
            photoURL: nil
        ),
        ParkingSpot(
            id: UUID(),
            name: "SoMa Underground",
            address: "789 Folsom St, San Francisco, CA",
            latitude: 37.7785,
            longitude: -122.4056,
            totalSpots: 150,
            availableSpots: 0,
            pricePerHour: 5.00,
            currency: "USD",
            openingHours: "Mon–Fri 7 AM – 8 PM",
            hasEVCharging: true,
            isAccessible: true,
            isCovered: true,
            photoURL: nil
        )
    ]

    static var sample: ParkingSpot { samples[0] }
}
