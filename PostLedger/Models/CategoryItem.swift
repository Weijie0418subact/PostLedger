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

/// Monthly recurring subscription rule used to auto-tag matching bank shortcut deductions
/// (e.g. Disney+ NT$ 260 on the 16th of every month).
@Model
final class SubscriptionRule {
    @Attribute(.unique) var id: UUID
    var name: String
    var amount: Double
    var billingDay: Int
    var categoryName: String
    var note: String
    var isEnabled: Bool
    var createdAt: Date

    init(
        id: UUID = UUID(),
        name: String,
        amount: Double,
        billingDay: Int,
        categoryName: String = "娛樂／訂閱",
        note: String = "",
        isEnabled: Bool = true,
        createdAt: Date = .now
    ) {
        self.id = id
        self.name = name
        self.amount = abs(amount)
        self.billingDay = min(max(billingDay, 1), 31)
        self.categoryName = categoryName
        self.note = note
        self.isEnabled = isEnabled
        self.createdAt = createdAt
    }
}
