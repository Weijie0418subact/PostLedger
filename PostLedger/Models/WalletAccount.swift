import Foundation
import SwiftData

/// Represents one independent wallet (Bank account or Cash).
@Model
final class WalletAccount {
    @Attribute(.unique) var id: UUID
    var walletTypeRaw: String
    var name: String
    var initialBalance: Double
    var createdAt: Date
    var lastReconciledAt: Date?

    // Optional v2 fields for lossless SwiftData lightweight migration
    var isVisibleOnDashboard: Bool?
    var isShortcutTarget: Bool?
    var sortOrder: Int?

    var walletType: WalletType {
        get { WalletType(rawValue: walletTypeRaw) ?? .cash }
        set { walletTypeRaw = newValue.rawValue }
    }

    var showsOnDashboard: Bool {
        get { isVisibleOnDashboard ?? true }
        set { isVisibleOnDashboard = newValue }
    }

    var receivesPostShortcut: Bool {
        get { isShortcutTarget ?? false }
        set { isShortcutTarget = newValue }
    }

    var orderIndex: Int {
        get { sortOrder ?? 0 }
        set { sortOrder = newValue }
    }

    init(
        id: UUID = UUID(),
        walletType: WalletType,
        name: String? = nil,
        initialBalance: Double = 0,
        createdAt: Date = .now,
        lastReconciledAt: Date? = nil,
        isVisibleOnDashboard: Bool? = true,
        isShortcutTarget: Bool? = nil,
        sortOrder: Int? = 0
    ) {
        self.id = id
        self.walletTypeRaw = walletType.rawValue
        self.name = name ?? walletType.displayName
        self.initialBalance = initialBalance
        self.createdAt = createdAt
        self.lastReconciledAt = lastReconciledAt
        self.isVisibleOnDashboard = isVisibleOnDashboard
        self.isShortcutTarget = isShortcutTarget
        self.sortOrder = sortOrder
    }
}
