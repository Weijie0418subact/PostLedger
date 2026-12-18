import AppIntents
import Foundation

/// Independent wallet types managed separately by the app.
enum WalletType: String, CaseIterable, Codable, Sendable, Identifiable, AppEnum {
    case bank
    case cash

    var id: String { rawValue }

    var displayName: String {
        switch self {
        case .bank: "銀行帳戶"
        case .cash: "現金"
        }
    }

    var shortName: String {
        switch self {
        case .bank: "銀行"
        case .cash: "現金"
        }
    }

    var iconName: String {
        switch self {
        case .bank: "building.columns.fill"
        case .cash: "banknote.fill"
        }
    }

    var accentHex: String {
        switch self {
        case .bank: "#157F63"
        case .cash: "#D97706"
        }
    }

    static var typeDisplayRepresentation: TypeDisplayRepresentation {
        TypeDisplayRepresentation(name: "錢包類型")
    }

    static var caseDisplayRepresentations: [WalletType: DisplayRepresentation] {
        [
            .bank: DisplayRepresentation(title: "銀行帳戶", image: .init(systemName: "building.columns.fill")),
            .cash: DisplayRepresentation(title: "現金", image: .init(systemName: "banknote.fill"))
        ]
    }
}

/// Direction / nature of a ledger transaction.
enum TransactionKind: String, CaseIterable, Codable, Sendable, Identifiable, AppEnum {
    case expense
    case income
    case reconciliation
    case transfer

    var id: String { rawValue }

    /// Kinds visible in the regular income/expense ledger filter menu.
    static var ledgerFilterCases: [TransactionKind] {
        [.expense, .income, .reconciliation]
    }

    var displayName: String {
        switch self {
        case .expense: "支出"
        case .income: "收入"
        case .reconciliation: "餘額校正"
        case .transfer: "錢包互轉"
        }
    }

    static var typeDisplayRepresentation: TypeDisplayRepresentation {
        TypeDisplayRepresentation(name: "收支類型")
    }

    static var caseDisplayRepresentations: [TransactionKind: DisplayRepresentation] {
        [
            .expense: DisplayRepresentation(title: "支出"),
            .income: DisplayRepresentation(title: "收入"),
            .reconciliation: DisplayRepresentation(title: "餘額校正"),
            .transfer: DisplayRepresentation(title: "錢包互轉")
        ]
    }
}

/// Restricted income/expense enum used exclusively by Siri / Shortcuts quick entry
/// so internal `.reconciliation` and `.transfer` cases are never exposed as selectable options.
enum QuickTransactionKind: String, CaseIterable, Codable, Sendable, Identifiable, AppEnum {
    case expense
    case income

    var id: String { rawValue }

    var transactionKind: TransactionKind {
        switch self {
        case .expense: .expense
        case .income: .income
        }
    }

    static var typeDisplayRepresentation: TypeDisplayRepresentation {
        TypeDisplayRepresentation(name: "收支類型")
    }

    static var caseDisplayRepresentations: [QuickTransactionKind: DisplayRepresentation] {
        [
            .expense: DisplayRepresentation(title: "支出"),
            .income: DisplayRepresentation(title: "收入")
        ]
    }
}

/// Origin of a transaction record.
enum TransactionSource: String, CaseIterable, Codable, Sendable, Identifiable {
    case manual
    case postShortcut
    case invoice
    case reconciliation

    var id: String { rawValue }

    var displayName: String {
        switch self {
        case .manual: "手動輸入"
        case .postShortcut: "銀行通知捷徑"
        case .invoice: "載具發票"
        case .reconciliation: "餘額校正"
        }
    }

    var badgeIcon: String {
        switch self {
        case .manual: "square.and.pencil"
        case .postShortcut: "bolt.badge.checkmark.fill"
        case .invoice: "doc.text.viewfinder"
        case .reconciliation: "slider.horizontal.3"
        }
    }
}

/// Supported banks for iOS Shortcuts push-notification auto-capture.
enum SupportedShortcutBank: String, CaseIterable, Codable, Sendable, Identifiable, AppEnum {
    case auto
    case postOffice
    case ctbc
    case sinopac

    var id: String { rawValue }

    var displayName: String {
        switch self {
        case .auto: "自動偵測（郵局／中信／永豐）"
        case .postOffice: "中華郵政（行動郵局）"
        case .ctbc: "中國信託（中信銀）"
        case .sinopac: "永豐銀行（永豐銀／DAWHO）"
        }
    }

    var shortName: String {
        switch self {
        case .auto: "自動偵測"
        case .postOffice: "中華郵政"
        case .ctbc: "中國信託"
        case .sinopac: "永豐銀行"
        }
    }

    var defaultWalletName: String {
        switch self {
        case .auto, .postOffice: "中華郵政"
        case .ctbc: "中國信託"
        case .sinopac: "永豐銀行"
        }
    }

    var walletNameKeywords: [String] {
        switch self {
        case .auto: []
        case .postOffice: ["郵局", "郵政", "中華郵政", "post"]
        case .ctbc: ["中信", "中國信託", "ctbc", "home bank", "homebank"]
        case .sinopac: ["永豐", "大戶", "dawho", "sinopac"]
        }
    }

    static var typeDisplayRepresentation: TypeDisplayRepresentation {
        TypeDisplayRepresentation(name: "來源銀行")
    }

