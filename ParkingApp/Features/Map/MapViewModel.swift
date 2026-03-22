// MapViewModel.swift
// ─────────────────────────────────────────────────────────────
// 搜尋架構說明：
//
//   MKLocalSearchCompleter  — 打字時即時顯示建議清單
//     就像 Apple Maps 打「信義」會馬上跳出「信義區」「信義路」
//     這個是「自動完成」，不是最終搜尋結果
//
//   MKLocalSearch           — 點了建議之後，查詢完整座標
//     把 MKLocalSearchCompletion 轉成 MKMapItem，拿到 coordinate
//     然後把地圖鏡頭飛過去
//
// 兩者合用才是完整的搜尋體驗。
//
// SWIFT 教學：為什麼不繼承 BaseViewModel？
//   @Observable macro 在繼承鏈中有已知問題：
//   父類的 _$observationRegistrar 不會自動追蹤子類屬性的變更。
//   解法：直接宣告 @Observable，把需要的屬性複製過來，捨棄繼承。
// ─────────────────────────────────────────────────────────────

import CoreLocation
import MapKit
import SwiftUI

// MARK: - 地圖樣式

enum MapStyleOption: String, CaseIterable, Identifiable {
    case standard   = "平面"
    case hybrid     = "衛星"
    case realistic  = "3D衛星"  // 純衛星 + 3D 地形

    var id: String { rawValue }

    var mapStyle: MapStyle {
        switch self {
        case .standard:   return .standard
        case .hybrid:     return .hybrid
        case .realistic:  return .imagery(elevation: .realistic)
        }
    }
}

// MARK: - MapViewModel

@MainActor
@Observable
final class MapViewModel {

    // MARK: - 地圖狀態

    var cameraPosition: MapCameraPosition = .region(MKCoordinateRegion(
        center: CLLocationCoordinate2D(latitude: 25.0478, longitude: 121.5170),
        span: MKCoordinateSpan(latitudeDelta: 0.08, longitudeDelta: 0.08)
    ))

    var selectedStyle: MapStyleOption = .standard

    // MARK: - 搜尋狀態

    var searchQuery = ""

    // MKLocalSearchCompleter 回傳的建議清單（打字時即時更新）
    var suggestions: [MKLocalSearchCompletion] = []

    // 是否顯示建議清單
    var showSuggestions = false

    // 搜尋中的 loading 狀態
    var isSearching = false

    // MARK: - 自訂圖釘

    private(set) var customPins: [CustomPin] = []
    var editingPin: CustomPin?
    var pendingPinCoordinate: CLLocationCoordinate2D?
    var isAddingPin = false

    // MARK: - BaseViewModel 的功能（複製過來，不繼承）

    var isLoading = false
    var error: Error?

    // MARK: - 私有

    private let completer = MKLocalSearchCompleter()
    private var completerDelegate: CompleterDelegate?
    private let locationService: LocationService
    private let pinsKey = "custom_pins_v1"

    // MARK: - Init

    init(locationService: LocationService = LocationService()) {
        self.locationService = locationService
        loadCustomPins()
        setupCompleter()
    }

    // MARK: - 設定自動完成

    private func setupCompleter() {
        completerDelegate = CompleterDelegate { [weak self] completions in
            guard let self else { return }
            print("📋 [Completer] 收到 \(completions.count) 個建議: \(completions.prefix(3).map(\.title))")
            self.suggestions = completions
            self.showSuggestions = !completions.isEmpty && !self.searchQuery.isEmpty
            print("👁️ [Completer] showSuggestions = \(self.showSuggestions)")
        }
        completer.delegate = completerDelegate
        completer.resultTypes = [.pointOfInterest, .address]
    }

    // MARK: - 啟動

    func onAppear() async {
        locationService.startUpdating()

        // 等 GPS，最多等 3 秒
        for _ in 0..<6 {
            try? await Task.sleep(for: .milliseconds(500))
            if locationService.userLocation != nil { break }
        }

        if let coord = locationService.userLocation {
            completer.region = MKCoordinateRegion(
                center: coord,
                span: MKCoordinateSpan(latitudeDelta: 1.0, longitudeDelta: 1.0)
            )
            cameraPosition = .region(MKCoordinateRegion(
                center: coord,
                span: MKCoordinateSpan(latitudeDelta: 0.05, longitudeDelta: 0.05)
            ))
        }
    }

    // MARK: - 打字時更新建議

