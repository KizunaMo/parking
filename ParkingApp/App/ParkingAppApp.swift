// ParkingAppApp.swift
// ─────────────────────────────────────────────────────────────
// SWIFT LESSON: Every SwiftUI app needs exactly ONE entry point
// marked with @main. This struct conforms to the `App` protocol,
// which tells the system "this is where the app starts".
// ─────────────────────────────────────────────────────────────

import SwiftUI

@main
struct ParkingAppApp: App {

    // SWIFT LESSON: @State creates a piece of state that belongs
    // to this struct. Because AppEnvironment is a class marked
    // @Observable, SwiftUI will automatically re-render any view
    // that reads a property from it when that property changes.
    @State private var environment = ParkingAppEnvironment()

    var body: some Scene {
        // WindowGroup is the standard container for an iOS app's UI.
        WindowGroup {
            // AMOKit provides AMOKitApp which handles the splash →
            // content → error transition for us automatically.
            AMOKitApp(environment: environment) {
                // ✅ App is ready: show the main tab bar
                ContentView()
            } splash: {
                // ⏳ Still bootstrapping: show our branded splash
                SplashView()
            } errorView: { error in
                // ❌ Bootstrap failed: show an error screen
                StartupErrorView(error: error)
            }
        }
    }
}
