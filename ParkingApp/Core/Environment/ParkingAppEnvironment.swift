// ParkingAppEnvironment.swift
// ─────────────────────────────────────────────────────────────
// SWIFT LESSON: This class is our app's "startup manager".
// It inherits from AMOKit's AppEnvironment, which gives us a
// structured bootstrap lifecycle:
//   1. registerServices()   — wire up all dependencies
//   2. initializeAll()      — start each service
//   3. onBootstrapCompleted() — mark app as ready
//
// Think of it like a dependency injection container from
// frameworks like .NET's IServiceCollection.
// ─────────────────────────────────────────────────────────────

import AMOKit
import Foundation

// @MainActor means every method here runs on the main thread,
// which is required for updating @Observable properties safely.
@MainActor
final class ParkingAppEnvironment: AppEnvironment {

    // MARK: - Service Registration

    /// Register all app-wide services into the ServiceLocator.
    /// The ServiceLocator is AMOKit's DI (Dependency Injection)
    /// container — services registered here can be retrieved
    /// from anywhere in the app without passing them around.
    override func registerServices() async throws {

        // ParkingService handles fetching & caching parking data.
        // We register the concrete class under its protocol type
        // so that other code depends on the protocol, not the
        // implementation — this makes testing easier.
        let parkingService = ParkingService()
        try await ServiceLocator.shared.register(parkingService)

        // LocationService wraps CoreLocation to get user's GPS
        // position. We expose it as a Service so it can be
        // cleanly started/stopped via lifecycle hooks.
        let locationService = LocationService()
        try await ServiceLocator.shared.register(locationService)
    }

    // MARK: - Lifecycle Hooks

    /// Called after all services have been initialized.
    /// Good place for analytics, feature flags, etc.
    override func onBootstrapCompleted() async {
        print("✅ ParkingApp bootstrap completed")
    }

    /// Called if any service throws during initialization.
    override func onBootstrapFailed(_ error: Error) async {
        print("❌ ParkingApp bootstrap failed: \(error)")
    }
}
