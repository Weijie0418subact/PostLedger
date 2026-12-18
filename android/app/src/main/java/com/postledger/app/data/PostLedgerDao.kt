package com.postledger.app.data

import androidx.room.Dao
import androidx.room.Delete
import androidx.room.Insert
import androidx.room.OnConflictStrategy
import androidx.room.Query
import androidx.room.Update
import kotlinx.coroutines.flow.Flow

@Dao
interface PostLedgerDao {
    // Wallets
    @Query("SELECT * FROM wallet_accounts ORDER BY sortOrder ASC, createdAtMillis ASC")
    fun observeWallets(): Flow<List<WalletAccountEntity>>

    @Query("SELECT * FROM wallet_accounts ORDER BY sortOrder ASC, createdAtMillis ASC")
    suspend fun getAllWallets(): List<WalletAccountEntity>

    @Insert(onConflict = OnConflictStrategy.REPLACE)
    suspend fun upsertWallet(wallet: WalletAccountEntity)

    @Update
    suspend fun updateWallets(wallets: List<WalletAccountEntity>)

    @Delete
    suspend fun deleteWallet(wallet: WalletAccountEntity)

    // Categories
    @Query("SELECT * FROM categories ORDER BY sortOrder ASC")
    fun observeCategories(): Flow<List<CategoryItemEntity>>

    @Query("SELECT * FROM categories ORDER BY sortOrder ASC")
    suspend fun getAllCategories(): List<CategoryItemEntity>

    @Insert(onConflict = OnConflictStrategy.REPLACE)
    suspend fun upsertCategory(category: CategoryItemEntity)

    @Insert(onConflict = OnConflictStrategy.REPLACE)
    suspend fun upsertCategories(categories: List<CategoryItemEntity>)

    @Delete
    suspend fun deleteCategory(category: CategoryItemEntity)

    // Transactions
    @Query("SELECT * FROM transactions ORDER BY dateMillis DESC")
    fun observeTransactions(): Flow<List<TransactionRecordEntity>>

    @Query("SELECT * FROM transactions ORDER BY dateMillis DESC")
    suspend fun getAllTransactions(): List<TransactionRecordEntity>

    @Query("SELECT * FROM transactions WHERE rawNotificationText = :rawText ORDER BY dateMillis DESC LIMIT 1")
    suspend fun findLatestByRawNotification(rawText: String): TransactionRecordEntity?

    @Insert(onConflict = OnConflictStrategy.REPLACE)
    suspend fun upsertTransaction(record: TransactionRecordEntity)

    @Insert(onConflict = OnConflictStrategy.REPLACE)
    suspend fun upsertTransactions(records: List<TransactionRecordEntity>)

    @Delete
    suspend fun deleteTransaction(record: TransactionRecordEntity)

    @Query("DELETE FROM transactions WHERE id = :id")
    suspend fun deleteTransactionById(id: String)

    @Query("DELETE FROM transactions WHERE walletAccountId = :walletId")
    suspend fun deleteTransactionsForWallet(walletId: String)

    @Query("DELETE FROM transactions WHERE transferGroupId = :groupId AND kindRaw = 'transfer'")
    suspend fun deleteTransferLegsByGroup(groupId: String)

    // Transit Cards
    @Query("SELECT * FROM transit_cards ORDER BY sortOrder ASC, createdAtMillis ASC")
    fun observeTransitCards(): Flow<List<TransitCardEntity>>

    @Insert(onConflict = OnConflictStrategy.REPLACE)
    suspend fun upsertTransitCard(card: TransitCardEntity)

    @Delete
    suspend fun deleteTransitCard(card: TransitCardEntity)

    // Invoices
    @Query("SELECT * FROM invoices ORDER BY dateMillis DESC")
    fun observeInvoices(): Flow<List<InvoiceRecordEntity>>

    @Query("SELECT * FROM invoices ORDER BY dateMillis DESC")
    suspend fun getAllInvoices(): List<InvoiceRecordEntity>

    @Insert(onConflict = OnConflictStrategy.REPLACE)
    suspend fun upsertInvoice(invoice: InvoiceRecordEntity)

    @Delete
    suspend fun deleteInvoice(invoice: InvoiceRecordEntity)

    // Subscription Rules (AOS 2.0.2)
    @Query("SELECT * FROM subscription_rules ORDER BY billingDay ASC, createdAtMillis ASC")
    fun observeSubscriptions(): Flow<List<SubscriptionRuleEntity>>

    @Query("SELECT * FROM subscription_rules ORDER BY billingDay ASC, createdAtMillis ASC")
    suspend fun getAllSubscriptions(): List<SubscriptionRuleEntity>

    @Insert(onConflict = OnConflictStrategy.REPLACE)
    suspend fun upsertSubscription(rule: SubscriptionRuleEntity)

    @Delete
    suspend fun deleteSubscription(rule: SubscriptionRuleEntity)
}
