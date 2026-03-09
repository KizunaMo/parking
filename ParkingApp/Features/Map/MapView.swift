// MapView.swift
// ─────────────────────────────────────────────────────────────
// 畫面結構（ZStack 圖層由下到上）：
//
//   Layer 1 (最底層) — ParkingMapLayer
//     └── 地圖本體、圖釘、使用者藍點
//
//   Layer 2 — 左側垂直按鈕欄（MapSideControls）
//     └── 定位、地圖樣式切換、3D切換
//
//   Layer 3 — 上方搜尋列（SearchBarView + SearchResultsList）
//
//   Layer 4 (最上層) — Loading / Error 覆蓋層
//
// SWIFT 教學：ZStack
//   ZStack 裡的 View 按順序堆疊，
//   後面的 View 在前面的 View「上面」。
//   就像 Photoshop 的圖層，越後面寫的越在最上層。
// ─────────────────────────────────────────────────────────────

import MapKit
import SwiftUI
import UIKit

// MARK: - MapView（主畫面）

struct MapView: View {

    @State private var viewModel = MapViewModel()

    var body: some View {
        ZStack {

            // ═══ Layer 1：地圖本體 ════════════════════════════
            ParkingMapLayer(viewModel: viewModel)
                .ignoresSafeArea()

            // ═══ Layer 2：左側控制按鈕欄 ══════════════════════
            // SWIFT 教學：HStack + Spacer() 讓內容靠左對齊。
            // 不用寫座標，用 HStack/VStack + Spacer 就能排版。
            HStack {
                MapSideControls(viewModel: viewModel)
                    .padding(.leading, 12)
                Spacer()
            }

            // ═══ Layer 3：上方搜尋列 ══════════════════════════
            VStack(spacing: 0) {
                MapSearchBar(viewModel: viewModel)
                    .padding(.horizontal, 16)
                    .padding(.top, 8)

                // 搜尋結果清單（有結果時才顯示）
                if viewModel.showSearchResults {
                    MapSearchResultsList(viewModel: viewModel)
                        .padding(.horizontal, 16)
                        .padding(.top, 4)
                }

                Spacer()
            }
        }

        // ── 生命週期 ──────────────────────────────────────────
        .task { await viewModel.onAppear() }

        // ── Sheets ────────────────────────────────────────────
        .sheet(item: $viewModel.selectedSpot) { spot in
            ParkingDetailView(spot: spot)
                .presentationDetents([.medium, .large])
                .presentationDragIndicator(.visible)
        }
        .sheet(isPresented: $viewModel.isAddingPin) {
            AddPinSheet { title, note in
                viewModel.addPin(title: title, note: note)
            } onCancel: {
                viewModel.isAddingPin = false
                viewModel.pendingPinCoordinate = nil
            }
            .presentationDetents([.medium])
        }
        .sheet(item: $viewModel.editingPin) { pin in
            EditPinSheet(pin: pin) { updated in
                viewModel.updatePin(updated)
            } onDelete: {
                viewModel.deletePin(pin)
            }
            .presentationDetents([.medium])
        }

        // ── Loading / Error 覆蓋層 ────────────────────────────
        .overlay {
            if viewModel.isLoading { LoadingOverlay() }
        }
        .overlay(alignment: .top) {
            if let error = viewModel.error {
                ErrorBanner(message: error.localizedDescription)
                    .padding(.top, 100)
                    .transition(.move(edge: .top).combined(with: .opacity))
            }
        }
        .animation(.easeInOut, value: viewModel.error != nil)
        .animation(.easeInOut, value: viewModel.showSearchResults)

        .navigationTitle("地圖")
        .navigationBarTitleDisplayMode(.inline)
    }
}

// MARK: - ParkingMapLayer（地圖本體）

/// 只負責地圖的顯示邏輯：
///   - 地圖本體 + 樣式
///   - 所有圖釘 (停車場 + 自訂)
///   - 長按新增圖釘
///   - 內建 MapKit 控制元件

struct ParkingMapLayer: View {

    @Bindable var viewModel: MapViewModel

    // 追蹤手指位置（長按時用來轉換成地圖座標）
    @State private var pressLocation: CGPoint = .zero

