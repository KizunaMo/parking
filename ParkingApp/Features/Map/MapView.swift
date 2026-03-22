// MapView.swift
// ─────────────────────────────────────────────────────────────
// 畫面結構（ZStack 由下到上）：
//
//   Layer 1 — 地圖（全螢幕）
//   Layer 2 — 上方搜尋列 + 結果下拉
//   Layer 3 — 右側中間按鈕欄（樣式切換）
//
// 右側 MapKit 內建按鈕（Apple 自動排列）：
//   定位箭頭 / 指南針 / 比例尺
// ─────────────────────────────────────────────────────────────

import MapKit
import SwiftUI
import UIKit

// MARK: - MapView（主畫面）

struct MapView: View {

    @State private var viewModel = MapViewModel()

    var body: some View {
        ZStack(alignment: .top) {

            // ── Layer 1：地圖 ─────────────────────────────────
            MapLayer(viewModel: viewModel)
                .ignoresSafeArea()

            // ── Layer 2：搜尋列 ───────────────────────────────
            VStack(spacing: 4) {
                SearchBar(viewModel: viewModel)
                    .padding(.horizontal, 16)
                    .padding(.top, 8)

                if viewModel.showSuggestions {
                    SearchDropdown(viewModel: viewModel)
                        .padding(.horizontal, 16)
                }
                Spacer()
            }

            // ── Layer 3：右側中間按鈕欄 ───────────────────────
            HStack {
                Spacer()
                VStack(spacing: 12) {
                    Spacer()
                    // 定位按鈕：飛到目前 GPS 位置
                    LocationButton(viewModel: viewModel)
                    // 地圖樣式切換
                    StylePickerButton(viewModel: viewModel)
                    Spacer()
                }
                .padding(.trailing, 12)
            }
        }
        .task { await viewModel.onAppear() }
        .animation(.easeInOut(duration: 0.2), value: viewModel.showSuggestions)

        .sheet(isPresented: $viewModel.isAddingPin) {
            AddPinSheet { title, note in
                viewModel.addPin(title: title, note: note)
            } onCancel: {
                viewModel.isAddingPin = false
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
        .navigationBarTitleDisplayMode(.inline)
        .navigationTitle("地圖")
    }
}

// MARK: - MapLayer（地圖本體）

struct MapLayer: View {

    @Bindable var viewModel: MapViewModel
    @State private var pressLocation: CGPoint = .zero

    var body: some View {
        MapReader { proxy in
            Map(position: $viewModel.cameraPosition, interactionModes: .all) {
                UserAnnotation()

                ForEach(viewModel.customPins) { pin in
                    Annotation(pin.title, coordinate: pin.coordinate, anchor: .bottom) {
                        CustomPinView(pin: pin)
                            .onTapGesture { viewModel.editPin(pin) }
                    }
                }
            }
            .mapStyle(viewModel.selectedStyle.mapStyle)
            .mapControls {
                MapUserLocationButton() // 定位箭頭
                MapCompass()            // 指南針（旋轉後出現）
                MapScaleView()          // 比例尺
            }
            .onContinuousHover { phase in
                if case .active(let pt) = phase { pressLocation = pt }
            }
            .onLongPressGesture(minimumDuration: 0.6) {
                guard let coord = proxy.convert(pressLocation, from: .local) else { return }
                UIImpactFeedbackGenerator(style: .medium).impactOccurred()
                viewModel.handleLongPress(at: coord)
            }
        }
    }
}

// MARK: - SearchBar（搜尋列）

struct SearchBar: View {

    @Bindable var viewModel: MapViewModel
    @FocusState private var focused: Bool

    var body: some View {
        HStack(spacing: 8) {
            TextField("搜尋地址或地點...", text: $viewModel.searchQuery)
                .focused($focused)
                .autocorrectionDisabled()
                .onChange(of: viewModel.searchQuery) { _, _ in
                    viewModel.onSearchQueryChanged()
                }
                .onSubmit { focused = false }

            if viewModel.isSearching {
                ProgressView().scaleEffect(0.8)
            } else if !viewModel.searchQuery.isEmpty {
                // 清除按鈕
                Button {
                    viewModel.dismissSearch()
                    focused = false
                } label: {
                    Image(systemName: "xmark.circle.fill")
                        .foregroundStyle(Color.secondary)
                }
            }

            // 搜尋按鈕：點了收鍵盤，自動完成已經在打字時觸發了
            Button {
                focused = false
                print("🔎 [Search] 按下搜尋按鈕，query=\(viewModel.searchQuery)")
            } label: {
                Image(systemName: "magnifyingglass")
                    .foregroundStyle(Color.white)
                    .frame(width: 32, height: 32)
                    .background(Color.blue, in: RoundedRectangle(cornerRadius: 8))
            }
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 8)
        .background(.regularMaterial, in: RoundedRectangle(cornerRadius: 12))
        .shadow(color: .black.opacity(0.12), radius: 4, y: 2)
    }
}

// MARK: - SearchDropdown（搜尋結果下拉）

struct SearchDropdown: View {

    @Bindable var viewModel: MapViewModel

    var body: some View {
        VStack(spacing: 0) {
            // MKLocalSearchCompletion 不是 Identifiable，用 indices 來 ForEach
            ForEach(viewModel.suggestions.indices, id: \.self) { i in
                let suggestion = viewModel.suggestions[i]
                Button {
                    Task { await viewModel.selectSuggestion(suggestion) }
                } label: {
                    HStack(spacing: 10) {
                        Image(systemName: "mappin.circle.fill")
                            .foregroundStyle(Color.red)
                            .font(.title3)
                        VStack(alignment: .leading, spacing: 2) {
                            // title = 地名主體（例如「信義區」）
                            Text(suggestion.title)
                                .font(.subheadline.bold())
                                .foregroundStyle(Color.primary)
                                .lineLimit(1)
                            // subtitle = 補充說明（例如「台北市」）
                            if !suggestion.subtitle.isEmpty {
                                Text(suggestion.subtitle)
                                    .font(.caption)
                                    .foregroundStyle(Color.secondary)
                                    .lineLimit(1)
                            }
                        }
                        Spacer()
                    }
                    .padding(.horizontal, 12)
                    .padding(.vertical, 9)
                }
                .buttonStyle(.plain)

                if i < viewModel.suggestions.count - 1 {
                    Divider().padding(.leading, 48)
                }
            }
        }
        .background(.regularMaterial, in: RoundedRectangle(cornerRadius: 12))
        .shadow(color: .black.opacity(0.12), radius: 4, y: 2)
    }
}

// MARK: - LocationButton（定位到 GPS 位置）

struct LocationButton: View {

    @Bindable var viewModel: MapViewModel

    var body: some View {
        Button {
            print("📍 [Location] 按下定位按鈕")
            viewModel.centerOnUserLocation()
        } label: {
            Image(systemName: "location.fill")
                .font(.system(size: 20))
                .foregroundStyle(Color.blue)
                .frame(width: 50, height: 50)
                .background(.regularMaterial, in: RoundedRectangle(cornerRadius: 12))
                .shadow(color: .black.opacity(0.2), radius: 4, y: 2)
        }
    }
}

// MARK: - StylePickerButton（地圖樣式 — 右側居中）

struct StylePickerButton: View {

    @Bindable var viewModel: MapViewModel

    private var icon: String {
        switch viewModel.selectedStyle {
        case .standard:   return "map"
        case .hybrid:     return "globe.asia.australia.fill"
        case .realistic:  return "mountain.2.fill"
        }
    }

    var body: some View {
        // Menu 直接展開選項，比 confirmationDialog 更可靠
        Menu {
            Button("🗺️ 平面（道路地圖）")    { viewModel.setStyle(.standard) }
            Button("🛰️ 衛星 + 道路名稱")    { viewModel.setStyle(.hybrid) }
            Button("🏔️ 3D 衛星地形")        { viewModel.setStyle(.realistic) }
        } label: {
            VStack(spacing: 3) {
                Image(systemName: icon)
                    .font(.system(size: 20))
                Text(viewModel.selectedStyle.rawValue)
                    .font(.system(size: 9, weight: .semibold))
            }
            .foregroundStyle(Color.blue)
            .frame(width: 50, height: 50)
            .background(.regularMaterial, in: RoundedRectangle(cornerRadius: 12))
            .shadow(color: .black.opacity(0.2), radius: 4, y: 2)
        }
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
            .foregroundStyle(Color.white)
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
