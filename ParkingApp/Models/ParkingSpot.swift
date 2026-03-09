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
enum AvailabilityStatus: String, Codable, Sendable {
    case available
    case limited
    case full
    case unknown

    var label: String {
        switch self {
        case .available: return "Available"
        case .limited:   return "Limited"
        case .full:      return "Full"
        case .unknown:   return "Unknown"
        }
    }
}

// MARK: - Parking Spot Model

struct ParkingSpot: Identifiable, Codable, Sendable, Equatable {

    let id: UUID
    let name: String
    let address: String
    let latitude: Double
    let longitude: Double
    let totalSpots: Int
    let availableSpots: Int?
    let pricePerHour: Double
    let currency: String
    let openingHours: String
    let hasEVCharging: Bool
    let isAccessible: Bool
    let isCovered: Bool
    let photoURL: String?

    var availabilityStatus: AvailabilityStatus {
        guard let available = availableSpots else { return .unknown }
        switch available {
        case 0:      return .full
        case 1...10: return .limited
        default:     return .available
        }
    }

    var coordinate: CLLocationCoordinate2D {
        CLLocationCoordinate2D(latitude: latitude, longitude: longitude)
    }

    var formattedPrice: String {
        let formatter = NumberFormatter()
        formatter.numberStyle = .decimal
        formatter.minimumFractionDigits = 2
        formatter.maximumFractionDigits = 2
        let amount = formatter.string(from: NSNumber(value: pricePerHour)) ?? "\(pricePerHour)"
        return "\(currency) \(amount) / hr"
    }

    static func == (lhs: ParkingSpot, rhs: ParkingSpot) -> Bool {
        lhs.id == rhs.id
    }
}

// MARK: - Custom Map Pin
// SWIFT LESSON: This is a separate model for user-dropped pins.
// We keep it separate from ParkingSpot so the two concepts
// stay clean — a ParkingSpot is data from a backend,
// a CustomPin is something the user created themselves.

struct CustomPin: Identifiable, Codable, Sendable, Equatable {
    let id: UUID
    var latitude: Double
    var longitude: Double
    var title: String
    var note: String

    var coordinate: CLLocationCoordinate2D {
        CLLocationCoordinate2D(latitude: latitude, longitude: longitude)
    }

    init(id: UUID = UUID(), coordinate: CLLocationCoordinate2D, title: String = "My Pin", note: String = "") {
        self.id = id
        self.latitude = coordinate.latitude
        self.longitude = coordinate.longitude
        self.title = title
        self.note = note
    }
}

// MARK: - Sample / Mock Data
// SWIFT LESSON: We use Taipei coordinates so the app shows
// real-looking data when you test it locally.
// When a real API is connected, replace `samples` with live data.

extension ParkingSpot {

    static let samples: [ParkingSpot] = [
        // ── Taipei spots ──────────────────────────────────────
        ParkingSpot(
            id: UUID(),
            name: "台北市立停車場 信義",
            address: "台北市信義區松高路1號",
            latitude: 25.0358,
            longitude: 121.5674,
            totalSpots: 300,
            availableSpots: 82,
            pricePerHour: 30,
            currency: "TWD",
            openingHours: "24/7",
            hasEVCharging: true,
            isAccessible: true,
            isCovered: true,
            photoURL: nil
        ),
        ParkingSpot(
            id: UUID(),
            name: "大安森林公園停車場",
            address: "台北市大安區新生南路二段1號",
            latitude: 25.0296,
            longitude: 121.5353,
            totalSpots: 120,
            availableSpots: 7,
            pricePerHour: 20,
            currency: "TWD",
            openingHours: "6:00 – 22:00",
            hasEVCharging: false,
            isAccessible: true,
            isCovered: false,
            photoURL: nil
        ),
        ParkingSpot(
            id: UUID(),
            name: "西門町地下停車場",
            address: "台北市萬華區中華路一段174號",
            latitude: 25.0424,
            longitude: 121.5079,
            totalSpots: 200,
            availableSpots: 0,
            pricePerHour: 40,
            currency: "TWD",
            openingHours: "24/7",
            hasEVCharging: true,
            isAccessible: true,
            isCovered: true,
            photoURL: nil
        ),
        ParkingSpot(
            id: UUID(),
            name: "台北車站停車場",
            address: "台北市中正區忠孝西路一段49號",
            latitude: 25.0478,
            longitude: 121.5170,
            totalSpots: 450,
            availableSpots: 134,
            pricePerHour: 50,
            currency: "TWD",
            openingHours: "24/7",
            hasEVCharging: true,
            isAccessible: true,
            isCovered: true,
            photoURL: nil
        ),
        ParkingSpot(
            id: UUID(),
            name: "南京東路停車場",
            address: "台北市中山區南京東路二段100號",
            latitude: 25.0524,
            longitude: 121.5339,
            totalSpots: 90,
            availableSpots: 22,
            pricePerHour: 35,
            currency: "TWD",
            openingHours: "7:00 – 23:00",
            hasEVCharging: false,
            isAccessible: true,
            isCovered: false,
            photoURL: nil
        )
    ]

    static var sample: ParkingSpot { samples[0] }
}
