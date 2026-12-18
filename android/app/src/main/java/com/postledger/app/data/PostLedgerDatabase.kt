package com.postledger.app.data

import android.content.Context
import androidx.room.Database
import androidx.room.Room
import androidx.room.RoomDatabase
import androidx.room.migration.Migration
import androidx.sqlite.db.SupportSQLiteDatabase
import com.postledger.app.service.LedgerCalculations
import kotlinx.coroutines.sync.Mutex
import kotlinx.coroutines.sync.withLock

@Database(
    entities = [
        WalletAccountEntity::class,
        CategoryItemEntity::class,
        TransactionRecordEntity::class,
        TransitCardEntity::class,
        InvoiceRecordEntity::class,
        SubscriptionRuleEntity::class
    ],
    version = 2,
    exportSchema = false
)
abstract class PostLedgerDatabase : RoomDatabase() {
    abstract fun dao(): PostLedgerDao

    companion object {
        @Volatile
        private var INSTANCE: PostLedgerDatabase? = null
        private val seedMutex = Mutex()

        /** Lossless v1 -> v2 migration adding subscription_rules without touching user data. */
        val MIGRATION_1_2 = object : Migration(1, 2) {
            override fun migrate(db: SupportSQLiteDatabase) {
                db.execSQL(
                    """
                    CREATE TABLE IF NOT EXISTS `subscription_rules` (
                        `id` TEXT NOT NULL,
                        `name` TEXT NOT NULL,
                        `amount` REAL NOT NULL,
                        `billingDay` INTEGER NOT NULL,
                        `categoryName` TEXT NOT NULL,
                        `note` TEXT NOT NULL,
                        `isEnabled` INTEGER NOT NULL,
                        `createdAtMillis` INTEGER NOT NULL,
                        PRIMARY KEY(`id`)
                    )
                    """.trimIndent()
                )
            }
        }

        fun getInstance(context: Context): PostLedgerDatabase {
            return INSTANCE ?: synchronized(this) {
                INSTANCE ?: Room.databaseBuilder(
                    context.applicationContext,
                    PostLedgerDatabase::class.java,
                    "postledger.db"
                )
                    .addMigrations(MIGRATION_1_2)
                    .fallbackToDestructiveMigration()
                    .build()
                    .also { INSTANCE = it }
            }
        }

        suspend fun seedDefaultsIfNeeded(dao: PostLedgerDao) = seedMutex.withLock {
            val existingWallets = dao.getAllWallets()
            val cashWallets = existingWallets
                .filter { it.walletType == WalletType.CASH }
                .sortedWith(compareBy<WalletAccountEntity> { it.sortOrder }.thenBy { it.createdAtMillis })
            val primaryCash = if (cashWallets.isEmpty()) {
                val created = WalletAccountEntity(
                    walletTypeRaw = WalletType.CASH.rawValue,
                    name = WalletType.CASH.displayName,
                    initialBalance = 0.0,
                    isVisibleOnDashboard = true,
                    sortOrder = 0
                )
                dao.upsertWallet(created)
                created
            } else {
                cashWallets.first()
            }

            val bankWallets = existingWallets.filter { it.walletType == WalletType.BANK }
            val primaryBank = bankWallets.firstOrNull { it.isShortcutTarget } ?: bankWallets.firstOrNull()

            // Upgrade legacy "其他支出" / "其他收入" system categories to unified "其他項目"
            val existingCategories = dao.getAllCategories().toMutableList()
            val hasOtherExpense = existingCategories.any { !it.isIncome && it.name == "其他項目" }
            if (!hasOtherExpense) {
                val idx = existingCategories.indexOfFirst { !it.isIncome && it.isSystemDefault && it.name == "其他支出" }
                if (idx >= 0) {
                    val renamed = existingCategories[idx].copy(name = "其他項目")
                    dao.upsertCategory(renamed)
                    existingCategories[idx] = renamed
                }
            }
            val hasOtherIncome = existingCategories.any { it.isIncome && it.name == "其他項目" }
            if (!hasOtherIncome) {
                val idx = existingCategories.indexOfFirst { it.isIncome && it.isSystemDefault && it.name == "其他收入" }
                if (idx >= 0) {
                    val renamed = existingCategories[idx].copy(name = "其他項目")
                    dao.upsertCategory(renamed)
                    existingCategories[idx] = renamed
                }
            }

            val existingKeys = existingCategories.map { "${if (it.isIncome) "I" else "E"}::${it.name}" }.toSet()
            val missing = defaultCategories.filter {
                "${if (it.isIncome) "I" else "E"}::${it.name}" !in existingKeys
            }
            if (missing.isNotEmpty()) {
                dao.upsertCategories(missing)
            }

            // Backfill legacy nil-walletAccountId cash/bank transactions so multi-cash remains lossless
            val allTx = dao.getAllTransactions()
            val backfilled = allTx.mapNotNull { tx ->
                if (tx.walletAccountId != null || tx.excludeFromIncomeExpense) return@mapNotNull null
                when (tx.walletType) {
                    WalletType.CASH -> tx.copy(walletAccountId = primaryCash.id, walletNameSnapshot = primaryCash.name)
                    WalletType.BANK -> primaryBank?.let {
                        tx.copy(walletAccountId = it.id, walletNameSnapshot = it.name)
                    }
                }
            }
            if (backfilled.isNotEmpty()) {
                dao.upsertTransactions(backfilled)
            }

            // Retroactively fix any legacy transfer legs if present
            val latestTx = if (backfilled.isNotEmpty()) dao.getAllTransactions() else allTx
            val migrated = LedgerCalculations.migrateLegacyTransfers(latestTx)
            if (migrated.isNotEmpty()) {
                dao.upsertTransactions(migrated)
            }
        }

        private val defaultCategories: List<CategoryItemEntity> = listOf(
            // 交通費
            CategoryItemEntity(name = "油費", iconKey = "fuel", colorHex = "#EA580C", isIncome = false, isTransport = true, sortOrder = 10),
            CategoryItemEntity(name = "台鐵", iconKey = "train", colorHex = "#0284C7", isIncome = false, isTransport = true, sortOrder = 11),
            CategoryItemEntity(name = "高鐵", iconKey = "hsr", colorHex = "#D97706", isIncome = false, isTransport = true, sortOrder = 12),
            CategoryItemEntity(name = "捷運", iconKey = "mrt", colorHex = "#0EA5E9", isIncome = false, isTransport = true, sortOrder = 13),
            CategoryItemEntity(name = "輕軌", iconKey = "tram", colorHex = "#10B981", isIncome = false, isTransport = true, sortOrder = 14),
            CategoryItemEntity(name = "公車／客運", iconKey = "bus", colorHex = "#3B82F6", isIncome = false, isTransport = true, sortOrder = 15),
            CategoryItemEntity(name = "停車／過路費", iconKey = "parking", colorHex = "#0EA5E9", isIncome = false, isTransport = true, sortOrder = 16),
            CategoryItemEntity(name = "車輛保養／維修", iconKey = "wrench", colorHex = "#64748B", isIncome = false, isTransport = true, sortOrder = 17),
            CategoryItemEntity(name = "計程車／共享運具", iconKey = "taxi", colorHex = "#F59E0B", isIncome = false, isTransport = true, sortOrder = 18),

            // 飲食
            CategoryItemEntity(name = "早餐費", iconKey = "breakfast", colorHex = "#F97316", isIncome = false, isTransport = false, sortOrder = 20),
            CategoryItemEntity(name = "午餐費", iconKey = "lunch", colorHex = "#EAB308", isIncome = false, isTransport = false, sortOrder = 21),
            CategoryItemEntity(name = "晚餐費", iconKey = "dinner", colorHex = "#6366F1", isIncome = false, isTransport = false, sortOrder = 22),
            CategoryItemEntity(name = "飲料費", iconKey = "drink", colorHex = "#0D9488", isIncome = false, isTransport = false, sortOrder = 23),
            CategoryItemEntity(name = "宵夜／點心", iconKey = "snack", colorHex = "#EC4899", isIncome = false, isTransport = false, sortOrder = 24),
            CategoryItemEntity(name = "聚餐／請客", iconKey = "dining", colorHex = "#E11D48", isIncome = false, isTransport = false, sortOrder = 25),
            CategoryItemEntity(name = "生鮮／食材", iconKey = "grocery", colorHex = "#16A34A", isIncome = false, isTransport = false, sortOrder = 26),

            // 居住／帳單
            CategoryItemEntity(name = "電費", iconKey = "bolt", colorHex = "#CA8A04", isIncome = false, isTransport = false, sortOrder = 30),
            CategoryItemEntity(name = "水費／瓦斯費", iconKey = "water", colorHex = "#2563EB", isIncome = false, isTransport = false, sortOrder = 31),
            CategoryItemEntity(name = "房租／住宿", iconKey = "home", colorHex = "#7C3AED", isIncome = false, isTransport = false, sortOrder = 32),
            CategoryItemEntity(name = "電信／網路費", iconKey = "wifi", colorHex = "#0891B2", isIncome = false, isTransport = false, sortOrder = 33),
            CategoryItemEntity(name = "日用品", iconKey = "cart", colorHex = "#4F46E5", isIncome = false, isTransport = false, sortOrder = 34),

            // 生活／其他
            CategoryItemEntity(name = "服飾／美妝", iconKey = "clothing", colorHex = "#DB2777", isIncome = false, isTransport = false, sortOrder = 40),
            CategoryItemEntity(name = "醫療／保健", iconKey = "medical", colorHex = "#DC2626", isIncome = false, isTransport = false, sortOrder = 41),
            CategoryItemEntity(name = "娛樂／訂閱", iconKey = "tv", colorHex = "#9333EA", isIncome = false, isTransport = false, sortOrder = 42),
            CategoryItemEntity(name = "3C／家電", iconKey = "device", colorHex = "#334155", isIncome = false, isTransport = false, sortOrder = 43),
            CategoryItemEntity(name = "學習／書籍", iconKey = "book", colorHex = "#2563EB", isIncome = false, isTransport = false, sortOrder = 44),
            CategoryItemEntity(name = "社交／紅白包", iconKey = "gift", colorHex = "#E11D48", isIncome = false, isTransport = false, sortOrder = 45),
            CategoryItemEntity(name = "運動／健身", iconKey = "fitness", colorHex = "#059669", isIncome = false, isTransport = false, sortOrder = 46),
            CategoryItemEntity(name = "寵物", iconKey = "pet", colorHex = "#D97706", isIncome = false, isTransport = false, sortOrder = 47),
            CategoryItemEntity(name = "手續費／稅金", iconKey = "fee", colorHex = "#475569", isIncome = false, isTransport = false, sortOrder = 48),
            CategoryItemEntity(name = "其他項目", iconKey = "other", colorHex = "#6B7280", isIncome = false, isTransport = false, sortOrder = 49),

            // 收入
            CategoryItemEntity(name = "薪資／獎金", iconKey = "salary", colorHex = "#15803D", isIncome = true, isTransport = false, sortOrder = 100),
            CategoryItemEntity(name = "零用錢／家補", iconKey = "allowance", colorHex = "#10B981", isIncome = true, isTransport = false, sortOrder = 101),
            CategoryItemEntity(name = "利息／投資", iconKey = "invest", colorHex = "#0D9488", isIncome = true, isTransport = false, sortOrder = 102),
            CategoryItemEntity(name = "退款／退費", iconKey = "refund", colorHex = "#0284C7", isIncome = true, isTransport = false, sortOrder = 103),
            CategoryItemEntity(name = "發票中獎", iconKey = "prize", colorHex = "#F59E0B", isIncome = true, isTransport = false, sortOrder = 104),
            CategoryItemEntity(name = "其他項目", iconKey = "income", colorHex = "#16A34A", isIncome = true, isTransport = false, sortOrder = 105)
        )
    }
}