    var body: some View {
        // SWIFT 教學：MapReader
        // MapReader 提供一個 proxy 物件。
        // proxy.convert(screenPoint, from: .local)
        // 可以把畫面上的像素座標（CGPoint）
        // 轉換成真實的 GPS 座標（CLLocationCoordinate2D）。
        // 這是長按新增圖釘功能的關鍵。
        MapReader { proxy in
            Map(position: $viewModel.cameraPosition) {

                // 使用者的藍色定位點（Apple 內建）
                UserAnnotation()

                // 停車場圖釘
                ForEach(viewModel.spots) { spot in
                    Annotation(spot.name, coordinate: spot.coordinate, anchor: .bottom) {
                        ParkingPin(
                            status: spot.availabilityStatus,
                            isSelected: viewModel.selectedSpot?.id == spot.id
                        )
                        .onTapGesture { viewModel.selectSpot(spot) }
                    }
                }

                // 自訂圖釘
                ForEach(viewModel.customPins) { pin in
                    Annotation(pin.title, coordinate: pin.coordinate, anchor: .bottom) {
                        CustomPinView(pin: pin)
                            .onTapGesture { viewModel.editPin(pin) }
                    }
                }
            }

            // 地圖樣式（平面 / 衛星 / 3D）
            // SWIFT 教學：switch expression
            // 根據 selectedStyle 選擇對應的 MapStyle。
            .mapStyle(viewModel.selectedStyle.mapStyle)

            // ── 內建 MapKit 控制元件 ──────────────────────────
            // SWIFT 教學：.mapControls{}
            // 這些是 MapKit 原生的 UI 元件。
            // 直接放在 .mapControls{} 裡，MapKit 會自動把它們
            // 放在正確位置，而且不會干擾地圖的手勢（縮放、平移）。
            //
            // MapUserLocationButton：右側的箭頭按鈕，點一下飛到你的位置
            // MapPitchToggle：切換 2D ↔ 3D 傾斜視角
            // MapCompass：地圖旋轉後顯示的指南針
            // MapScaleView：距離比例尺
            .mapControls {
                MapUserLocationButton()
                MapPitchToggle()
                MapCompass()
                MapScaleView()
            }

            // ── 長按新增圖釘 ──────────────────────────────────
            // 用兩個 modifier 組合：
            // .onContinuousHover → 持續更新手指位置到 pressLocation
            // .onLongPressGesture → 長按 0.7 秒後觸發，讀取 pressLocation
            //
            // 不用 .gesture() 的原因：
            // .gesture() 會攔截地圖的縮放和平移手勢，讓地圖不能動。
            // .onLongPressGesture 不會攔截，兩者可以共存。
            .onContinuousHover { phase in
                if case .active(let pt) = phase { pressLocation = pt }
            }
            .onLongPressGesture(minimumDuration: 0.7) {
                guard let coord = proxy.convert(pressLocation, from: .local) else { return }
                let generator = UIImpactFeedbackGenerator(style: .medium)
                generator.impactOccurred()
                viewModel.handleLongPress(at: coord)
            }
        }
    }
}

// MARK: - MapSideControls（左側按鈕欄）

/// 左側垂直排列的自訂控制按鈕。
///
/// SWIFT 教學：為什麼放左側？
/// MapKit 的 .mapControls{} 只能放在右側（Apple 固定的）。
/// 我們自己的按鈕用 ZStack + HStack + Spacer 疊在左側。
/// 這是畫面堆疊（ZStack）的實際應用。

struct MapSideControls: View {

    let viewModel: MapViewModel

    // 控制地圖樣式選單是否展開
    @State private var showStylePicker = false

    var body: some View {
        VStack(spacing: 10) {
            Spacer() // 把按鈕推到畫面中間偏下

            // ── 定位按鈕 ──────────────────────────────────────
            // SWIFT 教學：這個按鈕呼叫 ViewModel 的 centerOnUser()。
            // View 不做任何邏輯判斷，直接交給 ViewModel 處理。
            SideButton(icon: "location.fill", color: .blue) {
                viewModel.centerOnUser()
            }
            .accessibilityLabel("定位到我的位置")

            // ── 地圖樣式切換 ───────────────────────────────────
            // 長按或點擊後展開選單
            SideButton(icon: viewModel.selectedStyle.icon, color: .blue) {
                showStylePicker.toggle()
            }
            .accessibilityLabel("切換地圖樣式")
            // SWIFT 教學：.confirmationDialog 是 iOS 原生的選單彈窗
            .confirmationDialog("地圖樣式", isPresented: $showStylePicker) {
                ForEach(MapStyleOption.allCases) { style in
                    Button(style.rawValue) {
                        viewModel.setStyle(style)
                    }
                }
                Button("取消", role: .cancel) {}
            }

            Spacer()
                .frame(height: 80) // 留出 tab bar 的空間
        }
    }
}

