// MapView.swift
// ─────────────────────────────────────────────────────────────
// 畫面只有三層（由下到上）：
//
//   Layer 1 — 地圖（可縮放、旋轉、切換3D）
//   Layer 2 — 上方搜尋列 + 搜尋結果下拉
//   Layer 3 — 右下角地圖樣式按鈕
//
// MapKit 內建控制（自動放在右側）：
//   - 箭頭按鈕：定位到我的位置
//   - 2D/3D 切換按鈕
//   - 指南針（旋轉地圖後才出現）
//   - 距離比例尺
// ─────────────────────────────────────────────────────────────

import MapKit
import SwiftUI
import UIKit

// MARK: - MapView

struct MapView: View {

    @State private var viewModel = MapViewModel()

    var body: some View {
        ZStack(alignment: .top) {

            // ── 地圖本體（最底層）──────────────────────────────
            MapLayer(viewModel: viewModel)
                .ignoresSafeArea()

            // ── 上方搜尋列 ─────────────────────────────────────
            VStack(spacing: 4) {
                SearchBar(viewModel: viewModel)
                    .padding(.horizontal, 16)
                    .padding(.top, 8)

                if viewModel.showSearchResults {
                    SearchDropdown(viewModel: viewModel)
                        .padding(.horizontal, 16)
                }

                Spacer()
            }

            // ── 右下角：地圖樣式選擇 ───────────────────────────
            VStack {
                Spacer()
                HStack {
                    Spacer()
                    StylePickerButton(viewModel: viewModel)
                        .padding(.trailing, 16)
                        .padding(.bottom, 32)
                }
            }
        }
        .task { await viewModel.onAppear() }
        .animation(.easeInOut(duration: 0.2), value: viewModel.showSearchResults)

        // 長按新增圖釘的表單
        .sheet(isPresented: $viewModel.isAddingPin) {
            AddPinSheet { title, note in
                viewModel.addPin(title: title, note: note)
            } onCancel: {
                viewModel.isAddingPin = false
            }
            .presentationDetents([.medium])
        }

        // 點擊已有圖釘的編輯表單
        .sheet(item: $viewModel.editingPin) { pin in
            EditPinSheet(pin: pin) { updated in
                viewModel.updatePin(updated)
            } onDelete: {
                viewModel.deletePin(pin)
            }
            .presentationDetents([.medium])
        }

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
            Map(position: $viewModel.cameraPosition) {

                // 使用者目前位置（藍點）
                UserAnnotation()

                // 自訂圖釘
                ForEach(viewModel.customPins) { pin in
                    Annotation(pin.title, coordinate: pin.coordinate, anchor: .bottom) {
                        CustomPinView(pin: pin)
                            .onTapGesture { viewModel.editPin(pin) }
                    }
                }
            }
            // 地圖樣式：由 selectedStyle 控制
            .mapStyle(viewModel.selectedStyle.mapStyle)

            // ── MapKit 內建控制元件 ───────────────────────────
            // 這些全部由 MapKit 自動定位在右側，不會擋到我們的 UI。
            //
            // MapUserLocationButton  → 箭頭，點一下飛到你的 GPS 位置
            // MapPitchToggle         → 2D / 3D 切換
            // MapCompass             → 指南針（旋轉後才顯示）
            // MapScaleView           → 距離比例尺
            .mapControls {
                MapUserLocationButton() // 定位箭頭
                MapCompass()            // 指南針（旋轉後出現）
                MapScaleView()          // 距離比例尺
            }

            // ── 長按地圖新增圖釘 ──────────────────────────────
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
            // 搜尋按鈕（點一下就搜尋，不用按 Return）
            Button {
                focused = false
                Task { await viewModel.searchAddress() }
            } label: {
                Image(systemName: "magnifyingglass")
                    .foregroundStyle(viewModel.searchQuery.isEmpty ? .secondary : .blue)
            }

            TextField("搜尋地址或地點...", text: $viewModel.searchQuery)
                .focused($focused)
                .autocorrectionDisabled()
                .onSubmit {
                    focused = false
                    Task { await viewModel.searchAddress() }
                }

            if viewModel.isSearching {
                ProgressView().scaleEffect(0.75)
            } else if !viewModel.searchQuery.isEmpty {
                Button {
                    viewModel.dismissSearch()
                    focused = false
                } label: {
                    Image(systemName: "xmark.circle.fill")
                        .foregroundStyle(.secondary)
                }
            }
        }
        .padding(10)
        .background(.regularMaterial, in: RoundedRectangle(cornerRadius: 12))
        .shadow(color: .black.opacity(0.12), radius: 4, y: 2)
    }
}

// MARK: - SearchDropdown（搜尋結果下拉）

struct SearchDropdown: View {

    @Bindable var viewModel: MapViewModel

    var body: some View {
        VStack(spacing: 0) {
            ForEach(viewModel.searchResults) { result in
                Button {
                    viewModel.selectResult(result)
                } label: {
                    HStack(spacing: 10) {
                        Image(systemName: "mappin.circle.fill")
                            .foregroundStyle(.red)
                            .font(.title3)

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
                    .padding(.vertical, 9)
                }
                .buttonStyle(.plain)

                if result.id != viewModel.searchResults.last?.id {
                    Divider().padding(.leading, 48)
                }
            }
        }
        .background(.regularMaterial, in: RoundedRectangle(cornerRadius: 12))
        .shadow(color: .black.opacity(0.12), radius: 4, y: 2)
    }
}

// MARK: - StylePickerButton（地圖樣式切換）
// 顯示目前樣式，點一下可切換。
// 三種樣式效果：
//   平面       = 一般道路地圖（預設）
//   衛星+道路  = 衛星照片 + 道路名稱疊加
//   3D 地形    = 衛星照片 + 真實地形高度

struct StylePickerButton: View {

    let viewModel: MapViewModel
    @State private var showPicker = false

    // 每種樣式對應的 SF Symbol
    private var icon: String {
        switch viewModel.selectedStyle {
        case .standard:  return "map"
        case .hybrid:    return "globe.asia.australia.fill"
        case .realistic: return "mountain.2.fill"
        }
    }

    var body: some View {
        Button { showPicker = true } label: {
            VStack(spacing: 2) {
                Image(systemName: icon)
                    .font(.system(size: 20))
                Text(viewModel.selectedStyle.rawValue)
                    .font(.system(size: 9, weight: .semibold))
            }
            .foregroundStyle(.blue)
            .frame(width: 52, height: 52)
            .background(.regularMaterial, in: RoundedRectangle(cornerRadius: 10))
            .shadow(color: .black.opacity(0.2), radius: 4, y: 2)
        }
        .confirmationDialog("切換地圖樣式", isPresented: $showPicker, titleVisibility: .visible) {
            Button("🗺️ 平面（道路地圖）")     { viewModel.setStyle(.standard) }
            Button("🛰️ 衛星 + 道路名稱")      { viewModel.setStyle(.hybrid) }
            Button("🏔️ 3D 地形（衛星）")      { viewModel.setStyle(.realistic) }
            Button("取消", role: .cancel) {}
        }
    }
}

// MARK: - Preview

#Preview {
    NavigationStack { MapView() }
}
