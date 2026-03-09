// ParkingDetailView.swift
// ─────────────────────────────────────────────────────────────
// SWIFT LESSON: This bottom sheet shows all details for a
// selected parking spot.
//
// Fixes applied vs. original:
//   - Map(coordinateRegion: interactionModes:) → use .disabled()
//     modifier instead (iOS 17 compatible)
//   - .secondarySystemBackground → Color(UIColor.secondarySystemBackground)
//   - .tertiary foreground style → use explicit Color values
// ─────────────────────────────────────────────────────────────

import MapKit
import SwiftUI

// MARK: - Parking Detail View

struct ParkingDetailView: View {

    let spot: ParkingSpot

    // @Environment(\.dismiss) gives us a function to close
    // the current sheet / navigation stack entry.
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 24) {
                    DetailHeaderSection(spot: spot)
                    DetailMiniMap(spot: spot)
                    DetailAvailabilitySection(spot: spot)
                    DetailFeaturesSection(spot: spot)
                    NavigateButton(spot: spot)
                }
                .padding(.horizontal, 20)
                .padding(.bottom, 32)
            }
            .navigationTitle(spot.name)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button("Done") { dismiss() }
                }
            }
        }
    }
}

// MARK: - Header Section

struct DetailHeaderSection: View {
    let spot: ParkingSpot

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            StatusBadge(status: spot.availabilityStatus)

            Label(spot.address, systemImage: "mappin.circle")
                .font(.subheadline)
                .foregroundStyle(.secondary)

            Label(spot.openingHours, systemImage: "clock")
                .font(.subheadline)
                .foregroundStyle(.secondary)
        }
        .padding(.top, 8)
    }
}

// MARK: - Mini Map

struct DetailMiniMap: View {
    let spot: ParkingSpot

    @State private var region: MKCoordinateRegion

    init(spot: ParkingSpot) {
        self.spot = spot
        _region = State(initialValue: MKCoordinateRegion(
            center: spot.coordinate,
            span: MKCoordinateSpan(latitudeDelta: 0.005, longitudeDelta: 0.005)
        ))
    }

    var body: some View {
        // SWIFT LESSON: Map(coordinateRegion:annotationItems:annotationContent:)
        // is the iOS 14–16 compatible way to show pins on a map.
        // The newer Annotation{} closure syntax only works with
        // Map(initialPosition:) which requires iOS 17's new MapKit API.
        //
        // We pass a single-element array as annotationItems and use
        // MapMarker — the simplest built-in pin view.
        Map(coordinateRegion: $region,
            annotationItems: [spot]) { item in
            MapMarker(coordinate: item.coordinate, tint: .blue)
        }
        .frame(height: 180)
        .clipShape(RoundedRectangle(cornerRadius: 16))
        .disabled(true)
        .allowsHitTesting(false)
    }
}

// MARK: - Availability Section

struct DetailAvailabilitySection: View {
    let spot: ParkingSpot

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            Text("Availability & Pricing")
                .font(.headline)

            LazyVGrid(
                columns: [GridItem(.flexible()), GridItem(.flexible())],
                alignment: .leading,
                spacing: 12
            ) {
                InfoCell(icon: "car.fill",
                         title: "Total Spots",
                         value: "\(spot.totalSpots)")
                InfoCell(icon: "car.2.fill",
                         title: "Available",
                         // SWIFT LESSON: Optional.map transforms
                         // the wrapped value if it exists.
                         // spot.availableSpots is Int? (optional Int)
                         value: spot.availableSpots.map { "\($0)" } ?? "—")
                InfoCell(icon: "dollarsign.circle.fill",
                         title: "Price",
                         value: spot.formattedPrice)
                InfoCell(icon: "clock.fill",
                         title: "Hours",
                         value: spot.openingHours)
            }
        }
        .padding(16)
        // SWIFT LESSON: Color(UIColor.secondarySystemBackground)
        // is the iOS 17-compatible way to get adaptive background
        // colours that work in both Light and Dark mode.
        .background(
            Color(UIColor.secondarySystemBackground),
            in: RoundedRectangle(cornerRadius: 16)
        )
    }
}

// MARK: - Features Section

struct DetailFeaturesSection: View {
    let spot: ParkingSpot

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("Facilities")
                .font(.headline)

            HStack(spacing: 16) {
                FeatureBadge(icon: "bolt.car.fill",  label: "EV Charging",
                             isActive: spot.hasEVCharging)
                FeatureBadge(icon: "figure.roll",    label: "Accessible",
                             isActive: spot.isAccessible)
                FeatureBadge(icon: "building.2.fill", label: "Covered",
                             isActive: spot.isCovered)
                Spacer()
            }
        }
    }
}

// MARK: - Navigate Button

struct NavigateButton: View {
    let spot: ParkingSpot

    var body: some View {
        Button { openInMaps() } label: {
            Label("Get Directions",
                  systemImage: "arrow.triangle.turn.up.right.diamond.fill")
                .font(.headline)
                .frame(maxWidth: .infinity)
                .padding(.vertical, 14)
                .background(Color.blue)
                .foregroundStyle(.white)
                .clipShape(RoundedRectangle(cornerRadius: 14))
        }
    }

    private func openInMaps() {
        let placemark = MKPlacemark(coordinate: spot.coordinate)
        let mapItem   = MKMapItem(placemark: placemark)
        mapItem.name  = spot.name
        mapItem.openInMaps(launchOptions: [
            MKLaunchOptionsDirectionsModeKey: MKLaunchOptionsDirectionsModeDriving
        ])
    }
}

// MARK: - Shared Sub-components

struct InfoCell: View {
    let icon: String
    let title: String
    let value: String

    var body: some View {
        HStack(spacing: 10) {
            Image(systemName: icon)
                .font(.callout)
                .foregroundStyle(.blue)
                .frame(width: 24)
            VStack(alignment: .leading, spacing: 2) {
                Text(title)
                    .font(.caption)
                    .foregroundStyle(.secondary)
                Text(value)
                    .font(.subheadline.bold())
            }
        }
    }
}

struct FeatureBadge: View {
    let icon: String
    let label: String
    let isActive: Bool

    var body: some View {
        VStack(spacing: 4) {
            Image(systemName: icon)
                .font(.title3)
                // SWIFT LESSON: We use Color.gray instead of .tertiary
                // because .tertiary is a ShapeStyle, not a plain Color,
                // and the compiler can't infer the type here.
                .foregroundStyle(isActive ? Color.blue : Color.gray)
            Text(label)
                .font(.caption2)
                .foregroundStyle(isActive ? Color.primary : Color.gray)
        }
        .frame(width: 72)
        .padding(.vertical, 8)
        .background(
            isActive ? Color.blue.opacity(0.1) : Color.secondary.opacity(0.08),
            in: RoundedRectangle(cornerRadius: 10)
        )
    }
}

struct StatusBadge: View {
    let status: AvailabilityStatus

    private var color: Color {
        switch status {
        case .available: return .green
        case .limited:   return .orange
        case .full:      return .red
        case .unknown:   return .gray
        }
    }

    var body: some View {
        Text(status.label)
            .font(.caption.bold())
            .foregroundStyle(.white)
            .padding(.horizontal, 10)
            .padding(.vertical, 4)
            .background(color, in: Capsule())
    }
}

#Preview {
    ParkingDetailView(spot: .sample)
}
