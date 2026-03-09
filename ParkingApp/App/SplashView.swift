// SplashView.swift
// ─────────────────────────────────────────────────────────────
// SWIFT LESSON: This view appears while the app is bootstrapping
// (setting up services). It uses animations to make the wait
// feel polished.
//
// `@State private var isAnimating` drives CSS-like animations
// via `.onAppear` + `.animation`.
// ─────────────────────────────────────────────────────────────

import SwiftUI

struct SplashView: View {

    // Local animation state
    @State private var isAnimating = false
    @State private var pulseScale = 1.0

    var body: some View {
        ZStack {
            // Gradient background
            LinearGradient(
                colors: [Color.blue, Color(red: 0, green: 0.5, blue: 1.0)],
                startPoint: .topLeading,
                endPoint: .bottomTrailing
            )
            .ignoresSafeArea()

            VStack(spacing: 24) {

                // App icon / logo
                ZStack {
                    Circle()
                        .fill(.white.opacity(0.2))
                        .frame(width: 120, height: 120)
                        .scaleEffect(pulseScale)

                    Image(systemName: "p.circle.fill")
                        .font(.system(size: 64))
                        .foregroundStyle(.white)
                        .scaleEffect(isAnimating ? 1.0 : 0.6)
                }

                VStack(spacing: 8) {
                    Text("ParkingApp")
                        .font(.largeTitle.bold())
                        .foregroundStyle(.white)

                    Text("Find parking near you")
                        .font(.subheadline)
                        .foregroundStyle(.white.opacity(0.8))
                }
                .opacity(isAnimating ? 1 : 0)
                .offset(y: isAnimating ? 0 : 20)

                // Loading indicator
                ProgressView()
                    .tint(.white)
                    .padding(.top, 20)
                    .opacity(isAnimating ? 1 : 0)
            }
        }
        .onAppear {
            // SWIFT LESSON: withAnimation wraps state changes in
            // an animation. SwiftUI interpolates between the
            // before and after values automatically.
            withAnimation(.easeOut(duration: 0.8)) {
                isAnimating = true
            }
            // Repeat a subtle pulsing animation on the background circle
            withAnimation(.easeInOut(duration: 1.2).repeatForever(autoreverses: true)) {
                pulseScale = 1.15
            }
        }
    }
}

// MARK: - Startup Error View

/// Shown if something goes wrong during app bootstrap.
struct StartupErrorView: View {
    let error: Error

    var body: some View {
        VStack(spacing: 24) {
            Image(systemName: "exclamationmark.octagon.fill")
                .font(.system(size: 64))
                .foregroundStyle(.red)

            Text("Unable to Start")
                .font(.title.bold())

            Text(error.localizedDescription)
                .font(.subheadline)
                .foregroundStyle(.secondary)
                .multilineTextAlignment(.center)
                .padding(.horizontal, 32)

            Button("Restart App") {
                // In a real app, use a deep link or URL scheme
                // to tell the system to re-launch.
                // For now, this is a placeholder.
            }
            .buttonStyle(.borderedProminent)
        }
        .padding()
    }
}

#Preview {
    SplashView()
}
