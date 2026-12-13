import AppIntents
import Foundation

/// Independent wallet types managed separately by the app.
enum WalletType: String, CaseIterable, Codable, Sendable, Identifiable, AppEnum {
    case bank
    case cash

    var id: String { rawValue }

    var displayName: String {
        switch self {
        case .bank: "銀行（郵局）"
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
            .bank: DisplayRepresentation(title: "銀行（郵局）", image: .init(systemName: "building.columns.fill")),
            .cash: DisplayRepresentation(title: "現金", image: .init(systemName: "banknote.fill"))
        ]
    }
}

/// Direction / nature of a ledger transaction.
enum TransactionKind: String, CaseIterable, Codable, Sendable, Identifiable, AppEnum {
    case expense
    case income
    case reconciliation

    var id: String { rawValue }

    var displayName: String {
        switch self {
        case .expense: "支出"
        case .income: "收入"
        case .reconciliation: "校正回歸"
        }
    }

    static var typeDisplayRepresentation: TypeDisplayRepresentation {
        TypeDisplayRepresentation(name: "收支類型")
    }

    static var caseDisplayRepresentations: [TransactionKind: DisplayRepresentation] {
        [
            .expense: DisplayRepresentation(title: "支出"),
            .income: DisplayRepresentation(title: "收入"),
            .reconciliation: DisplayRepresentation(title: "校正回歸")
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
        case .postShortcut: "行動郵局捷徑"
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
