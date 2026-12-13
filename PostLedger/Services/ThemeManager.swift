import Foundation
import Observation
import SwiftUI
import UIKit

extension Color {
    init(hex: String) {
        let cleaned = hex.trimmingCharacters(in: .whitespacesAndNewlines)
            .replacingOccurrences(of: "#", with: "")
        var rgb: UInt64 = 0
        guard Scanner(string: cleaned).scanHexInt64(&rgb) else {
            self = Color(red: 0.082, green: 0.498, blue: 0.388)
            return
        }
        switch cleaned.count {
        case 6:
            let r = Double((rgb >> 16) & 0xFF) / 255.0
            let g = Double((rgb >> 8) & 0xFF) / 255.0
            let b = Double(rgb & 0xFF) / 255.0
            self = Color(red: r, green: g, blue: b)
        case 8:
            let a = Double((rgb >> 24) & 0xFF) / 255.0
            let r = Double((rgb >> 16) & 0xFF) / 255.0
            let g = Double((rgb >> 8) & 0xFF) / 255.0
            let b = Double(rgb & 0xFF) / 255.0
            self = Color(red: r, green: g, blue: b, opacity: a)
        default:
            self = Color(red: 0.082, green: 0.498, blue: 0.388)
        }
    }

    func toHex() -> String {
        let uiColor = UIColor(self)
        var r: CGFloat = 0
        var g: CGFloat = 0
        var b: CGFloat = 0
        var a: CGFloat = 0
        guard uiColor.getRed(&r, green: &g, blue: &b, alpha: &a) else {
            return "#157F63"
        }
        return String(
            format: "#%02X%02X%02X",
            Int(round(min(max(r, 0), 1) * 255)),
            Int(round(min(max(g, 0), 1) * 255)),
            Int(round(min(max(b, 0), 1) * 255))
        )
    }
}

struct ThemePreset: Identifiable, Sendable {
    var id: String { hex }
    let name: String
    let hex: String
    let subtitle: String
}

@MainActor
@Observable
final class ThemeManager {
    static let shared = ThemeManager()

    static let presets: [ThemePreset] = [
        ThemePreset(name: "郵政經典綠", hex: "#157F63", subtitle: "經典穩重"),
        ThemePreset(name: "薄荷蘇打", hex: "#06B6D4", subtitle: "清爽透亮"),
        ThemePreset(name: "電光紫羅蘭", hex: "#8B5CF6", subtitle: "潮流活力"),
        ThemePreset(name: "蜜桃珊瑚", hex: "#FB7185", subtitle: "溫柔亮眼"),
        ThemePreset(name: "落日暖橘", hex: "#F97316", subtitle: "元氣滿點"),
        ThemePreset(name: "海鹽晴空藍", hex: "#3B82F6", subtitle: "俐落清新"),
        ThemePreset(name: "青檸萊姆", hex: "#65A30D", subtitle: "鮮活自然"),
        ThemePreset(name: "莓果氣泡粉", hex: "#EC4899", subtitle: "甜酷撞色")
    ]

    private enum Keys {
        static let primaryHex = "postledger.theme.primaryHex"
        static let useCustomButton = "postledger.theme.useCustomButton"
        static let buttonHex = "postledger.theme.buttonHex"
        static let useCustomArrow = "postledger.theme.useCustomArrow"
        static let arrowHex = "postledger.theme.arrowHex"
        static let useCustomBank = "postledger.theme.useCustomBank"
        static let bankHex = "postledger.theme.bankHex"
        static let useCustomCash = "postledger.theme.useCustomCash"
        static let cashHex = "postledger.theme.cashHex"
        static let useCustomChart = "postledger.theme.useCustomChart"
        static let chartHex = "postledger.theme.chartHex"
    }

    private enum Defaults {
        static let primary = "#157F63"
        static let cash = "#D97706"
    }

    var primaryHex: String {
        didSet { UserDefaults.standard.set(primaryHex, forKey: Keys.primaryHex) }
    }

