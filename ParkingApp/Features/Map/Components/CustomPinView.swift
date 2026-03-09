// CustomPinView.swift
// ─────────────────────────────────────────────────────────────
// SWIFT LESSON: @State inside a component is "local" state —
// it belongs to this view instance and is not shared upward.
// The pulsing animation only needs to live here, not in the
// ViewModel, because it's purely visual.
// ─────────────────────────────────────────────────────────────

import SwiftUI

/// The purple pin shown for user-dropped custom locations.
struct CustomPinView: View {

    let pin: CustomPin

    // Local animation state — purely visual, belongs here not in ViewModel
    @State private var isPulsing = false

    var body: some View {
        VStack(spacing: 3) {
            ZStack {
                // Animated pulse ring
                Circle()
                    .fill(Color.purple.opacity(0.2))
                    .frame(width: 44, height: 44)
                    .scaleEffect(isPulsing ? 1.4 : 1.0)
                    // SWIFT LESSON: .repeatForever(autoreverses: true)
                    // makes the animation bounce back and forth forever.
                    .animation(
                        .easeInOut(duration: 1.2).repeatForever(autoreverses: true),
                        value: isPulsing
                    )

                // Pin body
                Circle()
                    .fill(Color.purple)
                    .frame(width: 30, height: 30)
                    .shadow(color: .purple.opacity(0.4), radius: 4, y: 2)

                Image(systemName: "mappin")
                    .font(.system(size: 15, weight: .bold))
                    .foregroundStyle(.white)
            }

            // Title label below pin
            Text(pin.title)
                .font(.caption2.bold())
                .foregroundStyle(.white)
                .lineLimit(1)
                .padding(.horizontal, 7)
                .padding(.vertical, 3)
                .background(Color.purple, in: Capsule())
        }
        // Start pulsing as soon as this view appears on screen
        .onAppear { isPulsing = true }
    }
}

#Preview {
    CustomPinView(pin: CustomPin(
        coordinate: .init(latitude: 25.04, longitude: 121.51),
        title: "My Car",
        note: "Parked near exit B"
    ))
    .padding()
    .background(Color.gray.opacity(0.3))
}
