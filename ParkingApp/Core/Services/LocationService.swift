// LocationService.swift
// ─────────────────────────────────────────────────────────────
// SWIFT LESSON: CoreLocation is Apple's framework for GPS.
// To use it we need:
//   1. A CLLocationManager — the object that requests & delivers
//      GPS updates.
//   2. A delegate — an object that receives the updates.
//   3. Permission entries in Info.plist (see the Xcode setup
//      guide at the bottom of this file).
//
// We wrap all of this in a Service so AMOKit manages its
// lifecycle (start when app boots, stop when app quits).
// ─────────────────────────────────────────────────────────────

import AMOKit
import CoreLocation
import Foundation

// MARK: - LocationService

/// Provides the user's current GPS location to the rest of the app.
///
/// Why use a class instead of an actor here?
/// CLLocationManagerDelegate must be an NSObject, which can't be
/// an actor. We use @MainActor instead to ensure thread-safety
/// for the @Observable properties.
@MainActor
@Observable
final class LocationService: NSObject, Service {

    // MARK: - Public State (read by ViewModels via ServiceLocator)

    /// The most recently known user coordinate.
    /// `nil` means we haven't received a location yet.
    private(set) var userLocation: CLLocationCoordinate2D?

    /// Human-readable status of location permission.
    private(set) var authorizationStatus: CLAuthorizationStatus = .notDetermined

    /// Whether we currently have a usable location.
    var hasLocation: Bool { userLocation != nil }

    // MARK: - Private

    /// CLLocationManager is the CoreLocation engine.
    private let manager = CLLocationManager()

    // MARK: - Service Protocol

    nonisolated var serviceID: String { "LocationService" }

    func initialize() async throws {
        // Set this class as the delegate so we receive GPS callbacks.
        // CLLocationManagerDelegate methods will be called here.
        manager.delegate = self

        // `desiredAccuracy` trades battery life for precision.
        // `kCLLocationAccuracyHundredMeters` is good enough for
        // finding nearby parking — no need for GPS-level precision.
        manager.desiredAccuracy = kCLLocationAccuracyHundredMeters

        // Request "when in use" permission — only tracks location
        // while the app is in the foreground. This is the minimum
        // needed and is more privacy-friendly than "always on".
        // ⚠️ You MUST add NSLocationWhenInUseUsageDescription to
        // Info.plist or the app will crash. See note at bottom.
        manager.requestWhenInUseAuthorization()

        print("LocationService initialized")
    }

    func shutdown() async {
        manager.stopUpdatingLocation()
        print("LocationService shutdown")
    }

    // MARK: - Public API

    /// Start receiving continuous location updates.
    func startUpdating() {
        manager.startUpdatingLocation()
    }

    /// Stop location updates (saves battery).
    func stopUpdating() {
        manager.stopUpdatingLocation()
    }

    /// Request a single one-time location fix.
    func requestOnce() {
        manager.requestLocation()
    }
}

// MARK: - CLLocationManagerDelegate

/// These methods are called by CoreLocation on the main thread.
/// They update our @Observable properties, which automatically
/// triggers UI re-renders in any view that reads them.
extension LocationService: CLLocationManagerDelegate {

    /// Called when the user's location updates.
    nonisolated func locationManager(
        _ manager: CLLocationManager,
        didUpdateLocations locations: [CLLocation]
    ) {
        guard let latest = locations.last else { return }
        // Jump back to MainActor to update @Observable state.
        Task { @MainActor in
            self.userLocation = latest.coordinate
        }
    }

    /// Called when CoreLocation fails (e.g. GPS unavailable indoors).
    nonisolated func locationManager(
        _ manager: CLLocationManager,
        didFailWithError error: Error
    ) {
        print("LocationService error: \(error.localizedDescription)")
    }

    /// Called whenever the user changes the permission (in Settings).
    nonisolated func locationManagerDidChangeAuthorization(
        _ manager: CLLocationManager
    ) {
        Task { @MainActor in
            self.authorizationStatus = manager.authorizationStatus
            // If granted, immediately start updating so the map
            // centres on the user as soon as permission is given.
            if manager.authorizationStatus == .authorizedWhenInUse ||
               manager.authorizationStatus == .authorizedAlways {
                manager.startUpdatingLocation()
            }
        }
    }
}

// ─────────────────────────────────────────────────────────────
// INFO.PLIST SETUP (required for CoreLocation)
// ─────────────────────────────────────────────────────────────
// In Xcode, open your target → Info tab, and add:
//
//   Key:   NSLocationWhenInUseUsageDescription
//   Value: "ParkingApp needs your location to show
//           nearby parking spots."
//
// Without this key Apple will REJECT your App Store submission.
// ─────────────────────────────────────────────────────────────
