// ParkingDetailView.swift
// ─────────────────────────────────────────────────────────────
// SWIFT LESSON: This is a bottom sheet (presented via .sheet)
// that shows all details for a selected parking spot.
//
// Key SwiftUI concepts used here:
//   ScrollView   — scrollable container
//   VStack/HStack — vertical/horizontal stack layouts
//   LazyVGrid    — grid that creates items on demand
//   .foregroundStyle — sets text / icon colour
// ─────────────────────────────────────────────────────────────

import MapKit
import SwiftUI

// MARK: - Parking Detail View

struct ParkingDetailView: View {

    let spot: ParkingSpot

    // SWIFT LESSON: @Environment lets you read values injected
    // by parent views. `\.dismiss` is a built-in environment
    // value that dismisses the current sheet.
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 24) {

                    // ── Header: name, address, status badge ──
                    DetailHeaderSection(spot: spot)

                    // ── Mini map showing the spot's location ─
                    DetailMiniMap(spot: spot)

                    // ── Availability & pricing info ──────────
                    DetailAvailabilitySection(spot: spot)

                    // ── Feature icons (EV, covered, accessible)
                    DetailFeaturesSection(spot: spot)

                    // ── Navigate button ──────────────────────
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
            // Availability badge
            StatusBadge(status: spot.availabilityStatus)

            // Address
            Label(spot.address, systemImage: "mappin.circle")
                .font(.subheadline)
                .foregroundStyle(.secondary)

            // Opening hours
            Label(spot.openingHours, systemImage: "clock")
                .font(.subheadline)
                .foregroundStyle(.secondary)
        }
        .padding(.top, 8)
    }
}

// MARK: - Mini Map

/// An embedded non-interactive map showing the parking spot.
struct DetailMiniMap: View {
    let spot: ParkingSpot

    // Local state for the mini map's region
    @State private var region: MKCoordinateRegion

    init(spot: ParkingSpot) {
        self.spot = spot
        // Set the initial region centred on the spot
        _region = State(initialValue: MKCoordinateRegion(
            center: spot.coordinate,
            span: MKCoordinateSpan(latitudeDelta: 0.005, longitudeDelta: 0.005)
        ))
    }

    var body: some View {
        Map(coordinateRegion: $region, interactionModes: []) {
            // A single annotation on the map
            Annotation(spot.name, coordinate: spot.coordinate) {
                Image(systemName: "p.circle.fill")
                    .font(.title)
                    .foregroundStyle(.blue)
            }
        }
        .frame(height: 180)
        .clipShape(RoundedRectangle(cornerRadius: 16))
        // .allowsHitTesting(false) makes it non-interactive
        .allowsHitTesting(false)
    }
}

// MARK: - Availability Section

struct DetailAvailabilitySection: View {
    let spot: ParkingSpot

    var body: some View {
        // A card-style container
        VStack(alignment: .leading, spacing: 16) {
            Text("Availability & Pricing")
                .font(.headline)

            // LazyVGrid creates a 2-column grid layout.
            // GridItem(.flexible()) means each column takes
            // equal available width.
            LazyVGrid(columns: [GridItem(.flexible()), GridItem(.flexible())],
                      alignment: .leading, spacing: 12)
            {
                InfoCell(
                    icon: "car.fill",
                    title: "Total Spots",
                    value: "\(spot.totalSpots)"
                )
                InfoCell(
                    icon: "car.2.fill",
                    title: "Available",
                    value: spot.availableSpots.map { "\($0)" } ?? "—"
                )
                InfoCell(
                    icon: "dollarsign.circle.fill",
                    title: "Price",
                    value: spot.formattedPrice
                )
                InfoCell(
                    icon: "clock.fill",
                    title: "Hours",
                    value: spot.openingHours
                )
            }
        }
        .padding(16)
        .background(.secondarySystemBackground, in: RoundedRectangle(cornerRadius: 16))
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
                FeatureBadge(
                    icon: "bolt.car.fill",
                    label: "EV Charging",
                    isActive: spot.hasEVCharging
                )
                FeatureBadge(
                    icon: "figure.roll",
                    label: "Accessible",
                    isActive: spot.isAccessible
                )
                FeatureBadge(
                    icon: "building.2.fill",
                    label: "Covered",
                    isActive: spot.isCovered
                )
                Spacer()
            }
        }
    }
}

// MARK: - Navigate Button

/// Opens Apple Maps with directions to the parking spot.
struct NavigateButton: View {
    let spot: ParkingSpot

    var body: some View {
        Button {
            openInMaps()
        } label: {
            Label("Get Directions", systemImage: "arrow.triangle.turn.up.right.diamond.fill")
                .font(.headline)
                .frame(maxWidth: .infinity)
                .padding(.vertical, 14)
                .background(Color.blue)
                .foregroundStyle(.white)
                .clipShape(RoundedRectangle(cornerRadius: 14))
        }
    }

    /// Opens the built-in Maps app with turn-by-turn directions.
    private func openInMaps() {
        // MKMapItem wraps a coordinate for use with MapKit APIs.
        let placemark = MKPlacemark(coordinate: spot.coordinate)
        let mapItem = MKMapItem(placemark: placemark)
        mapItem.name = spot.name

        // MKMapItem.openMaps launches the Maps app with our item
        // highlighted and the driving-directions mode active.
        mapItem.openInMaps(launchOptions: [
            MKLaunchOptionsDirectionsModeKey: MKLaunchOptionsDirectionsModeDriving
        ])
    }
}

// MARK: - Reusable Sub-Components

/// A small cell showing an icon, title, and value.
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

/// A pill badge indicating whether a feature is available.
struct FeatureBadge: View {
    let icon: String
    let label: String
    let isActive: Bool

    var body: some View {
        VStack(spacing: 4) {
            Image(systemName: icon)
                .font(.title3)
                .foregroundStyle(isActive ? .blue : .tertiary)
            Text(label)
                .font(.caption2)
                .foregroundStyle(isActive ? .primary : .tertiary)
        }
        .frame(width: 72)
        .padding(.vertical, 8)
        .background(
            isActive ? Color.blue.opacity(0.1) : Color.secondary.opacity(0.08),
            in: RoundedRectangle(cornerRadius: 10)
        )
    }
}

/// Coloured pill showing availability status.
struct StatusBadge: View {
    let status: AvailabilityStatus

    private var color: Color {
        switch status {
        case .available: return .green
        case .limited:   return .orange
        case .full:       return .red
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

// MARK: - Preview

#Preview {
    ParkingDetailView(spot: .sample)
}
