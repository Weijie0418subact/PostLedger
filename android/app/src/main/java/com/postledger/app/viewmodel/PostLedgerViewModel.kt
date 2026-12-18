package com.postledger.app.viewmodel

import android.app.Application
import android.net.Uri
import androidx.lifecycle.AndroidViewModel
import androidx.lifecycle.viewModelScope
import com.postledger.app.PostLedgerApplication
import com.postledger.app.data.AlternateAppIconOption
import com.postledger.app.data.CategoryItemEntity
import com.postledger.app.data.InvoiceRecordEntity
import com.postledger.app.data.InvoiceStatus
import com.postledger.app.data.SubscriptionRuleEntity
import com.postledger.app.data.SupportedShortcutBank
import com.postledger.app.data.TransactionKind
import com.postledger.app.data.TransactionRecordEntity
import com.postledger.app.data.TransactionSource
import com.postledger.app.data.TransitCardEntity
import com.postledger.app.data.TransitCardPresetStyle
import com.postledger.app.data.WalletAccountEntity
import com.postledger.app.data.WalletType
import com.postledger.app.service.AppIconManager
import com.postledger.app.service.AppPrefsState
import com.postledger.app.service.BankNotificationParser
import com.postledger.app.service.CurrencyFormatter
import com.postledger.app.service.DailyReminderScheduler
import com.postledger.app.service.LedgerCalculations
import com.postledger.app.service.ParsedInvoice
import com.postledger.app.service.ThemePreset
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.flow.MutableStateFlow
import kotlinx.coroutines.flow.SharingStarted
import kotlinx.coroutines.flow.StateFlow
import kotlinx.coroutines.flow.asStateFlow
import kotlinx.coroutines.flow.stateIn
import kotlinx.coroutines.launch
import kotlinx.coroutines.withContext
import java.io.File
import java.util.UUID
import kotlin.math.abs

class PostLedgerViewModel(application: Application) : AndroidViewModel(application) {
    private val app = application as PostLedgerApplication
    private val dao = app.database.dao()
    val prefs = app.preferences

    val wallets: StateFlow<List<WalletAccountEntity>> = dao.observeWallets()
        .stateIn(viewModelScope, SharingStarted.WhileSubscribed(5000), emptyList())

    val categories: StateFlow<List<CategoryItemEntity>> = dao.observeCategories()
        .stateIn(viewModelScope, SharingStarted.WhileSubscribed(5000), emptyList())

    val transactions: StateFlow<List<TransactionRecordEntity>> = dao.observeTransactions()
        .stateIn(viewModelScope, SharingStarted.WhileSubscribed(5000), emptyList())

    val transitCards: StateFlow<List<TransitCardEntity>> = dao.observeTransitCards()
        .stateIn(viewModelScope, SharingStarted.WhileSubscribed(5000), emptyList())

    val invoices: StateFlow<List<InvoiceRecordEntity>> = dao.observeInvoices()
        .stateIn(viewModelScope, SharingStarted.WhileSubscribed(5000), emptyList())

    val subscriptions: StateFlow<List<SubscriptionRuleEntity>> = dao.observeSubscriptions()
        .stateIn(viewModelScope, SharingStarted.WhileSubscribed(5000), emptyList())

    val prefsState: StateFlow<AppPrefsState> = prefs.state

    private val _toastMessage = MutableStateFlow<String?>(null)
    val toastMessage: StateFlow<String?> = _toastMessage.asStateFlow()

    fun clearToast() {
        _toastMessage.value = null
    }

    fun showMessage(msg: String) {
        _toastMessage.value = msg
    }

    // MARK: - Wallet Operations

    fun saveBank(
        existing: WalletAccountEntity?,
        name: String,
        initialBalance: Double,
        isShortcutTarget: Boolean
    ) {
        val trimmed = name.trim()
        if (trimmed.isEmpty()) return
        viewModelScope.launch {
            val all = dao.getAllWallets()
            if (isShortcutTarget) {
                val others = all.filter { it.walletType == WalletType.BANK && it.id != existing?.id && it.isShortcutTarget }
                    .map { it.copy(isShortcutTarget = false) }
                if (others.isNotEmpty()) dao.updateWallets(others)
            }
            if (existing != null) {
                dao.upsertWallet(
                    existing.copy(
                        name = trimmed,
                        initialBalance = initialBalance,
                        isVisibleOnDashboard = true,
                        isShortcutTarget = isShortcutTarget
                    )
                )
            } else {
                val nextOrder = (all.filter { it.walletType == WalletType.BANK }.maxOfOrNull { it.sortOrder } ?: -1) + 1
                dao.upsertWallet(
                    WalletAccountEntity(
                        walletTypeRaw = WalletType.BANK.rawValue,
                        name = trimmed,
                        initialBalance = initialBalance,
                        isVisibleOnDashboard = true,
                        isShortcutTarget = isShortcutTarget,
                        sortOrder = nextOrder
                    )
                )
            }
        }
    }

