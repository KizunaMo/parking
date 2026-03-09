// AddEditPinSheets.swift
// ─────────────────────────────────────────────────────────────
// SWIFT LESSON: Sheets are modal views that slide up from the
// bottom. We use two here:
//   AddPinSheet  — shown after a long-press, to name a new pin
//   EditPinSheet — shown when tapping an existing pin
//
// Both sheets use callbacks (closures) to communicate back to
// the ViewModel. This keeps the sheets "dumb" — they don't
// know about MapViewModel at all, making them reusable.
// ─────────────────────────────────────────────────────────────

import SwiftUI

// MARK: - Add Pin Sheet

struct AddPinSheet: View {

    // SWIFT LESSON: Closures as parameters are how SwiftUI
    // components communicate "upward" without tight coupling.
    // The sheet calls `onSave` when the user taps Save,
    // passing the title and note back to the caller.
    let onSave: (_ title: String, _ note: String) -> Void
    let onCancel: () -> Void

    @State private var title = ""
    @State private var note  = ""

    // @FocusState moves keyboard focus to the title field
    // automatically when the sheet appears.
    @FocusState private var titleFocused: Bool

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    TextField("Title  (e.g. My Car, Good Spot…)", text: $title)
                        .focused($titleFocused)

                    // `axis: .vertical` makes the TextField expand
                    // downward as the user types more text.
                    TextField("Note (optional)", text: $note, axis: .vertical)
                        .lineLimit(3...6)
                } header: {
                    Text("Pin Details")
                } footer: {
                    Text("This pin will be saved on your device.")
                }

                Section {
                    Label("Tap and hold on the map to drop a pin at any location.",
                          systemImage: "hand.tap")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
            }
            .navigationTitle("Add Pin")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel", action: onCancel)
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Save") {
                        onSave(title.isEmpty ? "My Pin" : title, note)
                    }
                    .fontWeight(.semibold)
                }
            }
            .onAppear { titleFocused = true }
        }
    }
}

// MARK: - Edit Pin Sheet

struct EditPinSheet: View {

    let pin: CustomPin
    let onSave: (CustomPin) -> Void
    let onDelete: () -> Void

    @State private var title: String
    @State private var note: String
    @State private var showDeleteAlert = false

    // SWIFT LESSON: When you need to pre-populate @State from a
    // parameter, use a custom init. `_title` refers to the
    // State's internal storage, and `State(initialValue:)`
    // sets its starting value before the view renders.
    init(pin: CustomPin, onSave: @escaping (CustomPin) -> Void, onDelete: @escaping () -> Void) {
        self.pin = pin
        self.onSave = onSave
        self.onDelete = onDelete
        _title = State(initialValue: pin.title)
        _note  = State(initialValue: pin.note)
    }

    var body: some View {
        NavigationStack {
            Form {
                Section("Pin Details") {
                    TextField("Title", text: $title)
                    TextField("Note", text: $note, axis: .vertical)
                        .lineLimit(3...6)
                }

                Section {
                    // Coordinates shown for reference (read-only)
                    LabeledContent("Latitude",  value: String(format: "%.5f", pin.latitude))
                    LabeledContent("Longitude", value: String(format: "%.5f", pin.longitude))
                }

                Section {
                    Button(role: .destructive) {
                        showDeleteAlert = true
                    } label: {
                        Label("Delete Pin", systemImage: "trash")
                    }
                }
            }
            .navigationTitle("Edit Pin")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("Save") {
                        onSave(CustomPin(
                            id: pin.id,
                            coordinate: pin.coordinate,
                            title: title.isEmpty ? "My Pin" : title,
                            note: note
                        ))
                    }
                    .fontWeight(.semibold)
                }
            }
            // SWIFT LESSON: .confirmationDialog shows a native
            // iOS action sheet — better UX than a plain Alert
            // for destructive actions.
            .confirmationDialog(
                "Delete \"\(pin.title)\"?",
                isPresented: $showDeleteAlert,
                titleVisibility: .visible
            ) {
                Button("Delete Pin", role: .destructive, action: onDelete)
                Button("Cancel", role: .cancel) { }
            } message: {
                Text("This cannot be undone.")
            }
        }
    }
}
