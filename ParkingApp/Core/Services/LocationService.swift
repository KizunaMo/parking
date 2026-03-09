// LocationService.swift
// ─────────────────────────────────────────────────────────────
// SWIFT LESSON: CoreLocation is Apple's GPS framework.
// Key requirements:
//   1. A CLLocationManager — requests and delivers GPS updates.
//   2. A delegate (CLLocationManagerDelegate) to receive them.
//   3. NSLocationWhenInUseUsageDescription in Info.plist.
//
// We wrap this in an AMOKit Service so its lifecycle is managed
// by AppEnvironment (start on bootstrap, stop on shutdown).
// ─────────────────────────────────────────────────────────────

import AMOKit
import CoreLocation
import Foundation

// MARK: - LocationService

/// Provides the user's current GPS location.
///
/// Why a class and not an actor?
/// CLLocationManagerDelegate requires NSObject, which cannot be
/// an actor. We use @MainActor for thread-safety instead.
@MainActor
final class LocationService: NSObject, Service {

    // MARK: - Public State

    /// Most recent GPS coordinate. nil until first fix received.
    private(set) var userLocation: CLLocationCoordinate2D?

    /// Current permission state.
    private(set) var authorizationStatus: CLAuthorizationStatus = .notDetermined

    var hasLocation: Bool { userLocation != nil }

    // MARK: - Private

    private let manager = CLLocationManager()

    // MARK: - Service Lifecycle

    nonisolated var serviceID: String { "LocationService" }

    func initialize() async throws {
        // SWIFT LESSON: `nonisolated` delegate assignment means we
        // assign the delegate without the actor hop. Because
        // CLLocationManager is created on MainActor, this is safe.
        manager.delegate = self
        manager.desiredAccuracy = kCLLocationAccuracyHundredMeters

        // Request "when in use" permission — only tracks while
        // the app is in the foreground. Requires Info.plist entry:
        //   NSLocationWhenInUseUsageDescription
        manager.requestWhenInUseAuthorization()
    }

    func shutdown() async {
        manager.stopUpdatingLocation()
    }

    // MARK: - Public API

    func startUpdating() {
        manager.startUpdatingLocation()
    }

    func stopUpdating() {
        manager.stopUpdatingLocation()
    }

    func requestOnce() {
        manager.requestLocation()
    }
}

// MARK: - CLLocationManagerDelegate

extension LocationService: CLLocationManagerDelegate {

    nonisolated func locationManager(
        _ manager: CLLocationManager,
        didUpdateLocations locations: [CLLocation]
    ) {
        guard let latest = locations.last else { return }
        // Jump to MainActor to safely update @Observable state
        Task { @MainActor in
            self.userLocation = latest.coordinate
        }
    }

    nonisolated func locationManager(
        _ manager: CLLocationManager,
        didFailWithError error: Error
    ) {
        print("LocationService error: \(error.localizedDescription)")
    }

    nonisolated func locationManagerDidChangeAuthorization(
        _ manager: CLLocationManager
    ) {
        Task { @MainActor in
            self.authorizationStatus = manager.authorizationStatus
            if manager.authorizationStatus == .authorizedWhenInUse ||
               manager.authorizationStatus == .authorizedAlways {
                manager.startUpdatingLocation()
            }
        }
    }
}
