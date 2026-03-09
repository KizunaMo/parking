// MapViewModel.swift
// ─────────────────────────────────────────────────────────────
// 這個 ViewModel 負責地圖畫面的所有邏輯：
//   - 地圖鏡頭位置
//   - 定位使用者
//   - 地址搜尋（用 MKLocalSearch — Apple Maps 的搜尋引擎）
//   - 自訂圖釘（長按地圖新增）
//   - 地圖樣式切換（平面 / 衛星 / 3D）
//
// SWIFT 教學：ViewModel 的規則
//   ✅ 可以有 state（@Observable 屬性）
//   ✅ 可以呼叫 Service 取得資料
//   ✅ 可以做計算和邏輯
//   ❌ 不能有 SwiftUI View 的程式碼
//   ❌ 不能直接操作 UI
// ─────────────────────────────────────────────────────────────

import AMOKit
import CoreLocation
import MapKit
import SwiftUI

// MARK: - Map Style Option
// SWIFT 教學：用 enum 來表示有限的選項。
// 這比用 String 更安全 — 不可能打錯字。

enum MapStyleOption: String, CaseIterable, Identifiable {
    case standard   = "Standard"
    case hybrid     = "Hybrid"      // 衛星 + 道路名稱
    case imagery    = "Satellite"   // 純衛星

    var id: String { rawValue }

    // 對應到 MapKit 的 MapStyle
    var mapStyle: MapStyle {
        switch self {
        case .standard: return .standard
        case .hybrid:   return .hybrid
        case .imagery:  return .imagery(elevation: .realistic) // 真實3D地形
        }
    }

    // SF Symbol 圖示
    var icon: String {
        switch self {
        case .standard: return "map"
        case .hybrid:   return "map.fill"
        case .imagery:  return "globe.asia.australia.fill"
        }
    }
}

// MARK: - Search Result
// 搜尋結果的資料模型。
// 把 MKMapItem 包裝成自己的型別，讓 View 不需要知道 MapKit 的細節。

struct SearchResult: Identifiable {
    let id = UUID()
    let name: String
    let address: String
    let coordinate: CLLocationCoordinate2D
    let mapItem: MKMapItem  // 保留原始資料，用來開啟 Apple Maps 導航
}

// MARK: - MapViewModel

@MainActor
final class MapViewModel: BaseViewModel {

    // MARK: - 地圖狀態

    // MapCameraPosition 控制地圖鏡頭看哪裡
    // .userLocation(followsHeading: false, fallback: ..) 表示跟隨使用者位置
    var cameraPosition: MapCameraPosition = .region(MKCoordinateRegion(
        center: CLLocationCoordinate2D(latitude: 25.0478, longitude: 121.5170), // 台北車站
        span:   MKCoordinateSpan(latitudeDelta: 0.05, longitudeDelta: 0.05)
    ))

    // 地圖樣式（平面 / 衛星 / 3D）
    var selectedStyle: MapStyleOption = .standard

    // 是否顯示 3D 建築物（pitch > 0）
    // 透過 MapPitchToggle 按鈕控制
    var is3DEnabled = false

    // MARK: - 定位狀態

    var locationAuthStatus: CLAuthorizationStatus = .notDetermined

    // MARK: - 搜尋狀態

    var searchQuery = ""
    var searchResults: [SearchResult] = []
    var isSearching = false
    var showSearchResults = false

    // MARK: - 自訂圖釘

    private(set) var customPins: [CustomPin] = []
    var editingPin: CustomPin?
    var pendingPinCoordinate: CLLocationCoordinate2D?
    var isAddingPin = false

    // MARK: - 停車場（之後會擴充）

    private(set) var spots: [ParkingSpot] = []
    var selectedSpot: ParkingSpot?

    // MARK: - 私有

    private var hasCenteredOnUser = false
    private let pinsKey = "custom_pins_v1"
    private let parkingService: ParkingServiceProtocol
    private let locationService: LocationService

    // MARK: - Init

    init(
        parkingService: ParkingServiceProtocol = ParkingService(),
        locationService: LocationService = LocationService()
    ) {
        self.parkingService = parkingService
        self.locationService = locationService
        super.init()
        loadCustomPins()
    }