    fun updateWalletInitialBalance(wallet: WalletAccountEntity, newInitial: Double) {
        viewModelScope.launch {
            dao.upsertWallet(wallet.copy(initialBalance = newInitial))
        }
    }

    fun hideBank(wallet: WalletAccountEntity) {
        viewModelScope.launch {
            dao.upsertWallet(wallet.copy(isVisibleOnDashboard = false, isShortcutTarget = false))
        }
    }

    fun permanentlyDeleteBank(wallet: WalletAccountEntity) {
        viewModelScope.launch {
            dao.deleteTransactionsForWallet(wallet.id)
            dao.deleteWallet(wallet)
        }
    }

    fun saveCashWallet(existing: WalletAccountEntity?, name: String, initialBalance: Double) {
        val trimmed = name.trim()
        if (trimmed.isEmpty()) return
        viewModelScope.launch {
            if (existing != null) {
                dao.upsertWallet(
                    existing.copy(
                        name = trimmed,
                        initialBalance = initialBalance,
                        isVisibleOnDashboard = true
                    )
                )
            } else {
                val all = dao.getAllWallets()
                val nextOrder = (all.filter { it.walletType == WalletType.CASH }.maxOfOrNull { it.sortOrder } ?: -1) + 1
                dao.upsertWallet(
                    WalletAccountEntity(
                        walletTypeRaw = WalletType.CASH.rawValue,
                        name = trimmed,
                        initialBalance = initialBalance,
                        isVisibleOnDashboard = true,
                        sortOrder = nextOrder
                    )
                )
            }
        }
    }

    fun hideCashWallet(wallet: WalletAccountEntity) {
        viewModelScope.launch {
            val visibleCash = dao.getAllWallets().filter { it.walletType == WalletType.CASH && it.isVisibleOnDashboard }
            if (visibleCash.size <= 1) {
                showMessage("至少須保留一個現金袋。")
                return@launch
            }
            dao.upsertWallet(wallet.copy(isVisibleOnDashboard = false))
        }
    }

    // MARK: - Subscription Rules

    fun saveSubscription(
        existing: SubscriptionRuleEntity?,
        name: String,
        amount: Double,
        billingDay: Int,
        categoryName: String,
        note: String,
        isEnabled: Boolean
    ) {
        val trimmed = name.trim()
        if (trimmed.isEmpty() || amount <= 0.0) return
        val clampedDay = billingDay.coerceIn(1, 31)
        viewModelScope.launch {
            if (existing != null) {
                dao.upsertSubscription(
                    existing.copy(
                        name = trimmed,
                        amount = abs(amount),
                        billingDay = clampedDay,
                        categoryName = categoryName,
                        note = note.trim(),
                        isEnabled = isEnabled
                    )
                )
            } else {
                dao.upsertSubscription(
                    SubscriptionRuleEntity(
                        name = trimmed,
                        amount = abs(amount),
                        billingDay = clampedDay,
                        categoryName = categoryName,
                        note = note.trim(),
                        isEnabled = isEnabled
                    )
                )
            }
        }
    }

    fun toggleSubscription(rule: SubscriptionRuleEntity, enabled: Boolean) {
        viewModelScope.launch {
            dao.upsertSubscription(rule.copy(isEnabled = enabled))
        }
    }

    fun deleteSubscription(rule: SubscriptionRuleEntity) {
        viewModelScope.launch {
            dao.deleteSubscription(rule)
        }
    }

