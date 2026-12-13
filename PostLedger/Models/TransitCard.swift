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

    init(
        id: UUID = UUID(),
        name: String,
        balance: Double = 0,
        cardNote: String = "",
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
        self.customCardImageData = customCardImageData
        self.presetStyleRaw = presetStyle.rawValue
        self.sortOrder = sortOrder
        self.createdAt = createdAt
        self.updatedAt = updatedAt
    }
}
