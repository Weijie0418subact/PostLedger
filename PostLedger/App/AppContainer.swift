import Foundation
import SwiftData

/// Shared SwiftData container, lossless v1->v2 migration, and default data seeder.
@MainActor
final class AppContainer {
    static let shared = AppContainer()

    let modelContainer: ModelContainer

    private init() {
        let schema = Schema([
            WalletAccount.self,
            CategoryItem.self,
            TransactionRecord.self,
            InvoiceRecord.self,
            TransitCard.self,
            SubscriptionRule.self
        ])
        let configuration = ModelConfiguration(schema: schema, isStoredInMemoryOnly: false)
        do {
            self.modelContainer = try ModelContainer(for: schema, configurations: [configuration])
        } catch {
            fatalError("Failed to initialize SwiftData ModelContainer: \(error.localizedDescription)")
        }
        seedDefaultsIfNeeded(context: modelContainer.mainContext)
    }

    /// Creates an isolated in-memory container for previews and unit tests.
    static func makeInMemoryContainer() throws -> ModelContainer {
        let schema = Schema([
            WalletAccount.self,
            CategoryItem.self,
            TransactionRecord.self,
            InvoiceRecord.self,
            TransitCard.self,
            SubscriptionRule.self
        ])
        let configuration = ModelConfiguration(schema: schema, isStoredInMemoryOnly: true)
        let container = try ModelContainer(for: schema, configurations: [configuration])
        seedDefaultsIfNeeded(context: container.mainContext)
        return container
    }

    func seedDefaultsIfNeeded(context: ModelContext) {
        Self.seedDefaultsIfNeeded(context: context)
    }

    static func seedDefaultsIfNeeded(context: ModelContext) {
        let existingWallets = (try? context.fetch(FetchDescriptor<WalletAccount>(
            sortBy: [SortDescriptor(\.createdAt)]
        ))) ?? []

        // 1. Wallet seeding & v1 lossless migration:
        // - Fresh install: create ONLY Cash wallet; Bank starts empty until user adds one in Settings.
        // - Existing v1 install: preserve existing Post Office bank wallet & initialBalance automatically!
        let cashWallets = existingWallets.filter { $0.walletType == .cash }
        var primaryCash = cashWallets.first
        if primaryCash == nil {
            let created = WalletAccount(
                walletType: .cash,
                name: WalletType.cash.displayName,
                initialBalance: 0,
                isVisibleOnDashboard: true,
                sortOrder: 0
            )
            context.insert(created)
            primaryCash = created
        } else {
            for (idx, cw) in cashWallets.enumerated() {
                if cw.isVisibleOnDashboard == nil {
                    cw.isVisibleOnDashboard = true
                }
                if cw.sortOrder == nil {
                    cw.sortOrder = idx
                }
            }
        }

        let bankWallets = existingWallets.filter { $0.walletType == .bank }
        if let firstBank = bankWallets.first {
            // Ensure existing v1 bank wallets remain visible and primary shortcut target is assigned.
            if !bankWallets.contains(where: { $0.isShortcutTarget == true }) {
                firstBank.isShortcutTarget = true
            }
            for (idx, bank) in bankWallets.enumerated() {
                if bank.isVisibleOnDashboard == nil {
                    bank.isVisibleOnDashboard = true
                }
                if bank.sortOrder == nil {
                    bank.sortOrder = idx
                }
            }
        }

        // Backfill legacy v1 TransactionRecords that lack walletAccountID so they stay linked to existing wallets.
        let existingTransactions = (try? context.fetch(FetchDescriptor<TransactionRecord>())) ?? []
        let primaryBank = bankWallets.first(where: { $0.isShortcutTarget == true }) ?? bankWallets.first
        for tx in existingTransactions where tx.walletAccountID == nil && !tx.isExcludedFromIncomeExpense {
            if tx.walletType == .cash, let primaryCash {
                tx.walletAccountID = primaryCash.id
                tx.walletNameSnapshot = primaryCash.name
            } else if tx.walletType == .bank, let primaryBank {
                tx.walletAccountID = primaryBank.id
                tx.walletNameSnapshot = primaryBank.name
            }
        }

        // Retroactively migrate historical wallet-to-wallet transfers so principal legs don't inflate
        // income/expense statements while preserving exact wallet balances and keeping fee records intact.
        WalletBalanceService.migrateLegacyTransfersIfNeeded(existingTransactions)

        // 2. Category seeding & lossless upgrades:
        //    - v1 "車票" -> archived in favor of 三鐵 + 輕軌 + 公車／客運
        //    - v2.0.2 "其他支出" / "其他收入" -> unified as "其他項目" (supporting inline custom input)
        let existingCategories = (try? context.fetch(FetchDescriptor<CategoryItem>())) ?? []

        let hasOtherExpense = existingCategories.contains(where: { !$0.isIncome && $0.name == "其他項目" })
        if !hasOtherExpense,
           let legacyOtherExpense = existingCategories.first(where: { !$0.isIncome && $0.isSystemDefault && $0.name == "其他支出" }) {
            legacyOtherExpense.name = "其他項目"
        }

        let hasOtherIncome = existingCategories.contains(where: { $0.isIncome && $0.name == "其他項目" })
        if !hasOtherIncome,
           let legacyOtherIncome = existingCategories.first(where: { $0.isIncome && $0.isSystemDefault && $0.name == "其他收入" }) {
            legacyOtherIncome.name = "其他項目"
        }

        let existingKeys = Set(existingCategories.map { "\($0.isIncome ? "I" : "E")::\($0.name)" })

        for seed in defaultCategories {
            let key = "\(seed.isIncome ? "I" : "E")::\(seed.name)"
            guard !existingKeys.contains(key) else { continue }
            context.insert(CategoryItem(
                name: seed.name,
                icon: seed.icon,
                colorHex: seed.colorHex,
                isIncome: seed.isIncome,
                isTransport: seed.isTransport,
                sortOrder: seed.sortOrder,
                isSystemDefault: true,
                isArchived: false
            ))
        }

        // Archive legacy default "車票" from new pickers while keeping historical "車票"/"交通" records in stats.
        if let legacyTicket = existingCategories.first(where: {
            $0.name == "車票" && $0.isSystemDefault && $0.isArchived == nil
        }) {
            legacyTicket.isArchived = true
        }

        if context.hasChanges {
            try? context.save()
        }
    }