    fun applyReconciliation(wallet: WalletAccountEntity, currentBook: Double, actual: Double, note: String) {
        viewModelScope.launch {
            val delta = actual - currentBook
            val now = System.currentTimeMillis()
            if (abs(delta) >= 0.01) {
                dao.upsertTransaction(
                    TransactionRecordEntity(
                        walletTypeRaw = wallet.walletTypeRaw,
                        kindRaw = TransactionKind.RECONCILIATION.rawValue,
                        amount = delta,
                        dateMillis = now,
                        categoryName = "校正回歸",
                        categoryIcon = "tune",
                        isTransport = false,
                        note = note.ifBlank {
                            "帳面 ${CurrencyFormatter.format(currentBook)} → 實際 ${CurrencyFormatter.format(actual)}"
                        },
                        merchant = "${wallet.name}餘額盤點",
                        sourceRaw = TransactionSource.RECONCILIATION.rawValue,
                        actualBalanceSnapshot = actual,
                        bookBalanceSnapshot = currentBook,
                        walletAccountId = wallet.id,
                        walletNameSnapshot = wallet.name
                    )
                )
            }
            dao.upsertWallet(wallet.copy(lastReconciledAtMillis = now))
        }
    }

    // MARK: - Transactions & Transfers

    fun saveTransaction(record: TransactionRecordEntity) {
        viewModelScope.launch {
            dao.upsertTransaction(record)
        }
    }

    fun markTransactionReviewed(record: TransactionRecordEntity) {
        viewModelScope.launch {
            dao.upsertTransaction(record.copy(needsReview = false))
        }
    }

    fun deleteTransaction(record: TransactionRecordEntity) {
        viewModelScope.launch {
            if (!record.linkedInvoiceNumber.isNullOrBlank()) {
                val inv = dao.getAllInvoices().firstOrNull { it.invoiceNumber == record.linkedInvoiceNumber }
                if (inv != null) {
                    dao.upsertInvoice(
                        inv.copy(
                            statusRaw = InvoiceStatus.PENDING.rawValue,
                            importedWalletRaw = null,
                            importedWalletAccountId = null,
                            importedWalletName = null,
                            linkedTransactionId = null
                        )
                    )
                }
            }
            dao.deleteTransaction(record)
        }
    }

    fun saveTransfer(
        from: WalletAccountEntity,
        to: WalletAccountEntity,
        amount: Double,
        fee: Double,
        dateMillis: Long,
        note: String
    ) {
        if (amount <= 0.0) return
        viewModelScope.launch {
            val groupId = UUID.randomUUID().toString()
            val outTx = TransactionRecordEntity(
                walletTypeRaw = from.walletTypeRaw,
                kindRaw = TransactionKind.TRANSFER.rawValue,
                amount = -abs(amount),
                dateMillis = dateMillis,
                categoryName = "錢包互轉",
                categoryIcon = "transfer_out",
                isTransport = false,
                note = "轉至${to.name}：$note",
                merchant = "錢包互轉",
                sourceRaw = TransactionSource.MANUAL.rawValue,
                walletAccountId = from.id,
                walletNameSnapshot = from.name,
                transferGroupId = groupId
            )
            val inTx = TransactionRecordEntity(
                walletTypeRaw = to.walletTypeRaw,
                kindRaw = TransactionKind.TRANSFER.rawValue,
                amount = abs(amount),
                dateMillis = dateMillis,
                categoryName = "錢包互轉",
                categoryIcon = "transfer_in",
                isTransport = false,
                note = "來自${from.name}：$note",
                merchant = "錢包互轉",
                sourceRaw = TransactionSource.MANUAL.rawValue,
                walletAccountId = to.id,
                walletNameSnapshot = to.name,
                transferGroupId = groupId
            )
            val toInsert = mutableListOf(outTx, inTx)
            if (fee > 0.0) {
                toInsert += TransactionRecordEntity(
                    walletTypeRaw = from.walletTypeRaw,
                    kindRaw = TransactionKind.EXPENSE.rawValue,
                    amount = abs(fee),
                    dateMillis = dateMillis,
                    categoryName = "手續費／稅金",
                    categoryIcon = "fee",
                    isTransport = false,
                    note = "跨行提款／轉帳手續費（轉至${to.name}）",
                    merchant = from.name,
                    sourceRaw = TransactionSource.MANUAL.rawValue,
                    walletAccountId = from.id,
                    walletNameSnapshot = from.name,
                    transferGroupId = groupId
                )
            }
            dao.upsertTransactions(toInsert)
        }
    }

    fun deleteTransferPair(outgoing: TransactionRecordEntity) {
        viewModelScope.launch {
            val gid = outgoing.transferGroupId
            if (!gid.isNullOrBlank()) {
                dao.deleteTransferLegsByGroup(gid)
            } else {
                dao.deleteTransaction(outgoing)
            }
        }
    }

    // MARK: - Transit Cards

