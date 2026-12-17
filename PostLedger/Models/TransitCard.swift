import Foundation
import SwiftData

/// Electronic transit card (悠遊卡 / 一卡通 / icash 等) tracked manually with optional custom card face image.
@Model
final class TransitCard {
    @Attribute(.unique) var id: UUID
    var name: String
    var balance: Double
    var cardNote: String
    @Attribute(.externalStorage) var customCardImageData: Data?
    var sortOrder: Int
    var createdAt: Date
    var updatedAt: Date

    // Optional v2 field for built-in 3-style preset covers (lossless SwiftData migration)
    var presetStyleRaw: String?

    // Optional v1.3.0B field for individual card nickname (e.g. "TPASS", "可莉"), lossless SwiftData migration
    var cardNickname: String?

    var presetStyle: TransitCardPresetStyle {
        get {
            if let raw = presetStyleRaw, let style = TransitCardPresetStyle(rawValue: raw) {
                return style
            }
            let styles = TransitCardPresetStyle.allCases
            return styles[Int(id.uuid.0) % styles.count]
        }
        set {
            presetStyleRaw = newValue.rawValue
        }
    }

    /// Unified display label in "票證類型-卡片名稱" format (e.g. "悠遊卡-TPASS").
    /// Falls back to legacy `cardNote` when `cardNickname` is empty so existing cards display automatically.
    var displayTitle: String {
        let base = name.trimmingCharacters(in: .whitespacesAndNewlines)
        let nick = (cardNickname ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
        if !nick.isEmpty {
            return base.isEmpty ? nick : "\(base)-\(nick)"
        }
        let note = cardNote.trimmingCharacters(in: .whitespacesAndNewlines)
        if !note.isEmpty {
            return base.isEmpty ? note : "\(base)-\(note)"
        }
        return base
    }

    /// Extra note (e.g. card tail digits) shown separately only when `cardNickname` is also provided.
    var secondaryNote: String {
        let nick = (cardNickname ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
        let note = cardNote.trimmingCharacters(in: .whitespacesAndNewlines)
        return (!nick.isEmpty && !note.isEmpty) ? note : ""
    }

    init(
        id: UUID = UUID(),
        name: String,
        balance: Double = 0,
        cardNote: String = "",
        cardNickname: String? = nil,
        customCardImageData: Data? = nil,
        presetStyle: TransitCardPresetStyle = .random(),
        sortOrder: Int = 0,
        createdAt: Date = .now,
        updatedAt: Date = .now
    ) {
        self.id = id
        self.name = name
        self.balance = balance
        self.cardNote = cardNote
        self.cardNickname = cardNickname
        self.customCardImageData = customCardImageData
        self.presetStyleRaw = presetStyle.rawValue
        self.sortOrder = sortOrder
        self.createdAt = createdAt
        self.updatedAt = updatedAt
    }
}
