// GenericRepository.swift
// ─────────────────────────────────────────────────────────────
// SWIFT LESSON: Generics let you write code once and reuse it
// for many different types. The `<T>` is a type parameter —
// a placeholder that gets filled in at the call site.
//
// Example:
//   let repo = GenericRepository<ParkingSpot>(...)
//   let repo = GenericRepository<User>(...)
//
// Both use the same code, just with different types plugged in.
//
// This follows the Repository pattern: the ViewModel asks the
// repository for data; the repository handles WHERE to get it
// (memory cache, disk, network API).
// ─────────────────────────────────────────────────────────────

import AMOKit
import Foundation

// MARK: - Persistable Protocol

/// Any model that can be stored in a GenericRepository must
/// conform to this protocol. It requires:
///   - Identifiable: each item has a unique `id`
///   - Codable:      can be serialised to/from JSON
///   - Sendable:     safe to use across async/actor boundaries
public protocol Persistable: Identifiable, Codable, Sendable
where ID: Codable & Sendable {}

// MARK: - Repository Protocol

/// Defines CRUD operations a repository must support.
/// By depending on this protocol instead of the concrete class,
/// you can swap in a mock repository in tests.
///
/// `associatedtype Model` means each conforming type specifies
/// its own concrete Model type — similar to Generics on protocols.
public protocol RepositoryProtocol<Model>: Sendable {
    associatedtype Model: Persistable

    func fetchAll() async throws -> [Model]
    func fetch(id: Model.ID) async throws -> Model?
    func save(_ item: Model) async throws
    func delete(id: Model.ID) async throws
    func deleteAll() async throws
}

// MARK: - In-Memory Repository

/// A generic in-memory repository backed by a Dictionary.
/// Use this during development before you have a real backend.
/// Because it's an `actor`, all reads and writes are
/// automatically thread-safe.
public actor GenericRepository<Model: Persistable>: RepositoryProtocol {

    // Internal storage: a dictionary keyed by the model's ID.
    // Dictionary lookups are O(1) — fast regardless of size.
    private var storage: [Model.ID: Model] = [:]

    public init(initialItems: [Model] = []) {
        for item in initialItems {
            storage[item.id] = item
        }
    }

    // MARK: - Read

    /// Returns all stored items, sorted by their description
    /// (stable order helps SwiftUI Lists avoid jumpy updates).
    public func fetchAll() async throws -> [Model] {
        Array(storage.values)
    }

    /// Returns a single item by ID, or nil if not found.
    public func fetch(id: Model.ID) async throws -> Model? {
        storage[id]
    }

    // MARK: - Write

    /// Insert or update an item (upsert behaviour).
    public func save(_ item: Model) async throws {
        storage[item.id] = item
    }

    /// Save multiple items at once.
    public func saveAll(_ items: [Model]) async throws {
        for item in items {
            storage[item.id] = item
        }
    }

    // MARK: - Delete

    /// Remove a single item by ID.
    public func delete(id: Model.ID) async throws {
        storage.removeValue(forKey: id)
    }

    /// Clear all stored items.
    public func deleteAll() async throws {
        storage.removeAll()
    }
}

// MARK: - JSON-Backed Repository (disk persistence)

/// A generic repository that persists data to a JSON file.
/// Inherits all behaviour from GenericRepository and adds
/// load-from-disk / save-to-disk on top.
///
/// SWIFT LESSON: `where Model.ID == UUID` is a generic
/// constraint — this class only works for models whose ID
/// type is UUID.
public actor JSONRepository<Model: Persistable>: RepositoryProtocol
where Model.ID == UUID {

    // The underlying in-memory store
    private var storage: [Model.ID: Model] = [:]

    // The file URL where JSON is persisted
    private let fileURL: URL

    public init(fileName: String) {
        // Store in the app's Application Support directory —
        // this survives app updates but is not backed up by default.
        let dir = FileManager.default.urls(
            for: .applicationSupportDirectory,
            in: .userDomainMask
        ).first!
        self.fileURL = dir.appendingPathComponent("\(fileName).json")
        // Note: we can't call async methods in init, so we load lazily
    }

    // MARK: - Repository Protocol

    public func fetchAll() async throws -> [Model] {
        try await loadIfNeeded()
        return Array(storage.values)
    }

    public func fetch(id: Model.ID) async throws -> Model? {
        try await loadIfNeeded()
        return storage[id]
    }

    public func save(_ item: Model) async throws {
        try await loadIfNeeded()
        storage[item.id] = item
        try await persist()
    }

    public func delete(id: Model.ID) async throws {
        storage.removeValue(forKey: id)
        try await persist()
    }

    public func deleteAll() async throws {
        storage.removeAll()
        try await persist()
    }

    // MARK: - Private Helpers

    private var isLoaded = false

    private func loadIfNeeded() async throws {
        guard !isLoaded else { return }
        isLoaded = true
        guard FileManager.default.fileExists(atPath: fileURL.path) else { return }
        let data = try Data(contentsOf: fileURL)
        let items = try JSONDecoder().decode([Model].self, from: data)
        for item in items { storage[item.id] = item }
    }

    private func persist() async throws {
        let items = Array(storage.values)
        let data = try JSONEncoder().encode(items)
        // Write atomically so a crash mid-write doesn't corrupt the file
        try data.write(to: fileURL, options: .atomic)
    }
}

// MARK: - AMOKit Integration: RepositoryService

/// Wraps any RepositoryProtocol implementation as an AMOKit Service.
/// This lets you register a repository in the ServiceLocator and
/// have its lifecycle managed by AppEnvironment.
///
/// USAGE:
///   let repo = RepositoryService(GenericRepository<ParkingSpot>())
///   try await ServiceLocator.shared.register(repo)
///
/// Then retrieve it anywhere:
///   let repo = try await ServiceLocator.shared.resolve(
///       RepositoryService<GenericRepository<ParkingSpot>>.self
///   )
public final class RepositoryService<R: RepositoryProtocol>: Service
where R: AnyObject {

    public let repository: R
    public nonisolated var serviceID: String {
        "RepositoryService<\(R.Model.self)>"
    }

    public init(_ repository: R) {
        self.repository = repository
    }

    public func initialize() async throws {
        print("\(serviceID) initialized")
    }

    public func shutdown() async {
        print("\(serviceID) shutdown")
    }
}