    fun saveTransitCard(
        existing: TransitCardEntity?,
        name: String,
        cardNickname: String,
        balance: Double,
        cardNote: String,
        presetStyle: TransitCardPresetStyle,
        customImagePath: String?
    ) {
        val trimmedName = name.trim()
        if (trimmedName.isEmpty()) return
        val trimmedNick = cardNickname.trim().ifEmpty { null }
        val now = System.currentTimeMillis()
        viewModelScope.launch {
            if (existing != null) {
                dao.upsertTransitCard(
                    existing.copy(
                        name = trimmedName,
                        cardNickname = trimmedNick,
                        balance = balance,
                        cardNote = cardNote.trim(),
                        presetStyleRaw = presetStyle.rawValue,
                        customImagePath = customImagePath,
                        updatedAtMillis = now
                    )
                )
            } else {
                val nextOrder = (transitCards.value.maxOfOrNull { it.sortOrder } ?: -1) + 1
                dao.upsertTransitCard(
                    TransitCardEntity(
                        name = trimmedName,
                        cardNickname = trimmedNick,
                        balance = balance,
                        cardNote = cardNote.trim(),
                        presetStyleRaw = presetStyle.rawValue,
                        customImagePath = customImagePath,
                        sortOrder = nextOrder,
                        createdAtMillis = now,
                        updatedAtMillis = now
                    )
                )
            }
        }
    }

    fun updateTransitCardBalance(card: TransitCardEntity, newBalance: Double) {
        viewModelScope.launch {
            dao.upsertTransitCard(card.copy(balance = newBalance, updatedAtMillis = System.currentTimeMillis()))
        }
    }

    fun deleteTransitCard(card: TransitCardEntity) {
        viewModelScope.launch {
            dao.deleteTransitCard(card)
        }
    }

    suspend fun copyImageUriToInternalStorage(uri: Uri): String? = withContext(Dispatchers.IO) {
        runCatching {
            val dir = File(app.filesDir, "transit_cards").apply { mkdirs() }
            val dst = File(dir, "card_${UUID.randomUUID()}.jpg")
            app.contentResolver.openInputStream(uri)?.use { input ->
                dst.outputStream().use { output -> input.copyTo(output) }
            }
            dst.absolutePath
        }.getOrNull()
    }

    // MARK: - Categories

    fun addCategory(name: String, iconKey: String, isIncome: Boolean, isTransport: Boolean) {
        val trimmed = name.trim()
        if (trimmed.isEmpty()) return
        viewModelScope.launch {
            val nextOrder = (categories.value.maxOfOrNull { it.sortOrder } ?: 50) + 1
            dao.upsertCategory(
                CategoryItemEntity(
                    name = trimmed,
                    iconKey = iconKey,
                    isIncome = isIncome,
                    isTransport = !isIncome && isTransport,
                    sortOrder = nextOrder,
                    isSystemDefault = false
                )
            )
        }
    }

    fun deleteCategory(item: CategoryItemEntity) {
        if (item.isSystemDefault) return
        viewModelScope.launch { dao.deleteCategory(item) }
    }

    // MARK: - Invoices

    fun insertParsedInvoices(list: List<ParsedInvoice>, onResult: (Int) -> Unit = {}) {
        viewModelScope.launch {
            val existingNos = dao.getAllInvoices().map { it.invoiceNumber }.toSet()
            var added = 0
            for (item in list) {
                if (item.invoiceNumber !in existingNos) {
                    dao.upsertInvoice(
                        InvoiceRecordEntity(
                            invoiceNumber = item.invoiceNumber,
                            dateMillis = item.dateMillis,
                            sellerName = item.sellerName,
                            amount = item.amount,
                            itemsSummary = item.itemsSummary,
                            statusRaw = InvoiceStatus.PENDING.rawValue
                        )
                    )
                    added++
                }
            }
            onResult(added)
        }
    }