    // MARK: - 啟動

    func onAppear() async {
        locationService.startUpdating()
        locationAuthStatus = locationService.authorizationStatus

        // 等 GPS 拿到位置後，自動移動地圖
        try? await Task.sleep(for: .seconds(1))
        autoCenterOnUserIfNeeded()

        // 載入附近停車場
        await loadNearbySpots()
    }

    // MARK: - 定位功能

    /// 將地圖鏡頭移到使用者目前的 GPS 位置。
    /// 按下左側「定位」按鈕時呼叫。
    func centerOnUser() {
        // Make sure location updates are running
        locationService.startUpdating()

        guard let coord = locationService.userLocation else {
            // No fix yet — updates are now running, the map will
            // center automatically when autoCenterOnUserIfNeeded()
            // is called from the next location update.
            return
        }
        cameraPosition = .region(MKCoordinateRegion(
            center: coord,
            span: MKCoordinateSpan(latitudeDelta: 0.01, longitudeDelta: 0.01)
        ))
    }

    /// 第一次拿到 GPS 位置時自動移動，之後不再自動移動。
    func autoCenterOnUserIfNeeded() {
        guard !hasCenteredOnUser,
              let coord = locationService.userLocation else { return }
        hasCenteredOnUser = true
        cameraPosition = .region(MKCoordinateRegion(
            center: coord,
            span: MKCoordinateSpan(latitudeDelta: 0.02, longitudeDelta: 0.02)
        ))
    }

    var userLocation: CLLocationCoordinate2D? {
        locationService.userLocation
    }

    // MARK: - 地圖樣式

    func setStyle(_ style: MapStyleOption) {
        selectedStyle = style
    }

    // MARK: - 地址搜尋

    /// 用 MKLocalSearch 搜尋任意地址或地點名稱。
    /// 這就是 Apple Maps app 內部用的同一套搜尋引擎，完全免費。
    ///
    /// SWIFT 教學：async/await
    ///   async  = 這個函式會花時間（不會立刻回傳）
    ///   await  = 「在這裡等，但不要卡住畫面」
    ///   throws = 失敗時會丟出錯誤
    func searchAddress() async {
        let trimmed = searchQuery.trimmingCharacters(in: .whitespaces)
        guard !trimmed.isEmpty else {
            searchResults = []
            showSearchResults = false
            return
        }

        isSearching = true
        defer { isSearching = false }  // SWIFT 教學：defer 保證這行最後一定會執行

        let request = MKLocalSearch.Request()
        request.naturalLanguageQuery = trimmed

        // 把搜尋範圍偏向目前地圖可見區域
        // 這讓「信義區」這種搜尋詞優先顯示台北的結果
        if let userCoord = locationService.userLocation {
            request.region = MKCoordinateRegion(
                center: userCoord,
                span: MKCoordinateSpan(latitudeDelta: 0.5, longitudeDelta: 0.5)
            )
        }

        do {
            let response = try await MKLocalSearch(request: request).start()
            searchResults = response.mapItems.map { item in
                SearchResult(
                    name: item.name ?? trimmed,
                    address: item.placemark.title ?? "",
                    coordinate: item.placemark.coordinate,
                    mapItem: item
                )
            }
            showSearchResults = true
        } catch {
            searchResults = []
            showSearchResults = false
        }
    }

    /// 使用者點選搜尋結果後，飛到那個位置。
    func selectSearchResult(_ result: SearchResult) {
        cameraPosition = .region(MKCoordinateRegion(
            center: result.coordinate,
            span: MKCoordinateSpan(latitudeDelta: 0.01, longitudeDelta: 0.01)
        ))
        searchQuery = result.name
        showSearchResults = false
        searchResults = []
    }

    // MARK: - 停車場

    func selectSpot(_ spot: ParkingSpot) {
        selectedSpot = spot
    }

    func loadNearbySpots() async {
        await perform {
            let coord = self.locationService.userLocation
                ?? CLLocationCoordinate2D(latitude: 25.0478, longitude: 121.5170)
            self.spots = try await self.parkingService.fetchNearbySpots(
                coordinate: coord,
                radiusMeters: 5000
            )
        }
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

    func editPin(_ pin: CustomPin) { editingPin = pin }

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
