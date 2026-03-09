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
                MapUserLocationButton()
                MapPitchToggle()
                MapCompass()
                MapScaleView()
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
            Image(systemName: "magnifyingglass")
                .foregroundStyle(.secondary)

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

struct StylePickerButton: View {

    let viewModel: MapViewModel
    @State private var showPicker = false

    var body: some View {
        Button {
            showPicker = true
        } label: {
            HStack(spacing: 6) {
                Image(systemName: "map")
                Text(viewModel.selectedStyle.rawValue)
                    .font(.caption.bold())
            }
            .foregroundStyle(.blue)
            .padding(.horizontal, 12)
            .padding(.vertical, 8)
            .background(.regularMaterial, in: Capsule())
            .shadow(color: .black.opacity(0.15), radius: 4, y: 2)
        }
        .confirmationDialog("地圖樣式", isPresented: $showPicker, titleVisibility: .visible) {
            ForEach(MapStyleOption.allCases) { style in
                Button(style.rawValue) { viewModel.setStyle(style) }
            }
            Button("取消", role: .cancel) {}
        }
    }
}

// MARK: - Preview

#Preview {
    NavigationStack { MapView() }
}