    fun importInvoiceToWallet(
        invoice: InvoiceRecordEntity,
        wallet: WalletAccountEntity,
        category: CategoryItemEntity,
        resolvedCategoryName: String = category.name
    ) {
        viewModelScope.launch {
            val txId = UUID.randomUUID().toString()
            val tx = TransactionRecordEntity(
                id = txId,
                walletTypeRaw = wallet.walletTypeRaw,
                kindRaw = TransactionKind.EXPENSE.rawValue,
                amount = invoice.amount,
                dateMillis = invoice.dateMillis,
                categoryName = resolvedCategoryName,
                categoryIcon = category.iconKey,
                isTransport = category.isTransport,
                note = if (invoice.itemsSummary.isEmpty()) "發票 ${invoice.invoiceNumber}" else "${invoice.itemsSummary}（${invoice.invoiceNumber}）",
                merchant = invoice.sellerName,
                sourceRaw = TransactionSource.INVOICE.rawValue,
                linkedInvoiceNumber = invoice.invoiceNumber,
                walletAccountId = wallet.id,
                walletNameSnapshot = wallet.name
            )
            dao.upsertTransaction(tx)
            dao.upsertInvoice(
                invoice.copy(
                    statusRaw = InvoiceStatus.IMPORTED.rawValue,
                    importedWalletRaw = wallet.walletTypeRaw,
                    importedWalletAccountId = wallet.id,
                    importedWalletName = wallet.name,
                    linkedTransactionId = txId
                )
            )
        }
    }

    fun ignoreInvoice(invoice: InvoiceRecordEntity, reason: String) {
        viewModelScope.launch {
            invoice.linkedTransactionId?.let { dao.deleteTransactionById(it) }
            dao.upsertInvoice(
                invoice.copy(
                    statusRaw = InvoiceStatus.IGNORED.rawValue,
                    ignoreReason = reason,
                    importedWalletRaw = null,
                    importedWalletAccountId = null,
                    importedWalletName = null,
                    linkedTransactionId = null
                )
            )
        }
    }

    fun restoreInvoiceToPending(invoice: InvoiceRecordEntity) {
        viewModelScope.launch {
            dao.upsertInvoice(invoice.copy(statusRaw = InvoiceStatus.PENDING.rawValue, ignoreReason = ""))
        }
    }

    fun deleteInvoice(invoice: InvoiceRecordEntity) {
        viewModelScope.launch {
            invoice.linkedTransactionId?.let { dao.deleteTransactionById(it) }
            dao.deleteInvoice(invoice)
        }
    }

    // MARK: - Bank Notification Import & Deep Links

    fun importBankNotification(
        title: String?,
        body: String,
        preferredBank: SupportedShortcutBank = SupportedShortcutBank.AUTO,
        onFinished: (String) -> Unit = {}
    ) {
        viewModelScope.launch {
            val outcome = BankNotificationParser.importNotification(
                title = title,
                body = body,
                preferredBank = preferredBank,
                dao = dao
            )
            val msg = when {
                outcome == null -> "無法從通知內容解析出金額，請確認內文包含數字金額。"
                outcome.wasDuplicate -> "相同通知已在 2 分鐘內匯入過，已自動略過。"
                outcome.matchedSubscriptionName != null ->
                    "已寫入「${outcome.record.displayWalletBadge}」並自動帶入訂閱「${outcome.matchedSubscriptionName} 訂閱費」${CurrencyFormatter.format(outcome.record.amount)}（已標記待確認）"
                else -> "已寫入「${outcome.record.displayWalletBadge}」：${outcome.record.kind.displayName} ${CurrencyFormatter.format(outcome.record.amount)}（${outcome.record.categoryName}）"
            }
            onFinished(msg)
        }
    }