    private struct CategorySeed {
        let name: String
        let icon: String
        let colorHex: String
        let isIncome: Bool
        let isTransport: Bool
        let sortOrder: Int
    }

    private static let defaultCategories: [CategorySeed] = [
        // 交通費 (isTransport = true -> 納入每月與假1/上/假2/下季度統計)
        CategorySeed(name: "油費", icon: "fuelpump.fill", colorHex: "#EA580C", isIncome: false, isTransport: true, sortOrder: 10),
        CategorySeed(name: "台鐵", icon: "train.side.rear.car", colorHex: "#0284C7", isIncome: false, isTransport: true, sortOrder: 11),
        CategorySeed(name: "高鐵", icon: "train.side.front.car", colorHex: "#D97706", isIncome: false, isTransport: true, sortOrder: 12),
        CategorySeed(name: "捷運", icon: "tram.fill.tunnel", colorHex: "#0EA5E9", isIncome: false, isTransport: true, sortOrder: 13),
        CategorySeed(name: "輕軌", icon: "tram.fill", colorHex: "#10B981", isIncome: false, isTransport: true, sortOrder: 14),
        CategorySeed(name: "公車／客運", icon: "bus.fill", colorHex: "#3B82F6", isIncome: false, isTransport: true, sortOrder: 15),
        CategorySeed(name: "停車／過路費", icon: "parkingsign.circle.fill", colorHex: "#0EA5E9", isIncome: false, isTransport: true, sortOrder: 16),
        CategorySeed(name: "車輛保養／維修", icon: "wrench.and.screwdriver.fill", colorHex: "#64748B", isIncome: false, isTransport: true, sortOrder: 17),
        CategorySeed(name: "計程車／共享運具", icon: "car.fill", colorHex: "#F59E0B", isIncome: false, isTransport: true, sortOrder: 18),

        // 飲食
        CategorySeed(name: "早餐費", icon: "sunrise.fill", colorHex: "#F97316", isIncome: false, isTransport: false, sortOrder: 20),
        CategorySeed(name: "午餐費", icon: "sun.max.fill", colorHex: "#EAB308", isIncome: false, isTransport: false, sortOrder: 21),
        CategorySeed(name: "晚餐費", icon: "moon.stars.fill", colorHex: "#6366F1", isIncome: false, isTransport: false, sortOrder: 22),
        CategorySeed(name: "飲料費", icon: "cup.and.saucer.fill", colorHex: "#0D9488", isIncome: false, isTransport: false, sortOrder: 23),
        CategorySeed(name: "宵夜／點心", icon: "takeoutbag.and.cup.and.straw.fill", colorHex: "#EC4899", isIncome: false, isTransport: false, sortOrder: 24),
        CategorySeed(name: "聚餐／請客", icon: "fork.knife", colorHex: "#E11D48", isIncome: false, isTransport: false, sortOrder: 25),
        CategorySeed(name: "生鮮／食材", icon: "basket.fill", colorHex: "#16A34A", isIncome: false, isTransport: false, sortOrder: 26),

        // 居住／帳單
        CategorySeed(name: "電費", icon: "bolt.fill", colorHex: "#CA8A04", isIncome: false, isTransport: false, sortOrder: 30),
        CategorySeed(name: "水費／瓦斯費", icon: "drop.fill", colorHex: "#2563EB", isIncome: false, isTransport: false, sortOrder: 31),
        CategorySeed(name: "房租／住宿", icon: "house.fill", colorHex: "#7C3AED", isIncome: false, isTransport: false, sortOrder: 32),
        CategorySeed(name: "電信／網路費", icon: "wifi", colorHex: "#0891B2", isIncome: false, isTransport: false, sortOrder: 33),
        CategorySeed(name: "日用品", icon: "cart.fill", colorHex: "#4F46E5", isIncome: false, isTransport: false, sortOrder: 34),

        // 生活／其他
        CategorySeed(name: "服飾／美妝", icon: "tshirt.fill", colorHex: "#DB2777", isIncome: false, isTransport: false, sortOrder: 40),
        CategorySeed(name: "醫療／保健", icon: "cross.case.fill", colorHex: "#DC2626", isIncome: false, isTransport: false, sortOrder: 41),
        CategorySeed(name: "娛樂／訂閱", icon: "tv.fill", colorHex: "#9333EA", isIncome: false, isTransport: false, sortOrder: 42),
        CategorySeed(name: "3C／家電", icon: "laptopcomputer", colorHex: "#334155", isIncome: false, isTransport: false, sortOrder: 43),
        CategorySeed(name: "學習／書籍", icon: "book.fill", colorHex: "#2563EB", isIncome: false, isTransport: false, sortOrder: 44),
        CategorySeed(name: "社交／紅白包", icon: "gift.fill", colorHex: "#E11D48", isIncome: false, isTransport: false, sortOrder: 45),
        CategorySeed(name: "運動／健身", icon: "figure.run", colorHex: "#059669", isIncome: false, isTransport: false, sortOrder: 46),
        CategorySeed(name: "寵物", icon: "pawprint.fill", colorHex: "#D97706", isIncome: false, isTransport: false, sortOrder: 47),
        CategorySeed(name: "手續費／稅金", icon: "doc.plaintext.fill", colorHex: "#475569", isIncome: false, isTransport: false, sortOrder: 48),
        CategorySeed(name: "其他項目", icon: "ellipsis.circle.fill", colorHex: "#6B7280", isIncome: false, isTransport: false, sortOrder: 49),

        // 收入
        CategorySeed(name: "薪資／獎金", icon: "banknote.fill", colorHex: "#15803D", isIncome: true, isTransport: false, sortOrder: 100),
        CategorySeed(name: "零用錢／家補", icon: "heart.circle.fill", colorHex: "#10B981", isIncome: true, isTransport: false, sortOrder: 101),
        CategorySeed(name: "利息／投資", icon: "chart.line.uptrend.xyaxis", colorHex: "#0D9488", isIncome: true, isTransport: false, sortOrder: 102),
        CategorySeed(name: "退款／退費", icon: "arrow.uturn.backward.circle.fill", colorHex: "#0284C7", isIncome: true, isTransport: false, sortOrder: 103),
        CategorySeed(name: "發票中獎", icon: "sparkles", colorHex: "#F59E0B", isIncome: true, isTransport: false, sortOrder: 104),
        CategorySeed(name: "其他項目", icon: "plus.circle.fill", colorHex: "#16A34A", isIncome: true, isTransport: false, sortOrder: 105)
    ]
}