    func onSearchQueryChanged() {
        let trimmed = searchQuery.trimmingCharacters(in: .whitespaces)
        print("🔍 [Search] 輸入: \"\(trimmed)\"")

        if trimmed.isEmpty {
            suggestions = []
            showSuggestions = false
            completer.cancel()
            return
        }

        completer.queryFragment = trimmed
    }

    // MARK: - 點選建議後執行完整搜尋

    func selectSuggestion(_ completion: MKLocalSearchCompletion) async {
        print("✅ [Search] 點選: \"\(completion.title) \(completion.subtitle)\"")
        searchQuery = completion.title
        showSuggestions = false
        suggestions = []
        isSearching = true
        defer { isSearching = false }

        let request = MKLocalSearch.Request(completion: completion)
        do {
            let response = try await MKLocalSearch(request: request).start()
            guard let item = response.mapItems.first else { return }
            let coord = item.placemark.coordinate
            print("📍 [Search] 飛到 \(coord.latitude), \(coord.longitude)")
            cameraPosition = .region(MKCoordinateRegion(
                center: coord,
                span: MKCoordinateSpan(latitudeDelta: 0.01, longitudeDelta: 0.01)
            ))
        } catch {
            print("搜尋失敗: \(error.localizedDescription)")
        }
    }

    // MARK: - 清除搜尋

    func dismissSearch() {
        searchQuery = ""
        suggestions = []
        showSuggestions = false
        completer.cancel()
    }

    // MARK: - 定位

    func centerOnUserLocation() {
        guard let coord = locationService.userLocation else {
            print("📍 [Location] 尚無 GPS 座標")
            return
        }
        print("📍 [Location] 飛到 \(coord.latitude), \(coord.longitude)")
        cameraPosition = .region(MKCoordinateRegion(
            center: coord,
            span: MKCoordinateSpan(latitudeDelta: 0.01, longitudeDelta: 0.01)
        ))
    }

    // MARK: - 地圖樣式

    func setStyle(_ style: MapStyleOption) {
        print("🗺️ [Style] selectedStyle = \(style.rawValue)")
        selectedStyle = style
    }

    // MARK: - 自訂圖釘

    func handleLongPress(at coordinate: CLLocationCoordinate2D) {
        pendingPinCoordinate = coordinate
        isAddingPin = true
    }

    func addPin(title: String, note: String) {
        guard let coord = pendingPinCoordinate else { return }
        customPins.append(CustomPin(coordinate: coord, title: title, note: note))
        saveCustomPins()
        isAddingPin = false
        pendingPinCoordinate = nil
    }

    func editPin(_ pin: CustomPin)    { editingPin = pin }

    func updatePin(_ updated: CustomPin) {
        guard let i = customPins.firstIndex(where: { $0.id == updated.id }) else { return }
        customPins[i] = updated
        saveCustomPins()
        editingPin = nil
    }

    func deletePin(_ pin: CustomPin) {
        customPins.removeAll { $0.id == pin.id }
        saveCustomPins()
        editingPin = nil
    }

    // MARK: - 持久化

    private func saveCustomPins() {
        guard let data = try? JSONEncoder().encode(customPins) else { return }
        UserDefaults.standard.set(data, forKey: pinsKey)
    }

    private func loadCustomPins() {
        guard let data = UserDefaults.standard.data(forKey: pinsKey),
              let pins = try? JSONDecoder().decode([CustomPin].self, from: data)
        else { return }
        customPins = pins
    }
}

// MARK: - CompleterDelegate
// SWIFT 教學：為什麼要獨立的 delegate 物件？
//
// MKLocalSearchCompleterDelegate 是 NSObject-based 的 ObjC protocol。
// @MainActor class 不能直接繼承 NSObject 並同時當 delegate，
// 因為 Swift 6 strict concurrency 會有衝突。
//
// 解法：建一個獨立的 NSObject subclass 當 delegate，
// 用 closure 把結果傳回 ViewModel。

final class CompleterDelegate: NSObject, MKLocalSearchCompleterDelegate {

    private let onUpdate: ([MKLocalSearchCompletion]) -> Void

    init(onUpdate: @escaping ([MKLocalSearchCompletion]) -> Void) {
        self.onUpdate = onUpdate
    }

    func completerDidUpdateResults(_ completer: MKLocalSearchCompleter) {
        onUpdate(completer.results)
    }

    func completer(_ completer: MKLocalSearchCompleter, didFailWithError error: Error) {
        onUpdate([])
    }
}
