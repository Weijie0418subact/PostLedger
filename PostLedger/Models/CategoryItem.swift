import Foundation
import SwiftData

/// Spending or income category, with a flag indicating transport-quarter tracking.
@Model
final class CategoryItem {
    @Attribute(.unique) var id: UUID
    var name: String
    var icon: String
    var colorHex: String
    var isIncome: Bool
    var isTransport: Bool
    var sortOrder: Int
    var isSystemDefault: Bool

    // Optional v2 field for lossless SwiftData migration (e.g. archiving legacy "車票")
    var isArchived: Bool?

    var archived: Bool {
        get { isArchived ?? false }
        set { isArchived = newValue }
    }

    init(
        id: UUID = UUID(),
        name: String,
        icon: String,
        colorHex: String = "#157F63",
        isIncome: Bool = false,
        isTransport: Bool = false,
        sortOrder: Int = 0,
        isSystemDefault: Bool = true,
        isArchived: Bool? = false
    ) {
        self.id = id
        self.name = name
        self.icon = icon
        self.colorHex = colorHex
        self.isIncome = isIncome
        self.isTransport = isTransport
        self.sortOrder = sortOrder
        self.isSystemDefault = isSystemDefault
        self.isArchived = isArchived
    }
}
