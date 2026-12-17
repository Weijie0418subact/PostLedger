import SwiftUI
import UIKit

/// Theme customization view allowing vibrant presets, a full primary ColorPicker,
/// and independent color overrides for buttons, arrows, wallet cards, and charts.
struct ThemeSettingsView: View {
    @Environment(ThemeManager.self) private var themeManager

    var body: some View {
        let primaryBinding = Binding<Color>(
            get: { themeManager.primaryColor },
            set: { themeManager.primaryHex = $0.toHex() }
        )

        Form {
            Section("年輕活潑預設主題色") {
                LazyVGrid(columns: [GridItem(.flexible(), spacing: 10), GridItem(.flexible(), spacing: 10)], spacing: 10) {
                    ForEach(ThemeManager.presets) { preset in
                        let isSelected = themeManager.primaryHex.uppercased() == preset.hex.uppercased()
                        Button {
                            themeManager.applyPreset(preset)
                        } label: {
                            HStack(spacing: 10) {
                                Circle()
                                    .fill(Color(hex: preset.hex))
                                    .frame(width: 24, height: 24)
                                    .overlay(
                                        Circle()
                                            .stroke(Color.white.opacity(0.6), lineWidth: 1.5)
                                    )
                                VStack(alignment: .leading, spacing: 1) {
                                    Text(preset.name)
                                        .font(.caption.weight(.semibold))
                                        .foregroundStyle(.primary)
                                        .lineLimit(1)
                                    Text(preset.subtitle)
                                        .font(.caption2)
                                        .foregroundStyle(.secondary)
                                }
                                Spacer()
                                if isSelected {
                                    Image(systemName: "checkmark.circle.fill")
                                        .foregroundStyle(Color(hex: preset.hex))
                                }
                            }
                            .padding(10)
                            .background(
                                isSelected
                                ? Color(hex: preset.hex).opacity(0.14)
                                : Color(.tertiarySystemGroupedBackground)
                            )
                            .overlay(
                                RoundedRectangle(cornerRadius: 12)
                                    .stroke(isSelected ? Color(hex: preset.hex) : .clear, lineWidth: 1.5)
                            )
                            .clipShape(RoundedRectangle(cornerRadius: 12))
                        }
                        .buttonStyle(.plain)
                    }
                }
                .padding(.vertical, 4)
            }

            Section("App 主顏色調色盤") {
                ColorPicker("主色調（底部導覽列、總資產卡片）", selection: primaryBinding, supportsOpacity: false)
            }

            Section {
                customZoneRow(
                    title: "主要按鈕顏色",
                    isEnabled: Binding(
                        get: { themeManager.useCustomButtonColor },
                        set: { themeManager.useCustomButtonColor = $0 }
                    ),
                    color: Binding(
                        get: { Color(hex: themeManager.buttonHex) },
                        set: { themeManager.buttonHex = $0.toHex() }
                    )
                )

                customZoneRow(
                    title: "箭頭與月份切換鍵",
                    isEnabled: Binding(
                        get: { themeManager.useCustomArrowColor },
                        set: { themeManager.useCustomArrowColor = $0 }
                    ),
                    color: Binding(
                        get: { Color(hex: themeManager.arrowHex) },
                        set: { themeManager.arrowHex = $0.toHex() }
                    )
                )

                customZoneRow(
                    title: "銀行錢包代表色",
                    isEnabled: Binding(
                        get: { themeManager.useCustomBankColor },
                        set: { themeManager.useCustomBankColor = $0 }
                    ),
                    color: Binding(
                        get: { Color(hex: themeManager.bankCardHex) },
                        set: { themeManager.bankCardHex = $0.toHex() }
                    )
                )

                customZoneRow(
                    title: "現金錢包代表色",
                    isEnabled: Binding(
                        get: { themeManager.useCustomCashColor },
                        set: { themeManager.useCustomCashColor = $0 }
                    ),
                    color: Binding(
                        get: { Color(hex: themeManager.cashCardHex) },
                        set: { themeManager.cashCardHex = $0.toHex() }
                    )
                )

                customZoneRow(
                    title: "統計圖表主色",
                    isEnabled: Binding(
                        get: { themeManager.useCustomChartColor },
                        set: { themeManager.useCustomChartColor = $0 }
                    ),
                    color: Binding(
                        get: { Color(hex: themeManager.chartHex) },
                        set: { themeManager.chartHex = $0.toHex() }
                    )
                )
            } header: {
                Text("細部元件獨立配色")
            } footer: {
                Text("未開啟獨立自訂的元件會自動跟隨「App 主顏色」；所有「刪除」按鈕固定維持紅色以確保操作辨識。")
            }

            Section("即時配色預覽") {
                VStack(spacing: 12) {
                    HStack {
                        Image(systemName: "chevron.left.circle.fill")
                            .font(.title3)
                            .foregroundStyle(themeManager.arrowColor)
                        Spacer()
                        Text("2026 年 12 月")
                            .font(.subheadline.bold())
                        Spacer()
                        Image(systemName: "chevron.right.circle.fill")
                            .font(.title3)
                            .foregroundStyle(themeManager.arrowColor)
                    }

                    HStack(spacing: 10) {
                        Button("主要按鈕") {}
                            .buttonStyle(.borderedProminent)
                            .tint(themeManager.buttonColor)

                        Label("銀行", systemImage: "building.columns.fill")
                            .font(.caption.bold())
                            .padding(.horizontal, 10)
                            .padding(.vertical, 6)
                            .background(themeManager.bankCardColor.opacity(0.16))
                            .foregroundStyle(themeManager.bankCardColor)
                            .clipShape(Capsule())

                        Label("現金", systemImage: "banknote.fill")
                            .font(.caption.bold())
                            .padding(.horizontal, 10)
                            .padding(.vertical, 6)
                            .background(themeManager.cashCardColor.opacity(0.16))
                            .foregroundStyle(themeManager.cashCardColor)
                            .clipShape(Capsule())

                        Spacer()

                        Button(role: .destructive) {} label: {
                            Image(systemName: "trash")
                                .foregroundStyle(.red)
                        }
                        .buttonStyle(.bordered)
                        .tint(.red)
                    }
                }
                .padding(.vertical, 4)
            }

            Section {
                Button(role: .destructive) {
                    themeManager.resetAllToDefault()
                } label: {
                    Label("恢復原廠預設配色", systemImage: "arrow.counterclockwise")
                        .foregroundStyle(.red)
                        .frame(maxWidth: .infinity, alignment: .center)
                }
                .tint(.red)
            }
        }
        .navigationTitle("主題色與元件配色")
        .navigationBarTitleDisplayMode(.inline)
    }

