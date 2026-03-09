import AMOKit
import CoreLocation
import MapKit
import SwiftUI

// MARK: - 地圖樣式選項

enum MapStyleOption: String, CaseIterable, Identifiable {
    case standard  = "平面"
    case hybrid    = "衛星+道路"
    case realistic = "3D 地形"

    var id: String { rawValue }

    var mapStyle: MapStyle {
        switch self {
        case .standard:  return .standard
        case .hybrid:    return .hybrid
        case .realistic: return .imagery(elevation: .realistic)
        }
    }
}

// MARK: - 搜尋結果

struct MapSearchResult: Identifiable {
    let id = UUID()
    let name: String
    let address: String
    let coordinate: CLLocationCoordinate2D
}

// MARK: - MapViewModel

@MainActor
final class MapViewModel: BaseViewModel {

    // MARK: - 地圖狀態

    // .userLocation 讓地圖一開啟就跟隨 GPS，不再預設舊金山
    // 預設顯示台北市中心
    // 模擬器沒有真實 GPS，需在 Xcode → Features → Location → Custom Location
    // 輸入你的座標（例如文山區：24.9986, 121.5698）才能測試定位功能
    var cameraPosition: MapCameraPosition = .region(MKCoordinateRegion(
        center: CLLocationCoordinate2D(latitude: 25.0478, longitude: 121.5170),
        span: MKCoordinateSpan(latitudeDelta: 0.08, longitudeDelta: 0.08)
    ))

    var selectedStyle: MapStyleOption = .standard

    // MARK: - 搜尋

    var searchQuery = ""
    var searchResults: [MapSearchResult] = []
    var isSearching = false
    var showSearchResults = false

    // MARK: - 自訂圖釘

    private(set) var customPins: [CustomPin] = []
    var editingPin: CustomPin?
    var pendingPinCoordinate: CLLocationCoordinate2D?
    var isAddingPin = false

    // MARK: - 依賴

    private let locationService: LocationService
    private let pinsKey = "custom_pins_v1"

    init(locationService: LocationService = LocationService()) {
        self.locationService = locationService
        super.init()
        loadCustomPins()
    }

    // MARK: - 啟動

    func onAppear() async {
        // 確保定位更新已啟動（權限在 LocationService.init 就已請求）
        locationService.startUpdating()

        // 等最多 3 秒讓 GPS 拿到第一個定位
        // 拿到後 .userLocation fallback 就會自動更新
        for _ in 0..<6 {
            try? await Task.sleep(for: .milliseconds(500))
            if locationService.userLocation != nil { break }
        }
    }

    // MARK: - 地圖樣式

    func setStyle(_ style: MapStyleOption) {
        selectedStyle = style
    }

    // MARK: - 搜尋地址（MKLocalSearch）

    func searchAddress() async {
        let trimmed = searchQuery.trimmingCharacters(in: .whitespaces)
        guard !trimmed.isEmpty else {
            searchResults = []
            showSearchResults = false
            return
        }

        isSearching = true
        defer { isSearching = false }

        let request = MKLocalSearch.Request()
        request.naturalLanguageQuery = trimmed

        // 用目前 GPS 位置來偏向搜尋結果
        if let coord = locationService.userLocation {
            request.region = MKCoordinateRegion(
                center: coord,
                span: MKCoordinateSpan(latitudeDelta: 1.0, longitudeDelta: 1.0)
            )
        }

        do {
            let response = try await MKLocalSearch(request: request).start()
            searchResults = response.mapItems.compactMap { item -> MapSearchResult? in
                guard let name = item.name else { return nil }
                let coord = item.placemark.coordinate
                guard coord.latitude != 0 else { return nil }
                return MapSearchResult(
                    name: name,
                    address: item.placemark.title ?? "",
                    coordinate: coord
                )
            }
            showSearchResults = !searchResults.isEmpty
            if searchResults.isEmpty {
                // 搜尋到結果但全部被過濾掉，或真的沒有結果
                // 加一個「找不到」的佔位結果讓使用者知道
                searchResults = [MapSearchResult(
                    name: "找不到「\(trimmed)」的結果",
                    address: "請嘗試其他關鍵字",
                    coordinate: CLLocationCoordinate2D()
                )]
                showSearchResults = true
            }
        } catch {
            print("MKLocalSearch error: \(error)")
            searchResults = [MapSearchResult(
                name: "搜尋失敗",
                address: error.localizedDescription,
                coordinate: CLLocationCoordinate2D()
            )]
            showSearchResults = true
        }
    }

    func selectResult(_ result: MapSearchResult) {
        // 忽略佔位的「找不到」結果（座標是 0,0）
        guard result.coordinate.latitude != 0 else {
            dismissSearch()
            return
        }
        cameraPosition = .region(MKCoordinateRegion(
            center: result.coordinate,
            span: MKCoordinateSpan(latitudeDelta: 0.01, longitudeDelta: 0.01)
        ))
        searchQuery = result.name
        showSearchResults = false
        searchResults = []
    }

    func dismissSearch() {
        searchQuery = ""
        searchResults = []
        showSearchResults = false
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