    var useCustomButtonColor: Bool {
        didSet { UserDefaults.standard.set(useCustomButtonColor, forKey: Keys.useCustomButton) }
    }
    var buttonHex: String {
        didSet { UserDefaults.standard.set(buttonHex, forKey: Keys.buttonHex) }
    }

    var useCustomArrowColor: Bool {
        didSet { UserDefaults.standard.set(useCustomArrowColor, forKey: Keys.useCustomArrow) }
    }
    var arrowHex: String {
        didSet { UserDefaults.standard.set(arrowHex, forKey: Keys.arrowHex) }
    }

    var useCustomBankColor: Bool {
        didSet { UserDefaults.standard.set(useCustomBankColor, forKey: Keys.useCustomBank) }
    }
    var bankCardHex: String {
        didSet { UserDefaults.standard.set(bankCardHex, forKey: Keys.bankHex) }
    }

    var useCustomCashColor: Bool {
        didSet { UserDefaults.standard.set(useCustomCashColor, forKey: Keys.useCustomCash) }
    }
    var cashCardHex: String {
        didSet { UserDefaults.standard.set(cashCardHex, forKey: Keys.cashHex) }
    }

    var useCustomChartColor: Bool {
        didSet { UserDefaults.standard.set(useCustomChartColor, forKey: Keys.useCustomChart) }
    }
    var chartHex: String {
        didSet { UserDefaults.standard.set(chartHex, forKey: Keys.chartHex) }
    }

    /// Transient state used to replay the animated launch splash on demand from Settings.
    var isShowingReplaySplash: Bool = false

    var primaryColor: Color { Color(hex: primaryHex) }
    var buttonColor: Color { useCustomButtonColor ? Color(hex: buttonHex) : primaryColor }
    var arrowColor: Color { useCustomArrowColor ? Color(hex: arrowHex) : primaryColor }
    var bankCardColor: Color { useCustomBankColor ? Color(hex: bankCardHex) : primaryColor }
    var cashCardColor: Color { useCustomCashColor ? Color(hex: cashCardHex) : Color(hex: Defaults.cash) }
    var chartColor: Color { useCustomChartColor ? Color(hex: chartHex) : primaryColor }

    private init() {
        let d = UserDefaults.standard
        let storedPrimary = d.string(forKey: Keys.primaryHex) ?? Defaults.primary
        self.primaryHex = storedPrimary
        self.useCustomButtonColor = d.bool(forKey: Keys.useCustomButton)
        self.buttonHex = d.string(forKey: Keys.buttonHex) ?? storedPrimary
        self.useCustomArrowColor = d.bool(forKey: Keys.useCustomArrow)
        self.arrowHex = d.string(forKey: Keys.arrowHex) ?? storedPrimary
        self.useCustomBankColor = d.bool(forKey: Keys.useCustomBank)
        self.bankCardHex = d.string(forKey: Keys.bankHex) ?? storedPrimary
        self.useCustomCashColor = d.bool(forKey: Keys.useCustomCash)
        self.cashCardHex = d.string(forKey: Keys.cashHex) ?? Defaults.cash
        self.useCustomChartColor = d.bool(forKey: Keys.useCustomChart)
        self.chartHex = d.string(forKey: Keys.chartHex) ?? storedPrimary
    }

    func applyPreset(_ preset: ThemePreset) {
        primaryHex = preset.hex
        if !useCustomButtonColor { buttonHex = preset.hex }
        if !useCustomArrowColor { arrowHex = preset.hex }
        if !useCustomBankColor { bankCardHex = preset.hex }
        if !useCustomChartColor { chartHex = preset.hex }
    }

    func resetAllToDefault() {
        primaryHex = Defaults.primary
        useCustomButtonColor = false
        buttonHex = Defaults.primary
        useCustomArrowColor = false
        arrowHex = Defaults.primary
        useCustomBankColor = false
        bankCardHex = Defaults.primary
        useCustomCashColor = false
        cashCardHex = Defaults.cash
        useCustomChartColor = false
        chartHex = Defaults.primary
    }
}