/// 左側欄位的單一圓形按鈕。
/// SWIFT 教學：把重複的 UI 抽成一個 struct，
/// 之後要加新按鈕只需要一行 SideButton(...)。
struct SideButton: View {
    let icon: String
    let color: Color
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            Image(systemName: icon)
                .font(.system(size: 18, weight: .semibold))
                .foregroundStyle(color)
                .frame(width: 44, height: 44)
                .background(.regularMaterial, in: Circle())
                .shadow(color: .black.opacity(0.2), radius: 4, y: 2)
        }
    }
}

// MARK: - MapSearchBar（搜尋列）

/// 上方浮動的搜尋輸入欄。
/// 輸入任意地址或地點名稱，按下 Return 或搜尋按鈕即可。
struct MapSearchBar: View {

    @Bindable var viewModel: MapViewModel
    @FocusState private var isFocused: Bool

    var body: some View {
        HStack(spacing: 8) {
            Image(systemName: "magnifyingglass")
                .foregroundStyle(.secondary)

            // SWIFT 教學：TextField + .focused()
            // @FocusState 控制鍵盤焦點。
            // 當 isFocused = true，鍵盤自動彈出。
            // 按下 Return 鍵時觸發 onSubmit。
            TextField("搜尋地址、地點名稱...", text: $viewModel.searchQuery)
                .textFieldStyle(.plain)
                .autocorrectionDisabled()
                .focused($isFocused)
                .onSubmit {
                    isFocused = false
                    Task { await viewModel.searchAddress() }
                }

            // 搜尋中顯示 spinner
            if viewModel.isSearching {
                ProgressView()
                    .scaleEffect(0.8)
            }

            // 有文字時顯示清除按鈕
            if !viewModel.searchQuery.isEmpty {
                Button {
                    viewModel.searchQuery = ""
                    viewModel.searchResults = []
                    viewModel.showSearchResults = false
                } label: {
                    Image(systemName: "xmark.circle.fill")
                        .foregroundStyle(.secondary)
                }
            }
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 10)
        .background(.regularMaterial, in: RoundedRectangle(cornerRadius: 12))
        .shadow(color: .black.opacity(0.12), radius: 5, y: 2)
    }
}

// MARK: - MapSearchResultsList（地圖搜尋結果清單）

/// 搜尋完成後出現在搜尋列下方的結果清單。
/// 點選任一結果，地圖立刻飛到那個位置。
/// 命名為 MapSearchResultsList 以區別 SearchView 裡的 SearchResultsList。
struct MapSearchResultsList: View {

    @Bindable var viewModel: MapViewModel

    var body: some View {
        // SWIFT 教學：ScrollView + LazyVStack
        // ScrollView 讓內容可以滾動。
        // LazyVStack 只在 View 滾動到畫面上時才建立，省記憶體。
        ScrollView {
            LazyVStack(spacing: 0) {
                ForEach(viewModel.searchResults) { result in
                    Button {
                        viewModel.selectSearchResult(result)
                    } label: {
                        HStack(spacing: 12) {
                            Image(systemName: "mappin.circle.fill")
                                .font(.title2)
                                .foregroundStyle(.red)

                            VStack(alignment: .leading, spacing: 2) {
                                Text(result.name)
                                    .font(.subheadline.bold())
                                    .foregroundStyle(.primary)
                                    .lineLimit(1)
                                Text(result.address)
                                    .font(.caption)
                                    .foregroundStyle(.secondary)
                                    .lineLimit(1)
                            }
                            Spacer()
                        }
                        .padding(.horizontal, 12)
                        .padding(.vertical, 10)
                    }
                    .buttonStyle(.plain)

                    Divider()
                        .padding(.leading, 52)
                }
            }
        }
        .frame(maxHeight: 280)
        .background(.regularMaterial, in: RoundedRectangle(cornerRadius: 12))
        .shadow(color: .black.opacity(0.12), radius: 5, y: 2)
    }
}

// MARK: - LoadingOverlay

struct LoadingOverlay: View {
    var body: some View {
        ZStack {
            Color.black.opacity(0.15).ignoresSafeArea()
            ProgressView("載入中...")
                .padding(20)
                .background(.regularMaterial, in: RoundedRectangle(cornerRadius: 14))
        }
    }
}

// MARK: - ErrorBanner

struct ErrorBanner: View {
    let message: String
    var body: some View {
        Text(message)
            .font(.subheadline)
            .foregroundStyle(.white)
            .padding(.horizontal, 16)
            .padding(.vertical, 10)
            .background(Color.red, in: RoundedRectangle(cornerRadius: 10))
            .padding(.horizontal, 16)
    }
}

// MARK: - Preview

#Preview {
    NavigationStack { MapView() }
}