    fun handleDeepLink(uri: Uri) {
        if (!uri.scheme.equals("postledger", ignoreCase = true)) return
        when (uri.host?.lowercase()) {
            "import-post", "import-bank" -> {
                val title = uri.getQueryParameter("title")
                val body = uri.getQueryParameter("body") ?: uri.getQueryParameter("text") ?: ""
                val bankParam = uri.getQueryParameter("bank")?.lowercase().orEmpty()
                val bank = when (bankParam) {
                    "post", "postoffice", "郵局", "中華郵政" -> SupportedShortcutBank.POST_OFFICE
                    "ctbc", "中信", "中國信託" -> SupportedShortcutBank.CTBC
                    "sinopac", "dawho", "永豐", "永豐銀", "永豐銀行" -> SupportedShortcutBank.SINOPAC
                    else -> SupportedShortcutBank.AUTO
                }
                if (body.isBlank()) {
                    showMessage("未收到銀行推播通知內容。")
                } else {
                    importBankNotification(title, body, bank) { showMessage(it) }
                }
            }
            "add" -> {
                val amount = uri.getQueryParameter("amount")?.toDoubleOrNull() ?: return
                if (amount <= 0.0) return
                val walletType = WalletType.fromRaw(uri.getQueryParameter("wallet") ?: "cash")
                val rawKind = TransactionKind.fromRaw(uri.getQueryParameter("kind") ?: "expense")
                val kind = if (rawKind == TransactionKind.INCOME) TransactionKind.INCOME else TransactionKind.EXPENSE
                val categoryName = uri.getQueryParameter("category") ?: "其他項目"
                val note = uri.getQueryParameter("note").orEmpty()
                viewModelScope.launch {
                    val allWallets = dao.getAllWallets()
                    val target = if (walletType == WalletType.BANK) {
                        allWallets.firstOrNull { it.walletType == WalletType.BANK && it.isVisibleOnDashboard && it.isShortcutTarget }
                            ?: allWallets.firstOrNull { it.walletType == WalletType.BANK }
                    } else {
                        allWallets.filter { it.walletType == WalletType.CASH && it.isVisibleOnDashboard }
                            .sortedWith(compareBy<WalletAccountEntity> { it.sortOrder }.thenBy { it.createdAtMillis })
                            .firstOrNull()
                            ?: allWallets.firstOrNull { it.walletType == WalletType.CASH }
                    }
                    val matchedCat = dao.getAllCategories().firstOrNull { it.name == categoryName }
                    val record = TransactionRecordEntity(
                        walletTypeRaw = walletType.rawValue,
                        kindRaw = kind.rawValue,
                        amount = amount,
                        categoryName = categoryName,
                        categoryIcon = matchedCat?.iconKey ?: "tag",
                        isTransport = matchedCat?.isTransport ?: LedgerCalculations.isTransportCategoryName(categoryName),
                        note = note,
                        walletAccountId = target?.id,
                        walletNameSnapshot = target?.name
                    )
                    dao.upsertTransaction(record)
                    showMessage("已記錄 ${record.displayWalletBadge}${kind.displayName} ${CurrencyFormatter.format(amount)}")
                }
            }
        }
    }

    // MARK: - Settings / Icons / Theme / Reminder

    fun toggleHideBankBalance() {
        prefs.update { it.copy(hideBankBalance = !it.hideBankBalance) }
    }

    fun setFeaturedBank(bankId: String) {
        prefs.update { it.copy(featuredBankId = bankId) }
    }

    fun setFeaturedCash(cashId: String) {
        prefs.update { it.copy(featuredCashId = cashId) }
    }

    fun setCarrierBarcode(code: String) {
        prefs.update { it.copy(carrierBarcode = code) }
    }

    fun setDeveloperMode(enabled: Boolean) {
        prefs.update { it.copy(developerModeEnabled = enabled) }
    }

    fun setDeveloperNotes(notes: String) {
        prefs.update { it.copy(developerNotes = notes) }
    }

    fun applyThemePreset(preset: ThemePreset) {
        prefs.update {
            it.copy(
                primaryHex = preset.hex,
                buttonHex = if (it.useCustomButtonColor) it.buttonHex else preset.hex,
                bankHex = if (it.useCustomBankColor) it.bankHex else preset.hex,
                chartHex = if (it.useCustomChartColor) it.chartHex else preset.hex
            )
        }
    }

    fun resetThemeToDefault() {
        prefs.update {
            it.copy(
                primaryHex = "#157F63",
                useCustomButtonColor = false,
                buttonHex = "#157F63",
                useCustomBankColor = false,
                bankHex = "#157F63",
                useCustomCashColor = false,
                cashHex = "#D97706",
                useCustomChartColor = false,
                chartHex = "#157F63"
            )
        }
    }

    fun selectAlternateAppIcon(option: AlternateAppIconOption) {
        runCatching {
            AppIconManager.applyIcon(app, option)
            prefs.update { it.copy(activeIconKey = option.key) }
            showMessage("已切換為「${option.title}」圖示，桌面圖示將於數秒內更新。")
        }.onFailure {
            showMessage("切換圖示失敗：${it.localizedDescriptionOrMsg()}")
        }
    }

    fun updateReminder(enabled: Boolean, hour: Int, minute: Int) {
        prefs.update { it.copy(reminderEnabled = enabled, reminderHour = hour, reminderMinute = minute) }
        DailyReminderScheduler.syncSchedule(app, enabled, hour, minute)
    }

    fun sendTestReminder() {
        DailyReminderScheduler.sendImmediateTestNotification(app)
        showMessage("已發送測試記帳提醒通知。")
    }

    private fun Throwable.localizedDescriptionOrMsg(): String = localizedMessage ?: message ?: "未知錯誤"
}