    static var caseDisplayRepresentations: [SupportedShortcutBank: DisplayRepresentation] {
        [
            .auto: DisplayRepresentation(title: "自動偵測（郵局／中信／永豐）"),
            .postOffice: DisplayRepresentation(title: "中華郵政（行動郵局）"),
            .ctbc: DisplayRepresentation(title: "中國信託（中信銀）"),
            .sinopac: DisplayRepresentation(title: "永豐銀行（永豐銀／DAWHO）")
        ]
    }
}

/// Ticket discount category for Transport quick ticket entry.
enum TicketDiscountType: String, CaseIterable, Codable, Sendable, Identifiable {
    case student
    case earlyBird

    var id: String { rawValue }

    var displayName: String {
        switch self {
        case .student: "學生優惠"
        case .earlyBird: "早鳥優惠"
        }
    }
}

/// Processing status of a Taiwan e-invoice in the carrier inbox.
enum InvoiceStatus: String, CaseIterable, Codable, Sendable, Identifiable {
    case pending
    case imported
    case ignored

    var id: String { rawValue }

    var displayName: String {
        switch self {
        case .pending: "待確認"
        case .imported: "已入帳"
        case .ignored: "已排除"
        }
    }
}

/// Custom 4-period transport expense quarters requested by the user:
/// 假1 (1–2月), 上 (3–6月), 假2 (7–8月), 下 (9–12月).
enum TransportQuarter: String, CaseIterable, Identifiable, Sendable {
    case vacation1
    case firstHalf
    case vacation2
    case secondHalf

    var id: String { rawValue }

    var title: String {
        switch self {
        case .vacation1: "假1"
        case .firstHalf: "上"
        case .vacation2: "假2"
        case .secondHalf: "下"
        }
    }

    var subtitle: String {
        switch self {
        case .vacation1: "1–2月"
        case .firstHalf: "3–6月"
        case .vacation2: "7–8月"
        case .secondHalf: "9–12月"
        }
    }

    var fullLabel: String {
        "\(title) (\(subtitle))"
    }

    var months: [Int] {
        switch self {
        case .vacation1: [1, 2]
        case .firstHalf: [3, 4, 5, 6]
        case .vacation2: [7, 8]
        case .secondHalf: [9, 10, 11, 12]
        }
    }

    static func from(month: Int) -> TransportQuarter {
        switch month {
        case 1, 2: .vacation1
        case 3, 4, 5, 6: .firstHalf
        case 7, 8: .vacation2
        default: .secondHalf
        }
    }
}

/// Three built-in electronic transit card preset covers (randomly assigned or chosen in the editor).
enum TransitCardPresetStyle: String, CaseIterable, Codable, Sendable, Identifiable {
    case oceanMetro
    case sunsetTram
    case neonHighSpeed

    var id: String { rawValue }

    var assetName: String {
        switch self {
        case .oceanMetro: "DefaultTransitCard"
        case .sunsetTram: "TransitCardSunset"
        case .neonHighSpeed: "TransitCardNeonNight"
        }
    }

    var title: String {
        switch self {
        case .oceanMetro: "青瀾捷影"
        case .sunsetTram: "暮光輕軌"
        case .neonHighSpeed: "星夜疾風"
        }
    }

    var styleDescription: String {
        switch self {
        case .oceanMetro: "青藍流線・都會捷運"
        case .sunsetTram: "暖橘晚霞・海岸列車"
        case .neonHighSpeed: "午夜霓虹・高鐵光軌"
        }
    }

    var menuLabel: String {
        "\(title)（\(styleDescription)）"
    }

    static func random() -> TransitCardPresetStyle {
        allCases.randomElement() ?? .oceanMetro
    }
}

/// Built-in primary + alternate iOS/Android app icons selectable in Settings.
enum AlternateAppIconOption: String, CaseIterable, Identifiable, Sendable {
    case classicGreen
    case midnight
    case sunset
    case ocean
    case violet
    case sakura

    var id: String { rawValue }

    /// Asset catalog `.appiconset` name passed to `UIApplication.shared.setAlternateIconName(_:)`.
    /// `nil` selects the primary default `AppIcon`.
    var alternateIconName: String? {
        switch self {
        case .classicGreen: nil
        case .midnight: "AppIconMidnight"
        case .sunset: "AppIconSunset"
        case .ocean: "AppIconOcean"
        case .violet: "AppIconViolet"
        case .sakura: "AppIconSakura"
        }
    }

    var previewAssetName: String {
        switch self {
        case .classicGreen: "AppIconPreviewDefault"
        case .midnight: "AppIconPreviewMidnight"
        case .sunset: "AppIconPreviewSunset"
        case .ocean: "AppIconPreviewOcean"
        case .violet: "AppIconPreviewViolet"
        case .sakura: "AppIconPreviewSakura"
        }
    }

    var title: String {
        switch self {
        case .classicGreen: "郵政經典綠"
        case .midnight: "午夜曜黑"
        case .sunset: "落日暖橘"
        case .ocean: "海鹽晴空藍"
        case .violet: "電光紫羅蘭"
        case .sakura: "櫻花蜜桃粉"
        }
    }

    var subtitle: String {
        switch self {
        case .classicGreen: "預設翡翠質感"
        case .midnight: "深色霧面金屬"
        case .sunset: "暖橘晚霞活力"
        case .ocean: "透亮寶石海藍"
        case .violet: "現代潮流霓虹"
        case .sakura: "柔和甜美粉彩"
        }
    }

    static func from(alternateIconName: String?) -> AlternateAppIconOption {
        allCases.first(where: { $0.alternateIconName == alternateIconName }) ?? .classicGreen
    }
}