    private func customZoneRow(
        title: String,
        isEnabled: Binding<Bool>,
        color: Binding<Color>
    ) -> some View {
        VStack(spacing: 8) {
            Toggle(title, isOn: isEnabled)
                .tint(themeManager.primaryColor)
            if isEnabled.wrappedValue {
                ColorPicker("選擇「\(title)」", selection: color, supportsOpacity: false)
            }
        }
    }
}

/// Alternate App Icon switcher in Settings supporting default + 5 themed icon variants.
struct AppIconPickerView: View {
    @Environment(ThemeManager.self) private var themeManager

    @State private var activeIcon: AlternateAppIconOption = .from(
        alternateIconName: UIApplication.shared.alternateIconName
    )
    @State private var statusMessage: String?
    @State private var isErrorMessage: Bool = false

    var body: some View {
        ScrollView {
            VStack(spacing: 16) {
                // Active Icon Header Preview
                HStack(spacing: 14) {
                    Image(activeIcon.previewAssetName)
                        .resizable()
                        .scaledToFill()
                        .frame(width: 64, height: 64)
                        .clipShape(RoundedRectangle(cornerRadius: 15, style: .continuous))
                        .shadow(color: .black.opacity(0.18), radius: 6, y: 3)

                    VStack(alignment: .leading, spacing: 3) {
                        Text("目前使用圖示")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                        Text(activeIcon.title)
                            .font(.headline)
                        Text(activeIcon.subtitle)
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }
                    Spacer()
                }
                .padding()
                .background(Color(.secondarySystemGroupedBackground))
                .clipShape(RoundedRectangle(cornerRadius: 16))

                if let statusMessage {
                    HStack(spacing: 8) {
                        Image(systemName: isErrorMessage ? "exclamationmark.triangle.fill" : "checkmark.circle.fill")
                            .foregroundStyle(isErrorMessage ? .orange : .green)
                        Text(statusMessage)
                            .font(.caption)
                            .foregroundStyle(.primary)
                        Spacer()
                    }
                    .padding(12)
                    .background((isErrorMessage ? Color.orange : Color.green).opacity(0.12))
                    .clipShape(RoundedRectangle(cornerRadius: 12))
                }

                LazyVGrid(columns: [GridItem(.flexible(), spacing: 12), GridItem(.flexible(), spacing: 12)], spacing: 12) {
                    ForEach(AlternateAppIconOption.allCases) { option in
                        let isSelected = (activeIcon == option)
                        Button {
                            selectIcon(option)
                        } label: {
                            VStack(spacing: 10) {
                                ZStack(alignment: .topTrailing) {
                                    Image(option.previewAssetName)
                                        .resizable()
                                        .scaledToFill()
                                        .frame(width: 80, height: 80)
                                        .clipShape(RoundedRectangle(cornerRadius: 18, style: .continuous))
                                        .shadow(color: .black.opacity(0.16), radius: 8, y: 4)

                                    if isSelected {
                                        Image(systemName: "checkmark.circle.fill")
                                            .font(.title3)
                                            .foregroundStyle(themeManager.buttonColor)
                                            .background(Circle().fill(Color(.systemBackground)).padding(2))
                                            .offset(x: 6, y: -6)
                                    }
                                }

                                VStack(spacing: 2) {
                                    Text(option.title)
                                        .font(.subheadline.weight(.semibold))
                                        .foregroundStyle(.primary)
                                    Text(option.subtitle)
                                        .font(.caption2)
                                        .foregroundStyle(.secondary)
                                }
                            }
                            .frame(maxWidth: .infinity)
                            .padding(.vertical, 14)
                            .padding(.horizontal, 10)
                            .background(Color(.secondarySystemGroupedBackground))
                            .overlay(
                                RoundedRectangle(cornerRadius: 16, style: .continuous)
                                    .stroke(isSelected ? themeManager.buttonColor : .clear, lineWidth: 2)
                            )
                            .clipShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
                        }
                        .buttonStyle(.plain)
                    }
                }

                Text("點擊任一款式即可更換主畫面 App 圖示；若使用 LiveContainer 等容器側載環境，系統可能會限制動態切換圖示。")
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(.horizontal, 4)
            }
            .padding()
        }
        .background(Color(.systemGroupedBackground))
        .navigationTitle("App 圖示")
        .navigationBarTitleDisplayMode(.inline)
        .onAppear {
            activeIcon = .from(alternateIconName: UIApplication.shared.alternateIconName)
        }
    }

    private func selectIcon(_ option: AlternateAppIconOption) {
        guard UIApplication.shared.supportsAlternateIcons else {
            isErrorMessage = true
            statusMessage = "目前裝置或環境不支援切換替代 App 圖示。"
            return
        }
        guard activeIcon != option else { return }

        Task { @MainActor in
            do {
                try await UIApplication.shared.setAlternateIconName(option.alternateIconName)
                activeIcon = option
                isErrorMessage = false
                statusMessage = "已成功切換為「\(option.title)」圖示。"
            } catch {
                isErrorMessage = true
                statusMessage = "切換圖示失敗：\(error.localizedDescription)"
            }
        }
    }
}
