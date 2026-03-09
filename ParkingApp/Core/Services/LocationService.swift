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

    // MARK: - Init

    // SWIFT LESSON: We set up the delegate in init (not just initialize())
    // because MapViewModel creates LocationService directly without going
    // through the ServiceLocator lifecycle. Setting delegate here ensures
    // it is always assigned before any location method is called.
    override init() {
        super.init()
        manager.delegate = self
        manager.desiredAccuracy = kCLLocationAccuracyBestForNavigation
        // 在 init 就請求權限，不等 initialize()
        // 因為 MapViewModel 直接 new LocationService()
        // 不經過 ServiceLocator，initialize() 不一定會被呼叫
        manager.requestWhenInUseAuthorization()
    }

    // MARK: - Service Lifecycle

    nonisolated var serviceID: String { "LocationService" }

    func initialize() async throws {
        // 權限已在 init 請求，這裡只需啟動更新
        manager.startUpdatingLocation()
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

    // SWIFT LESSON: requestLocation() requires the delegate to be set
    // AND the app to already have location permission. It is fragile.
    // Using startUpdating() is more reliable — it keeps trying until
    // it gets a fix, and stops when you call stopUpdating().
    func requestOnce() {
        // Use startUpdating instead of requestLocation() to avoid
        // the "Delegate must respond to didUpdateLocations" crash
        // that occurs when the manager is not fully initialised yet.
        manager.startUpdatingLocation()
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
        // SWIFT LESSON: CLLocationManager is not Sendable, so we cannot
        // pass `manager` into a @MainActor Task closure — Swift 6 strict
        // concurrency would flag that as a potential data race.
        //
        // Solution: read the Sendable value (CLAuthorizationStatus is an
        // enum, so it IS Sendable) here on the calling thread, then send
        // only that value across the concurrency boundary.
        let status = manager.authorizationStatus
        Task { @MainActor in
            self.authorizationStatus = status
            if status == .authorizedWhenInUse || status == .authorizedAlways {
                // self.manager is safe here — it lives on @MainActor
                self.manager.startUpdatingLocation()
            }
        }
    }
}
