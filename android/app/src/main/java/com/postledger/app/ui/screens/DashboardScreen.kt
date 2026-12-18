package com.postledger.app.ui.screens

import android.net.Uri
import androidx.activity.compose.rememberLauncherForActivityResult
import androidx.activity.result.PickVisualMediaRequest
import androidx.activity.result.contract.ActivityResultContracts
import androidx.compose.foundation.Image
import androidx.compose.foundation.background
import androidx.compose.foundation.border
import androidx.compose.foundation.clickable
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.PaddingValues
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.aspectRatio
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.layout.width
import androidx.compose.foundation.lazy.LazyColumn
import androidx.compose.foundation.pager.HorizontalPager
import androidx.compose.foundation.pager.rememberPagerState
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.foundation.text.KeyboardOptions
import androidx.compose.foundation.verticalScroll
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.filled.AccountBalance
import androidx.compose.material.icons.filled.Add
import androidx.compose.material.icons.filled.ChevronRight
import androidx.compose.material.icons.filled.CreditCard
import androidx.compose.material.icons.filled.Delete
import androidx.compose.material.icons.filled.Edit
import androidx.compose.material.icons.filled.NotificationsActive
import androidx.compose.material.icons.filled.Payments
import androidx.compose.material.icons.filled.Settings
import androidx.compose.material.icons.filled.SwapHoriz
import androidx.compose.material.icons.filled.Tune
import androidx.compose.material.icons.filled.Visibility
import androidx.compose.material.icons.filled.VisibilityOff
import androidx.compose.material.icons.filled.Wifi
import androidx.compose.material3.AlertDialog
import androidx.compose.material3.Button
import androidx.compose.material3.ButtonDefaults
import androidx.compose.material3.Card
import androidx.compose.material3.CardDefaults
import androidx.compose.material3.DropdownMenu
import androidx.compose.material3.DropdownMenuItem
import androidx.compose.material3.ExperimentalMaterial3Api
import androidx.compose.material3.FilterChip
import androidx.compose.material3.HorizontalDivider
import androidx.compose.material3.Icon
import androidx.compose.material3.IconButton
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.OutlinedButton
import androidx.compose.material3.OutlinedTextField
import androidx.compose.material3.Scaffold
import androidx.compose.material3.Surface
import androidx.compose.material3.Switch
import androidx.compose.material3.Text
import androidx.compose.material3.TextButton
import androidx.compose.material3.TopAppBar
import androidx.compose.runtime.Composable
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.collectAsState
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.rememberCoroutineScope
import androidx.compose.runtime.setValue
import androidx.compose.runtime.snapshotFlow
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.graphics.Brush
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.graphicsLayer
import androidx.compose.ui.hapticfeedback.HapticFeedbackType
import androidx.compose.ui.layout.ContentScale
import androidx.compose.ui.platform.LocalHapticFeedback
import androidx.compose.ui.res.painterResource
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.input.KeyboardType
import androidx.compose.ui.text.style.TextOverflow
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import androidx.compose.ui.util.lerp
import androidx.compose.ui.window.Dialog
import androidx.compose.ui.window.DialogProperties
import androidx.compose.ui.zIndex
import coil.compose.AsyncImage
import com.postledger.app.data.TransactionKind
import com.postledger.app.data.TransactionRecordEntity
import com.postledger.app.data.TransitCardEntity
import com.postledger.app.data.TransitCardPresetStyle
import com.postledger.app.data.WalletAccountEntity
import com.postledger.app.data.WalletType
import com.postledger.app.service.AppPrefsState
import com.postledger.app.service.CurrencyFormatter
import com.postledger.app.service.LedgerCalculations
import com.postledger.app.ui.components.DateFormatHelper
import com.postledger.app.ui.components.ReconciliationDialog
import com.postledger.app.ui.components.TransactionEditorDialog
import com.postledger.app.ui.components.TransactionRowItem
import com.postledger.app.ui.theme.parseHexColor
import com.postledger.app.viewmodel.PostLedgerViewModel
import kotlinx.coroutines.flow.distinctUntilChanged
import kotlinx.coroutines.flow.drop
import kotlinx.coroutines.launch
import java.io.File
import java.time.Instant
import java.time.LocalDate
import java.time.ZoneId
import kotlin.math.abs
import kotlin.math.absoluteValue

@OptIn(ExperimentalMaterial3Api::class)
@Composable
fun DashboardScreen(viewModel: PostLedgerViewModel) {
    val wallets by viewModel.wallets.collectAsState()
    val transitCards by viewModel.transitCards.collectAsState()
    val transactions by viewModel.transactions.collectAsState()
    val categories by viewModel.categories.collectAsState()
    val prefs by viewModel.prefsState.collectAsState()

    val primaryColor = parseHexColor(prefs.primaryHex)
    val buttonColor = parseHexColor(prefs.effectiveButtonHex)
    val bankColor = parseHexColor(prefs.effectiveBankHex)
    val cashColor = parseHexColor(prefs.effectiveCashHex, Color(0xFFD97706))

    val activeBanks = remember(wallets) {
        wallets.filter { it.walletType == WalletType.BANK && it.isVisibleOnDashboard }
            .sortedWith(compareBy<WalletAccountEntity> { it.sortOrder }.thenBy { it.createdAtMillis })
    }
    val activeCashWallets = remember(wallets) {
        wallets.filter { it.walletType == WalletType.CASH && it.isVisibleOnDashboard }
            .sortedWith(compareBy<WalletAccountEntity> { it.sortOrder }.thenBy { it.createdAtMillis })
    }
    val activeWallets = remember(activeBanks, activeCashWallets) { activeBanks + activeCashWallets }

    val totalAssets = remember(wallets, transitCards, transactions) {
        LedgerCalculations.totalAssets(wallets, transitCards, transactions)
    }
    val pendingReview = remember(transactions) { transactions.filter { it.needsReview } }
    val todayTransactions = remember(transactions) {
        val today = LocalDate.now()
        val zone = ZoneId.systemDefault()
        transactions.filter { tx ->
            tx.isVisibleInLedger &&
                Instant.ofEpochMilli(tx.dateMillis).atZone(zone).toLocalDate() == today
        }
    }

    var addMenuExpanded by remember { mutableStateOf(false) }
    var editorInitialWallet by remember { mutableStateOf<WalletAccountEntity?>(null) }
    var showNewTxDialog by remember { mutableStateOf(false) }
    var editingTransaction by remember { mutableStateOf<TransactionRecordEntity?>(null) }
    var reconcilingWallet by remember { mutableStateOf<WalletAccountEntity?>(null) }
    var editingInitialBalanceWallet by remember { mutableStateOf<WalletAccountEntity?>(null) }
    var showTransferDialog by remember { mutableStateOf(false) }
    var balanceEditingCard by remember { mutableStateOf<TransitCardEntity?>(null) }
    var editingTransitCard by remember { mutableStateOf<TransitCardEntity?>(null) }
    var showAddTransitCard by remember { mutableStateOf(false) }
    var showTransitOverview by remember { mutableStateOf(false) }

    Scaffold(
        topBar = {
            TopAppBar(
                title = { Text("郵袋記帳", fontWeight = FontWeight.Bold) },
                actions = {
                    Box {
                        IconButton(onClick = { addMenuExpanded = true }) {
                            Icon(Icons.Default.Add, contentDescription = "新增", tint = buttonColor)
                        }
                        DropdownMenu(expanded = addMenuExpanded, onDismissRequest = { addMenuExpanded = false }) {
                            activeCashWallets.forEach { cash ->
                                DropdownMenuItem(
                                    text = { Text("記一筆「${cash.name}」") },
                                    onClick = {
                                        addMenuExpanded = false
                                        editorInitialWallet = cash
                                        showNewTxDialog = true
                                    }
                                )
                            }
                            activeBanks.forEach { bank ->
                                DropdownMenuItem(
                                    text = { Text("記一筆「${bank.name}」") },
                                    onClick = {
                                        addMenuExpanded = false
                                        editorInitialWallet = bank
                                        showNewTxDialog = true
                                    }
                                )
                            }
                            if (activeWallets.size >= 2) {
                                HorizontalDivider()
                                DropdownMenuItem(
                                    text = { Text("提款／錢包互轉") },
                                    onClick = {
                                        addMenuExpanded = false
                                        showTransferDialog = true
                                    }
                                )
                            }
                        }
                    }
                }
            )
        }
    ) { padding ->
        LazyColumn(
            modifier = Modifier
                .fillMaxSize()
                .padding(padding),
            contentPadding = PaddingValues(16.dp),
            verticalArrangement = Arrangement.spacedBy(14.dp)
        ) {
            // 1. Total Assets Hero Card
            item {
                val displayedTotal = if (prefs.hideBankBalance) {
                    totalAssets.cashTotal + totalAssets.transitTotal
                } else totalAssets.total

                Box(
                    modifier = Modifier
                        .fillMaxWidth()
                        .clip(RoundedCornerShape(20.dp))
                        .background(
                            Brush.linearGradient(
                                listOf(primaryColor, primaryColor.copy(alpha = 0.78f))
                            )
                        )
                        .padding(18.dp)
                ) {
                    Column(verticalArrangement = Arrangement.spacedBy(12.dp)) {
                        Row(
                            modifier = Modifier.fillMaxWidth(),
                            horizontalArrangement = Arrangement.SpaceBetween,
                            verticalAlignment = Alignment.CenterVertically
                        ) {
                            Text(
                                text = if (prefs.hideBankBalance) "總資產 (不含銀行資產)" else "總資產",
                                color = Color.White.copy(alpha = 0.92f),
                                fontWeight = FontWeight.SemiBold,
                                style = MaterialTheme.typography.bodyMedium
                            )
                            Text(
                                text = if (prefs.hideBankBalance) "${activeCashWallets.size} 現金袋・${transitCards.size} 票證（已隱藏銀行）"
                                else "含 ${activeBanks.size} 銀行・${activeCashWallets.size} 現金袋・${transitCards.size} 票證",
                                color = Color.White.copy(alpha = 0.80f),
                                fontSize = 11.sp
                            )
                        }

                        Text(
                            text = CurrencyFormatter.format(displayedTotal),
                            color = Color.White,
                            fontSize = 32.sp,
                            fontWeight = FontWeight.Bold
                        )

                        Row(modifier = Modifier.fillMaxWidth(), horizontalArrangement = Arrangement.spacedBy(10.dp)) {
                            HeroAssetCol(
                                title = "銀行合計",
                                value = if (prefs.hideBankBalance) "已隱藏" else CurrencyFormatter.format(totalAssets.bankTotal),
                                modifier = Modifier.weight(1f)
                            )
                            HeroAssetCol(
                                title = "現金餘額",
                                value = CurrencyFormatter.format(totalAssets.cashTotal),
                                modifier = Modifier.weight(1f)
                            )
                            HeroAssetCol(
                                title = "電子票證",
                                value = CurrencyFormatter.format(totalAssets.transitTotal),
                                modifier = Modifier.weight(1f)
                            )
                        }
                    }
                }
            }

            // Pending Bank Review Banner
            if (pendingReview.isNotEmpty()) {
                item {
                    val first = pendingReview.first()
                    Card(
                        colors = CardDefaults.cardColors(containerColor = Color(0xFFF97316).copy(alpha = 0.14f)),
                        shape = RoundedCornerShape(16.dp),
                        onClick = { editingTransaction = first }
                    ) {
                        Column(Modifier.padding(14.dp), verticalArrangement = Arrangement.spacedBy(6.dp)) {
                            Row(verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(6.dp)) {
                                Icon(Icons.Default.NotificationsActive, null, tint = Color(0xFFEA580C), modifier = Modifier.size(18.dp))
                                Text(
                                    "有 ${pendingReview.size} 筆銀行／訂閱扣款待確認",
                                    fontWeight = FontWeight.Bold,
                                    color = Color(0xFFEA580C),
                                    style = MaterialTheme.typography.bodyMedium
                                )
                            }
                            Row(
                                modifier = Modifier.fillMaxWidth(),
                                horizontalArrangement = Arrangement.SpaceBetween,
                                verticalAlignment = Alignment.CenterVertically
                            ) {
                                Text(
                                    "${first.merchant} ・ ${first.categoryName}",
                                    style = MaterialTheme.typography.bodySmall,
                                    maxLines = 1,
                                    overflow = TextOverflow.Ellipsis,
                                    modifier = Modifier.weight(1f)
                                )
                                Text(
                                    CurrencyFormatter.format(first.signedImpact, showSign = true),
                                    fontWeight = FontWeight.Bold,
                                    style = MaterialTheme.typography.bodyMedium
                                )
                            }
                        }
                    }
                }
            }

            // 2. Swipeable Bank Accounts Carousel (with subtle haptic feedback)
            if (activeBanks.isNotEmpty()) {
                item {
                    SwipeableWalletCarouselSection(
                        groupWallets = activeBanks,
                        savedFeaturedId = prefs.featuredBankId,
                        accent = bankColor,
                        buttonColor = if (prefs.useCustomButtonColor) buttonColor else bankColor,
                        transactions = transactions,
                        allWallets = wallets,
                        hideBankBalance = prefs.hideBankBalance,
                        onToggleHideBank = { viewModel.toggleHideBankBalance() },
                        onFeaturedChanged = { viewModel.setFeaturedBank(it.id) },
                        onQuickAdd = { target ->
                            editorInitialWallet = target
                            showNewTxDialog = true
                        },
                        onReconcile = { reconcilingWallet = it },
                        onEditInitial = { editingInitialBalanceWallet = it }
                    )
                }
            }

            // 3. Swipeable Multi-Cash Wallets Carousel (with subtle haptic feedback)
            if (activeCashWallets.isNotEmpty()) {
                item {
                    SwipeableWalletCarouselSection(
                        groupWallets = activeCashWallets,
                        savedFeaturedId = prefs.featuredCashId,
                        accent = cashColor,
                        buttonColor = if (prefs.useCustomButtonColor) buttonColor else cashColor,
                        transactions = transactions,
                        allWallets = wallets,
                        hideBankBalance = false,
                        onToggleHideBank = {},
                        onFeaturedChanged = { viewModel.setFeaturedCash(it.id) },
                        onQuickAdd = { target ->
                            editorInitialWallet = target
                            showNewTxDialog = true
                        },
                        onReconcile = { reconcilingWallet = it },
                        onEditInitial = { editingInitialBalanceWallet = it }
                    )
                }
            }

            // 4. iOS 27-Style Electronic Transit Cards Carousel
            if (transitCards.isNotEmpty()) {
                item {
                    Column(verticalArrangement = Arrangement.spacedBy(8.dp)) {
                        Row(
                            modifier = Modifier.fillMaxWidth(),
                            horizontalArrangement = Arrangement.SpaceBetween,
                            verticalAlignment = Alignment.CenterVertically
                        ) {
                            Row(verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(6.dp)) {
                                Icon(Icons.Default.CreditCard, null, modifier = Modifier.size(18.dp))
                                Text("悠遊卡／電子票證", style = MaterialTheme.typography.titleMedium, fontWeight = FontWeight.Bold)
                            }
                            Row(
                                verticalAlignment = Alignment.CenterVertically,
                                modifier = Modifier.clickable { showTransitOverview = true }
                            ) {
                                Text(
                                    "共 ${transitCards.size} 張・合計 ${CurrencyFormatter.format(totalAssets.transitTotal)}",
                                    style = MaterialTheme.typography.labelMedium,
                                    color = primaryColor
                                )
                                Icon(Icons.Default.ChevronRight, null, tint = primaryColor, modifier = Modifier.size(16.dp))
                            }
                        }

                        TransitCardCarouselStage(
                            cards = transitCards,
                            onTapBalanceEdit = { balanceEditingCard = it },
                            onTapRename = { editingTransitCard = it },
                            onTapManageAll = { showTransitOverview = true }
                        )
                    }
                }
            }

            // 5. Wallet Transfer Card (available whenever >= 2 wallets exist, including multi-cash)
            if (activeWallets.size >= 2) {
                item {
                    Card(
                        shape = RoundedCornerShape(16.dp),
                        colors = CardDefaults.cardColors(containerColor = MaterialTheme.colorScheme.surface),
                        onClick = { showTransferDialog = true }
                    ) {
                        Row(
                            modifier = Modifier
                                .fillMaxWidth()
                                .padding(14.dp),
                            verticalAlignment = Alignment.CenterVertically
                        ) {
                            Icon(Icons.Default.SwapHoriz, null, tint = buttonColor, modifier = Modifier.size(28.dp))
                            Spacer(Modifier.width(12.dp))
                            Column(modifier = Modifier.weight(1f)) {
                                Text("提款／錢包互轉", fontWeight = FontWeight.SemiBold, style = MaterialTheme.typography.bodyMedium)
                                Text(
                                    "同步調整錢包餘額，僅手續費計入收支明細（預設 NT$ 5）",
                                    style = MaterialTheme.typography.bodySmall,
                                    color = MaterialTheme.colorScheme.onSurfaceVariant
                                )
                            }
                            Icon(Icons.Default.ChevronRight, null, tint = MaterialTheme.colorScheme.onSurfaceVariant)
                        }
                    }
                }
            }

            // 6. Today's Transactions
            item {
                Column(verticalArrangement = Arrangement.spacedBy(8.dp)) {
                    Row(
                        modifier = Modifier.fillMaxWidth(),
                        horizontalArrangement = Arrangement.SpaceBetween,
                        verticalAlignment = Alignment.CenterVertically
                    ) {
                        Text("今日消費與異動", style = MaterialTheme.typography.titleMedium, fontWeight = FontWeight.Bold)
                        Text("${todayTransactions.size} 筆", style = MaterialTheme.typography.bodySmall, color = MaterialTheme.colorScheme.onSurfaceVariant)
                    }

                    Card(
                        shape = RoundedCornerShape(16.dp),
                        colors = CardDefaults.cardColors(containerColor = MaterialTheme.colorScheme.surface)
                    ) {
                        if (todayTransactions.isEmpty()) {
                            Column(
                                modifier = Modifier
                                    .fillMaxWidth()
                                    .padding(vertical = 24.dp, horizontal = 16.dp),
                                horizontalAlignment = Alignment.CenterHorizontally,
                                verticalArrangement = Arrangement.spacedBy(4.dp)
                            ) {
                                Text("今天尚未新增任何紀錄", color = MaterialTheme.colorScheme.onSurfaceVariant)
                                Text(
                                    "每晚 21:00 會推播提醒您核對本日消費",
                                    style = MaterialTheme.typography.bodySmall,
                                    color = MaterialTheme.colorScheme.onSurfaceVariant.copy(alpha = 0.7f)
                                )
                            }
                        } else {
                            Column {
                                todayTransactions.forEachIndexed { idx, rec ->
                                    TransactionRowItem(
                                        record = rec,
                                        prefs = prefs,
                                        onClick = { editingTransaction = rec }
                                    )
                                    if (idx < todayTransactions.lastIndex) {
                                        HorizontalDivider(modifier = Modifier.padding(start = 64.dp))
                                    }
                                }
                            }
                        }
                    }
                }
            }
        }
    }

    // Dialogs
    if (showNewTxDialog) {
        TransactionEditorDialog(
            existing = null,
            initialWallet = editorInitialWallet,
            activeWallets = activeWallets,
            categories = categories,
            prefs = prefs,
            onDismiss = { showNewTxDialog = false },
            onSave = { viewModel.saveTransaction(it) }
        )
    }

    editingTransaction?.let { rec ->
        TransactionEditorDialog(
            existing = rec,
            initialWallet = null,
            activeWallets = activeWallets,
            categories = categories,
            prefs = prefs,
            onDismiss = { editingTransaction = null },
            onSave = { viewModel.saveTransaction(it) },
            onDelete = { viewModel.deleteTransaction(it) }
        )
    }

    reconcilingWallet?.let { wallet ->
        val book = LedgerCalculations.balance(wallet, transactions, wallets)
        ReconciliationDialog(
            wallet = wallet,
            currentBookBalance = book,
            prefs = prefs,
            onDismiss = { reconcilingWallet = null },
            onConfirm = { actual, note -> viewModel.applyReconciliation(wallet, book, actual, note) }
        )
    }

    editingInitialBalanceWallet?.let { wallet ->
        var text by remember(wallet.id) { mutableStateOf("%.0f".format(wallet.initialBalance)) }
        AlertDialog(
            onDismissRequest = { editingInitialBalanceWallet = null },
            title = { Text("設定「${wallet.name}」初始餘額") },
            text = {
                OutlinedTextField(
                    value = text,
                    onValueChange = { text = it },
                    label = { Text("起始基準餘額 (NT$)") },
                    keyboardOptions = KeyboardOptions(keyboardType = KeyboardType.Decimal),
                    singleLine = true,
                    modifier = Modifier.fillMaxWidth()
                )
            },
            confirmButton = {
                Button(
                    onClick = {
                        text.replace(",", "").toDoubleOrNull()?.let { viewModel.updateWalletInitialBalance(wallet, it) }
                        editingInitialBalanceWallet = null
                    },
                    colors = ButtonDefaults.buttonColors(containerColor = buttonColor)
                ) { Text("儲存") }
            },
            dismissButton = {
                TextButton(onClick = { editingInitialBalanceWallet = null }) { Text("取消") }
            }
        )
    }

    if (showTransferDialog && activeWallets.size >= 2) {
        WalletTransferDialog(
            availableWallets = activeWallets,
            allTransactions = transactions,
            prefs = prefs,
            onDismiss = { showTransferDialog = false },
            onConfirmTransfer = { from, to, amount, fee, note ->
                viewModel.saveTransfer(from, to, amount, fee, System.currentTimeMillis(), note)
            },
            onDeleteTransfer = { viewModel.deleteTransferPair(it) }
        )
    }

    balanceEditingCard?.let { card ->
        TransitCardBalanceDialog(
            card = card,
            prefs = prefs,
            onDismiss = { balanceEditingCard = null },
            onSaveBalance = { viewModel.updateTransitCardBalance(card, it) }
        )
    }

    editingTransitCard?.let { card ->
        TransitCardEditorDialog(
            existing = card,
            viewModel = viewModel,
            prefs = prefs,
            onDismiss = { editingTransitCard = null }
        )
    }

    if (showAddTransitCard) {
        TransitCardEditorDialog(
            existing = null,
            viewModel = viewModel,
            prefs = prefs,
            onDismiss = { showAddTransitCard = false }
        )
    }

    if (showTransitOverview) {
        TransitCardsOverviewDialog(
            cards = transitCards,
            prefs = prefs,
            onDismiss = { showTransitOverview = false },
            onAddCard = { showAddTransitCard = true },
            onEditBalance = { balanceEditingCard = it },
            onEditCard = { editingTransitCard = it }
        )
    }
}

@Composable
private fun HeroAssetCol(title: String, value: String, modifier: Modifier = Modifier) {
    Column(modifier = modifier, verticalArrangement = Arrangement.spacedBy(2.dp)) {
        Text(title, color = Color.White.copy(alpha = 0.80f), fontSize = 11.sp)
        Text(value, color = Color.White, fontWeight = FontWeight.Bold, fontSize = 13.sp, maxLines = 1, overflow = TextOverflow.Ellipsis)
    }
}

@Composable
private fun SwipeableWalletCarouselSection(
    groupWallets: List<WalletAccountEntity>,
    savedFeaturedId: String,
    accent: Color,
    buttonColor: Color,
    transactions: List<TransactionRecordEntity>,
    allWallets: List<WalletAccountEntity>,
    hideBankBalance: Boolean,
    onToggleHideBank: () -> Unit,
    onFeaturedChanged: (WalletAccountEntity) -> Unit,
    onQuickAdd: (WalletAccountEntity) -> Unit,
    onReconcile: (WalletAccountEntity) -> Unit,
    onEditInitial: (WalletAccountEntity) -> Unit
) {
    if (groupWallets.size <= 1) {
        val single = groupWallets.firstOrNull() ?: return
        WalletDashboardCard(
            wallet = single,
            accent = accent,
            buttonColor = buttonColor,
            transactions = transactions,
            allWallets = allWallets,
            siblingWallets = groupWallets,
            cardIndex = 1,
            hideBankBalance = hideBankBalance,
            onToggleHideBank = onToggleHideBank,
            onSelectSibling = {},
            onQuickAdd = { onQuickAdd(single) },
            onReconcile = { onReconcile(single) },
            onEditInitial = { onEditInitial(single) }
        )
        return
    }

    val initialPage = remember(groupWallets.map { it.id }) {
        val idx = groupWallets.indexOfFirst { it.id == savedFeaturedId }
        if (idx >= 0) idx else 0
    }
    val pagerState = rememberPagerState(initialPage = initialPage, pageCount = { groupWallets.size })
    val scope = rememberCoroutineScope()
    val haptic = LocalHapticFeedback.current

    LaunchedEffect(pagerState, groupWallets) {
        snapshotFlow { pagerState.currentPage }
            .distinctUntilChanged()
            .drop(1)
            .collect { page ->
                haptic.performHapticFeedback(HapticFeedbackType.TextHandleMove)
                groupWallets.getOrNull(page)?.let { onFeaturedChanged(it) }
            }
    }

    Column(
        horizontalAlignment = Alignment.CenterHorizontally,
        verticalArrangement = Arrangement.spacedBy(8.dp)
    ) {
        HorizontalPager(
            state = pagerState,
            pageSpacing = 12.dp,
            modifier = Modifier.fillMaxWidth()
        ) { page ->
            val wallet = groupWallets.getOrNull(page) ?: return@HorizontalPager
            WalletDashboardCard(
                wallet = wallet,
                accent = accent,
                buttonColor = buttonColor,
                transactions = transactions,
                allWallets = allWallets,
                siblingWallets = groupWallets,
                cardIndex = page + 1,
                hideBankBalance = hideBankBalance,
                onToggleHideBank = onToggleHideBank,
                onSelectSibling = { target ->
                    val targetIdx = groupWallets.indexOfFirst { it.id == target.id }
                    if (targetIdx >= 0) {
                        scope.launch { pagerState.animateScrollToPage(targetIdx) }
                    }
                },
                onQuickAdd = { onQuickAdd(wallet) },
                onReconcile = { onReconcile(wallet) },
                onEditInitial = { onEditInitial(wallet) }
            )
        }

        Row(
            horizontalArrangement = Arrangement.spacedBy(6.dp),
            verticalAlignment = Alignment.CenterVertically
        ) {
            groupWallets.forEachIndexed { idx, _ ->
                val isCurrent = idx == pagerState.currentPage
                Box(
                    modifier = Modifier
                        .height(6.dp)
                        .width(if (isCurrent) 18.dp else 6.dp)
                        .clip(CircleShape)
                        .background(if (isCurrent) accent else MaterialTheme.colorScheme.onSurfaceVariant.copy(alpha = 0.28f))
                        .clickable { scope.launch { pagerState.animateScrollToPage(idx) } }
                )
            }
        }
    }
}

@Composable
private fun WalletDashboardCard(
    wallet: WalletAccountEntity,
    accent: Color,
    buttonColor: Color,
    transactions: List<TransactionRecordEntity>,
    allWallets: List<WalletAccountEntity>,
    siblingWallets: List<WalletAccountEntity>,
    cardIndex: Int,
    hideBankBalance: Boolean,
    onToggleHideBank: () -> Unit,
    onSelectSibling: (WalletAccountEntity) -> Unit,
    onQuickAdd: () -> Unit,
    onReconcile: () -> Unit,
    onEditInitial: () -> Unit
) {
    val stats = remember(wallet, transactions, allWallets) {
        LedgerCalculations.summary(wallet, transactions, allWallets)
    }
    val isMasked = wallet.walletType == WalletType.BANK && hideBankBalance
    var gearExpanded by remember { mutableStateOf(false) }

    Card(
        shape = RoundedCornerShape(18.dp),
        colors = CardDefaults.cardColors(containerColor = MaterialTheme.colorScheme.surface)
    ) {
        Column(Modifier.padding(16.dp), verticalArrangement = Arrangement.spacedBy(12.dp)) {
            Row(
                modifier = Modifier.fillMaxWidth(),
                horizontalArrangement = Arrangement.SpaceBetween,
                verticalAlignment = Alignment.CenterVertically
            ) {
                Row(verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(6.dp)) {
                    Icon(
                        imageVector = if (wallet.walletType == WalletType.BANK) Icons.Default.AccountBalance else Icons.Default.Payments,
                        contentDescription = null,
                        tint = accent,
                        modifier = Modifier.size(20.dp)
                    )
                    Text(wallet.name, fontWeight = FontWeight.Bold, color = accent, style = MaterialTheme.typography.titleMedium)
                }
                Text(
                    text = when {
                        siblingWallets.size > 1 -> "$cardIndex/${siblingWallets.size} ・ 左右滑動"
                        wallet.walletType == WalletType.BANK -> if (wallet.isShortcutTarget) "通知預設＋手動" else "銀行帳戶"
                        else -> "獨立現金袋"
                    },
                    fontSize = 11.sp,
                    fontWeight = FontWeight.SemiBold,
                    color = accent,
                    modifier = Modifier
                        .clip(CircleShape)
                        .background(accent.copy(alpha = 0.12f))
                        .padding(horizontal = 8.dp, vertical = 3.dp)
                )
            }

            Column(verticalArrangement = Arrangement.spacedBy(2.dp)) {
                Row(verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(4.dp)) {
                    Text("目前帳面餘額", style = MaterialTheme.typography.bodySmall, color = MaterialTheme.colorScheme.onSurfaceVariant)
                    if (wallet.walletType == WalletType.BANK) {
                        Icon(
                            imageVector = if (hideBankBalance) Icons.Default.VisibilityOff else Icons.Default.Visibility,
                            contentDescription = "隱藏或顯示餘額",
                            tint = MaterialTheme.colorScheme.onSurfaceVariant,
                            modifier = Modifier
                                .size(18.dp)
                                .clickable(onClick = onToggleHideBank)
                        )
                    }
                }
                Text(
                    text = if (isMasked) "NT$ ••••••" else CurrencyFormatter.format(stats.currentBalance),
                    fontSize = 28.sp,
                    fontWeight = FontWeight.Bold
                )
            }

            Row(modifier = Modifier.fillMaxWidth(), horizontalArrangement = Arrangement.SpaceBetween) {
                Column {
                    Text("本月收入", fontSize = 11.sp, color = MaterialTheme.colorScheme.onSurfaceVariant)
                    Text(
                        if (isMasked) "••••" else CurrencyFormatter.format(stats.monthlyIncome),
                        color = Color(0xFF16A34A),
                        fontWeight = FontWeight.SemiBold,
                        style = MaterialTheme.typography.bodyMedium
                    )
                }
                Column {
                    Text("本月支出", fontSize = 11.sp, color = MaterialTheme.colorScheme.onSurfaceVariant)
                    Text(
                        if (isMasked) "••••" else CurrencyFormatter.format(stats.monthlyExpense),
                        color = Color(0xFFDC2626),
                        fontWeight = FontWeight.SemiBold,
                        style = MaterialTheme.typography.bodyMedium
                    )
                }
                Column {
                    Text("累計校正", fontSize = 11.sp, color = MaterialTheme.colorScheme.onSurfaceVariant)
                    Text(
                        if (isMasked) "••••" else CurrencyFormatter.format(stats.totalReconciliationAdjustment, showSign = true),
                        color = MaterialTheme.colorScheme.onSurfaceVariant,
                        fontWeight = FontWeight.SemiBold,
                        style = MaterialTheme.typography.bodyMedium
                    )
                }
            }

            Row(modifier = Modifier.fillMaxWidth(), horizontalArrangement = Arrangement.spacedBy(8.dp)) {
                Button(
                    onClick = onQuickAdd,
                    colors = ButtonDefaults.buttonColors(containerColor = buttonColor),
                    modifier = Modifier.weight(1f)
                ) {
                    Icon(Icons.Default.Add, null, modifier = Modifier.size(16.dp))
                    Spacer(Modifier.width(4.dp))
                    Text("記一筆")
                }

                OutlinedButton(
                    onClick = onReconcile,
                    modifier = Modifier.weight(1f)
                ) {
                    Icon(Icons.Default.Tune, null, modifier = Modifier.size(16.dp))
                    Spacer(Modifier.width(4.dp))
                    Text("校正回歸")
                }

                Box {
                    OutlinedButton(
                        onClick = {
                            if (siblingWallets.size > 1) {
                                gearExpanded = true
                            } else {
                                onEditInitial()
                            }
                        },
                        contentPadding = PaddingValues(horizontal = 10.dp)
                    ) {
                        Icon(Icons.Default.Settings, null, modifier = Modifier.size(18.dp))
                    }
                    DropdownMenu(expanded = gearExpanded, onDismissRequest = { gearExpanded = false }) {
                        siblingWallets.forEach { sibling ->
                            DropdownMenuItem(
                                text = { Text((if (sibling.id == wallet.id) "✓ " else "") + sibling.name) },
                                onClick = {
                                    gearExpanded = false
                                    onSelectSibling(sibling)
                                }
                            )
                        }
                        HorizontalDivider()
                        DropdownMenuItem(
                            text = { Text("設定「${wallet.name}」初始餘額") },
                            onClick = {
                                gearExpanded = false
                                onEditInitial()
                            }
                        )
                    }
                }
            }
        }
    }
}

@Composable
private fun TransitCardCarouselStage(
    cards: List<TransitCardEntity>,
    onTapBalanceEdit: (TransitCardEntity) -> Unit,
    onTapRename: (TransitCardEntity) -> Unit,
    onTapManageAll: () -> Unit
) {
    val initialIndex = remember(cards.size) {
        val top = cards.indices.maxByOrNull { cards[it].balance } ?: 0
        top.coerceIn(0, (cards.size - 1).coerceAtLeast(0))
    }
    val pagerState = rememberPagerState(initialPage = initialIndex, pageCount = { cards.size })
    val scope = rememberCoroutineScope()
    val haptic = LocalHapticFeedback.current
    val activeCard = cards.getOrNull(pagerState.currentPage) ?: cards.first()

    LaunchedEffect(pagerState) {
        snapshotFlow { pagerState.currentPage }
            .distinctUntilChanged()
            .drop(1)
            .collect {
                haptic.performHapticFeedback(HapticFeedbackType.TextHandleMove)
            }
    }

    Box(
        modifier = Modifier
            .fillMaxWidth()
            .clip(RoundedCornerShape(22.dp))
            .background(
                Brush.verticalGradient(
                    listOf(Color(0xFF171A21), Color(0xFF21242E))
                )
            )
            .padding(vertical = 16.dp)
    ) {
        Column(
            modifier = Modifier.fillMaxWidth(),
            horizontalAlignment = Alignment.CenterHorizontally,
            verticalArrangement = Arrangement.spacedBy(12.dp)
        ) {
            // Top centered "悠遊卡-[卡片名稱]" + balance
            Column(horizontalAlignment = Alignment.CenterHorizontally, verticalArrangement = Arrangement.spacedBy(3.dp)) {
                Row(
                    verticalAlignment = Alignment.CenterVertically,
                    horizontalArrangement = Arrangement.spacedBy(5.dp),
                    modifier = Modifier.clickable { onTapRename(activeCard) }
                ) {
                    Text(
                        text = activeCard.displayTitle,
                        color = Color.White.copy(alpha = 0.92f),
                        fontWeight = FontWeight.SemiBold,
                        style = MaterialTheme.typography.titleSmall
                    )
                    Icon(
                        Icons.Default.Edit,
                        contentDescription = "編輯卡片名稱",
                        tint = Color.White.copy(alpha = 0.55f),
                        modifier = Modifier.size(14.dp)
                    )
                }
                if (activeCard.secondaryNote.isNotEmpty()) {
                    Text(
                        text = activeCard.secondaryNote,
                        color = Color.White.copy(alpha = 0.60f),
                        fontSize = 11.sp
                    )
                }
                Text(
                    text = CurrencyFormatter.format(activeCard.balance),
                    color = Color.White,
                    fontSize = 30.sp,
                    fontWeight = FontWeight.Bold
                )
            }

            // 3D Overlapping HorizontalPager (positive spacing + graphicsLayer pull for smooth snap & overlap)
            HorizontalPager(
                state = pagerState,
                contentPadding = PaddingValues(horizontal = 56.dp),
                pageSpacing = 0.dp,
                modifier = Modifier.fillMaxWidth()
            ) { page ->
                val card = cards[page]
                val signedOffset = ((pagerState.currentPage - page) + pagerState.currentPageOffsetFraction).coerceIn(-2f, 2f)
                val pageOffset = signedOffset.absoluteValue.coerceIn(0f, 1.5f)
                val scale = lerp(1.0f, 0.84f, pageOffset.coerceAtMost(1f))
                val alphaVal = lerp(1.0f, 0.52f, pageOffset.coerceAtMost(1f))

                Box(
                    modifier = Modifier
                        .zIndex(10f - pageOffset)
                        .graphicsLayer {
                            scaleX = scale
                            scaleY = scale
                            alpha = alphaVal
                            translationX = signedOffset * size.width * 0.28f
                            rotationY = signedOffset * 10f
                        }
                        .fillMaxWidth()
                        .aspectRatio(1.585f)
                        .clip(RoundedCornerShape(16.dp))
                        .border(
                            1.dp,
                            Color.White.copy(alpha = if (page == pagerState.currentPage) 0.28f else 0.10f),
                            RoundedCornerShape(16.dp)
                        )
                        .clickable {
                            if (page == pagerState.currentPage) {
                                onTapBalanceEdit(card)
                            } else {
                                scope.launch { pagerState.animateScrollToPage(page) }
                            }
                        }
                ) {
                    TransitCardArtwork(card = card, modifier = Modifier.fillMaxSize())
                    Box(
                        modifier = Modifier
                            .fillMaxSize()
                            .background(
                                Brush.verticalGradient(
                                    listOf(Color.Black.copy(alpha = 0.08f), Color.Black.copy(alpha = 0.20f), Color.Black.copy(alpha = 0.68f))
                                )
                            )
                    )
                    Column(
                        modifier = Modifier
                            .fillMaxSize()
                            .padding(10.dp),
                        verticalArrangement = Arrangement.SpaceBetween
                    ) {
                        Row(modifier = Modifier.fillMaxWidth(), horizontalArrangement = Arrangement.SpaceBetween) {
                            Icon(Icons.Default.Wifi, null, tint = Color.White.copy(alpha = 0.8f), modifier = Modifier.size(16.dp))
                            if (card.secondaryNote.isNotEmpty()) {
                                Text(
                                    card.secondaryNote,
                                    color = Color.White,
                                    fontSize = 10.sp,
                                    modifier = Modifier
                                        .clip(CircleShape)
                                        .background(Color.Black.copy(alpha = 0.38f))
                                        .padding(horizontal = 6.dp, vertical = 2.dp)
                                )
                            }
                        }
                        Row(
                            modifier = Modifier.fillMaxWidth(),
                            horizontalArrangement = Arrangement.SpaceBetween,
                            verticalAlignment = Alignment.CenterVertically
                        ) {
                            Text(
                                card.displayTitle,
                                color = Color.White,
                                fontSize = 12.sp,
                                fontWeight = FontWeight.Bold,
                                maxLines = 1,
                                overflow = TextOverflow.Ellipsis,
                                modifier = Modifier
                                    .weight(1f, fill = false)
                                    .clip(CircleShape)
                                    .background(Color.Black.copy(alpha = 0.46f))
                                    .padding(horizontal = 8.dp, vertical = 3.dp)
                            )
                            Spacer(Modifier.width(6.dp))
                            Text(
                                CurrencyFormatter.format(card.balance),
                                color = Color.White,
                                fontSize = 12.sp,
                                fontWeight = FontWeight.Bold,
                                modifier = Modifier
                                    .clip(CircleShape)
                                    .background(Color.Black.copy(alpha = 0.46f))
                                    .padding(horizontal = 8.dp, vertical = 3.dp)
                            )
                        }
                    }
                }
            }

            // Bottom quick action pills + page indicator dots
            Row(
                modifier = Modifier
                    .fillMaxWidth()
                    .padding(horizontal = 14.dp),
                verticalAlignment = Alignment.CenterVertically,
                horizontalArrangement = Arrangement.SpaceBetween
            ) {
                Row(
                    verticalAlignment = Alignment.CenterVertically,
                    horizontalArrangement = Arrangement.spacedBy(4.dp),
                    modifier = Modifier
                        .clip(CircleShape)
                        .background(Color.White.copy(alpha = 0.14f))
                        .clickable { onTapBalanceEdit(activeCard) }
                        .padding(horizontal = 11.dp, vertical = 6.dp)
                ) {
                    Icon(Icons.Default.Edit, null, tint = Color.White, modifier = Modifier.size(13.dp))
                    Text("更新餘額", color = Color.White, fontSize = 12.sp, fontWeight = FontWeight.SemiBold)
                }

                if (cards.size > 1) {
                    Row(horizontalArrangement = Arrangement.spacedBy(5.dp), verticalAlignment = Alignment.CenterVertically) {
                        cards.indices.forEach { idx ->
                            val isCurrent = idx == pagerState.currentPage
                            Box(
                                modifier = Modifier
                                    .height(6.dp)
                                    .width(if (isCurrent) 16.dp else 6.dp)
                                    .clip(CircleShape)
                                    .background(if (isCurrent) Color.White else Color.White.copy(alpha = 0.35f))
                                    .clickable { scope.launch { pagerState.animateScrollToPage(idx) } }
                            )
                        }
                    }
                }

                Row(
                    verticalAlignment = Alignment.CenterVertically,
                    horizontalArrangement = Arrangement.spacedBy(2.dp),
                    modifier = Modifier
                        .clip(CircleShape)
                        .background(Color.White.copy(alpha = 0.14f))
                        .clickable(onClick = onTapManageAll)
                        .padding(horizontal = 11.dp, vertical = 6.dp)
                ) {
                    Text("管理全部", color = Color.White, fontSize = 12.sp, fontWeight = FontWeight.SemiBold)
                    Icon(Icons.Default.ChevronRight, null, tint = Color.White, modifier = Modifier.size(14.dp))
                }
            }
        }
    }
}

@Composable
fun TransitCardArtwork(card: TransitCardEntity, modifier: Modifier = Modifier) {
    val customFile = card.customImagePath?.let { File(it) }?.takeIf { it.exists() }
    if (customFile != null) {
        AsyncImage(
            model = customFile,
            contentDescription = card.displayTitle,
            contentScale = ContentScale.Crop,
            modifier = modifier
        )
    } else {
        Image(
            painter = painterResource(card.presetStyle.drawableRes),
            contentDescription = card.displayTitle,
            contentScale = ContentScale.Crop,
            modifier = modifier
        )
    }
}

@Composable
fun TransitCardBalanceDialog(
    card: TransitCardEntity,
    prefs: AppPrefsState,
    onDismiss: () -> Unit,
    onSaveBalance: (Double) -> Unit
) {
    val buttonColor = parseHexColor(prefs.effectiveButtonHex)
    var balanceText by remember(card.id) { mutableStateOf("%.0f".format(card.balance)) }
    var deltaText by remember { mutableStateOf("") }

    fun applyDelta(delta: Double) {
        val base = balanceText.replace(",", "").toDoubleOrNull() ?: card.balance
        balanceText = "%.0f".format(base + delta)
    }

    AlertDialog(
        onDismissRequest = onDismiss,
        title = { Text("更新電子票證餘額") },
        text = {
            Column(verticalArrangement = Arrangement.spacedBy(10.dp)) {
                Text("${card.displayTitle}（目前 ${CurrencyFormatter.format(card.balance)}）", fontWeight = FontWeight.SemiBold)
                OutlinedTextField(
                    value = balanceText,
                    onValueChange = { balanceText = it },
                    label = { Text("最新餘額 (NT$)") },
                    keyboardOptions = KeyboardOptions(keyboardType = KeyboardType.Number),
                    singleLine = true,
                    modifier = Modifier.fillMaxWidth()
                )
                Row(modifier = Modifier.fillMaxWidth(), horizontalArrangement = Arrangement.spacedBy(6.dp)) {
                    listOf(100.0, 500.0, -30.0, -50.0).forEach { d ->
                        OutlinedButton(
                            onClick = { applyDelta(d) },
                            contentPadding = PaddingValues(horizontal = 4.dp),
                            modifier = Modifier.weight(1f)
                        ) {
                            Text(if (d > 0) "+${d.toInt()}" else "${d.toInt()}", fontSize = 11.sp)
                        }
                    }
                }
                Row(verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(8.dp)) {
                    OutlinedTextField(
                        value = deltaText,
                        onValueChange = { deltaText = it },
                        label = { Text("自訂增減") },
                        keyboardOptions = KeyboardOptions(keyboardType = KeyboardType.Number),
                        singleLine = true,
                        modifier = Modifier.weight(1f)
                    )
                    Button(
                        onClick = {
                            deltaText.replace(",", "").toDoubleOrNull()?.let {
                                applyDelta(it)
                                deltaText = ""
                            }
                        },
                        colors = ButtonDefaults.buttonColors(containerColor = buttonColor)
                    ) { Text("套用") }
                }
            }
        },
        confirmButton = {
            Button(
                onClick = {
                    balanceText.replace(",", "").toDoubleOrNull()?.let { onSaveBalance(it) }
                    onDismiss()
                },
                enabled = balanceText.replace(",", "").toDoubleOrNull() != null,
                colors = ButtonDefaults.buttonColors(containerColor = buttonColor)
            ) { Text("儲存") }
        },
        dismissButton = {
            TextButton(onClick = onDismiss) { Text("取消") }
        }
    )
}

@Composable
fun TransitCardEditorDialog(
    existing: TransitCardEntity?,
    viewModel: PostLedgerViewModel,
    prefs: AppPrefsState,
    onDismiss: () -> Unit
) {
    val buttonColor = parseHexColor(prefs.effectiveButtonHex)
    val scope = rememberCoroutineScope()
    var name by remember { mutableStateOf(existing?.name ?: "悠遊卡") }
    var cardNickname by remember { mutableStateOf(existing?.cardNickname ?: "") }
    var balanceText by remember { mutableStateOf(existing?.let { "%.0f".format(it.balance) } ?: "0") }
    var cardNote by remember { mutableStateOf(existing?.cardNote ?: "") }
    var presetStyle by remember { mutableStateOf(existing?.presetStyle ?: TransitCardPresetStyle.random()) }
    var customImagePath by remember { mutableStateOf(existing?.customImagePath) }

    val photoPicker = rememberLauncherForActivityResult(ActivityResultContracts.PickVisualMedia()) { uri: Uri? ->
        if (uri != null) {
            scope.launch {
                val path = viewModel.copyImageUriToInternalStorage(uri)
                if (path != null) customImagePath = path
            }
        }
    }

    val previewCard = TransitCardEntity(
        name = name.ifBlank { "電子票證" },
        cardNickname = cardNickname.ifBlank { null },
        balance = balanceText.replace(",", "").toDoubleOrNull() ?: 0.0,
        cardNote = cardNote,
        customImagePath = customImagePath,
        presetStyleRaw = presetStyle.rawValue
    )

    Dialog(onDismissRequest = onDismiss, properties = DialogProperties(usePlatformDefaultWidth = false)) {
        Surface(
            modifier = Modifier
                .fillMaxWidth(0.94f)
                .clip(RoundedCornerShape(20.dp)),
            color = MaterialTheme.colorScheme.surface
        ) {
            Column(
                modifier = Modifier
                    .verticalScroll(rememberScrollState())
                    .padding(18.dp),
                verticalArrangement = Arrangement.spacedBy(12.dp)
            ) {
                Row(
                    modifier = Modifier.fillMaxWidth(),
                    horizontalArrangement = Arrangement.SpaceBetween,
                    verticalAlignment = Alignment.CenterVertically
                ) {
                    Text(if (existing == null) "新增電子票證" else "編輯電子票證", style = MaterialTheme.typography.titleMedium, fontWeight = FontWeight.Bold)
                    TextButton(onClick = onDismiss) { Text("取消") }
                }

                // Live Preview Card
                Box(
                    modifier = Modifier
                        .fillMaxWidth()
                        .height(148.dp)
                        .clip(RoundedCornerShape(14.dp))
                ) {
                    TransitCardArtwork(card = previewCard, modifier = Modifier.fillMaxSize())
                    Box(
                        modifier = Modifier
                            .fillMaxSize()
                            .background(Brush.verticalGradient(listOf(Color.Transparent, Color.Black.copy(alpha = 0.72f))))
                    )
                    Column(
                        modifier = Modifier
                            .align(Alignment.BottomStart)
                            .padding(12.dp)
                    ) {
                        Text(previewCard.displayTitle, color = Color.White, fontWeight = FontWeight.Bold)
                        Text(CurrencyFormatter.format(previewCard.balance), color = Color.White, fontSize = 20.sp, fontWeight = FontWeight.Bold)
                    }
                }

                // Preset Style & Photo Picker
                Row(modifier = Modifier.fillMaxWidth(), horizontalArrangement = Arrangement.spacedBy(6.dp)) {
                    TransitCardPresetStyle.entries.forEach { style ->
                        FilterChip(
                            selected = customImagePath == null && presetStyle == style,
                            onClick = {
                                presetStyle = style
                                customImagePath = null
                            },
                            label = { Text(style.title, fontSize = 11.sp) }
                        )
                    }
                }

                Row(horizontalArrangement = Arrangement.spacedBy(8.dp)) {
                    OutlinedButton(
                        onClick = {
                            photoPicker.launch(PickVisualMediaRequest(ActivityResultContracts.PickVisualMedia.ImageOnly))
                        }
                    ) { Text("相簿自訂卡面") }

                    if (customImagePath != null) {
                        TextButton(
                            onClick = { customImagePath = null },
                            colors = ButtonDefaults.textButtonColors(contentColor = Color(0xFFDC2626))
                        ) { Text("移除自訂圖") }
                    }
                }

                OutlinedTextField(
                    value = name,
                    onValueChange = { name = it },
                    label = { Text("票證類型（例如：悠遊卡、一卡通）") },
                    singleLine = true,
                    modifier = Modifier.fillMaxWidth()
                )
                Row(horizontalArrangement = Arrangement.spacedBy(6.dp)) {
                    listOf("悠遊卡", "一卡通", "icash", "TPASS").forEach { sug ->
                        FilterChip(
                            selected = name == sug,
                            onClick = { name = sug },
                            label = { Text(sug, fontSize = 11.sp) }
                        )
                    }
                }

                OutlinedTextField(
                    value = cardNickname,
                    onValueChange = { cardNickname = it },
                    label = { Text("卡片名稱（例如：TPASS、可莉、學生證）") },
                    supportingText = { Text("主頁將顯示為「票證類型-卡片名稱」，例如：悠遊卡-TPASS") },
                    singleLine = true,
                    modifier = Modifier.fillMaxWidth()
                )

                OutlinedTextField(
                    value = balanceText,
                    onValueChange = { balanceText = it },
                    label = { Text("目前餘額 (NT$)") },
                    keyboardOptions = KeyboardOptions(keyboardType = KeyboardType.Number),
                    singleLine = true,
                    modifier = Modifier.fillMaxWidth()
                )

                OutlinedTextField(
                    value = cardNote,
                    onValueChange = { cardNote = it },
                    label = { Text("備註／卡號後碼（選填）") },
                    singleLine = true,
                    modifier = Modifier.fillMaxWidth()
                )

                Row(modifier = Modifier.fillMaxWidth(), horizontalArrangement = Arrangement.spacedBy(10.dp)) {
                    if (existing != null) {
                        OutlinedButton(
                            onClick = {
                                viewModel.deleteTransitCard(existing)
                                onDismiss()
                            },
                            colors = ButtonDefaults.outlinedButtonColors(contentColor = Color(0xFFDC2626)),
                            modifier = Modifier.weight(1f)
                        ) { Text("刪除") }
                    }
                    Button(
                        onClick = {
                            viewModel.saveTransitCard(
                                existing = existing,
                                name = name,
                                cardNickname = cardNickname,
                                balance = balanceText.replace(",", "").toDoubleOrNull() ?: 0.0,
                                cardNote = cardNote,
                                presetStyle = presetStyle,
                                customImagePath = customImagePath
                            )
                            onDismiss()
                        },
                        enabled = name.trim().isNotEmpty(),
                        colors = ButtonDefaults.buttonColors(containerColor = buttonColor),
                        modifier = Modifier.weight(1.4f)
                    ) { Text("儲存", fontWeight = FontWeight.Bold) }
                }
            }
        }
    }
}

@Composable
private fun TransitCardsOverviewDialog(
    cards: List<TransitCardEntity>,
    prefs: AppPrefsState,
    onDismiss: () -> Unit,
    onAddCard: () -> Unit,
    onEditBalance: (TransitCardEntity) -> Unit,
    onEditCard: (TransitCardEntity) -> Unit
) {
    val primaryColor = parseHexColor(prefs.primaryHex)
    val sorted = remember(cards) { cards.sortedByDescending { it.balance } }
    val total = remember(cards) { cards.sumOf { it.balance } }

    Dialog(onDismissRequest = onDismiss, properties = DialogProperties(usePlatformDefaultWidth = false)) {
        Surface(
            modifier = Modifier
                .fillMaxWidth(0.95f)
                .clip(RoundedCornerShape(20.dp)),
            color = MaterialTheme.colorScheme.background
        ) {
            Column(
                modifier = Modifier
                    .verticalScroll(rememberScrollState())
                    .padding(16.dp),
                verticalArrangement = Arrangement.spacedBy(12.dp)
            ) {
                Row(
                    modifier = Modifier.fillMaxWidth(),
                    horizontalArrangement = Arrangement.SpaceBetween,
                    verticalAlignment = Alignment.CenterVertically
                ) {
                    Text("電子票證總覽（${cards.size} 張）", style = MaterialTheme.typography.titleMedium, fontWeight = FontWeight.Bold)
                    Row {
                        TextButton(onClick = onAddCard) { Text("＋新增") }
                        TextButton(onClick = onDismiss) { Text("完成") }
                    }
                }

                Box(
                    modifier = Modifier
                        .fillMaxWidth()
                        .clip(RoundedCornerShape(16.dp))
                        .background(primaryColor)
                        .padding(16.dp)
                ) {
                    Column {
                        Text("電子票證總餘額", color = Color.White.copy(alpha = 0.85f), fontSize = 12.sp)
                        Text(CurrencyFormatter.format(total), color = Color.White, fontSize = 28.sp, fontWeight = FontWeight.Bold)
                    }
                }

                sorted.forEach { card ->
                    Box(
                        modifier = Modifier
                            .fillMaxWidth()
                            .height(152.dp)
                            .clip(RoundedCornerShape(16.dp))
                    ) {
                        TransitCardArtwork(card = card, modifier = Modifier.fillMaxSize())
                        Box(
                            modifier = Modifier
                                .fillMaxSize()
                                .background(Brush.verticalGradient(listOf(Color.Transparent, Color.Black.copy(alpha = 0.78f))))
                        )
                        Row(
                            modifier = Modifier
                                .align(Alignment.BottomCenter)
                                .fillMaxWidth()
                                .padding(12.dp),
                            horizontalArrangement = Arrangement.SpaceBetween,
                            verticalAlignment = Alignment.Bottom
                        ) {
                            Column {
                                Text(card.displayTitle, color = Color.White, fontWeight = FontWeight.Bold)
                                if (card.secondaryNote.isNotEmpty()) {
                                    Text(card.secondaryNote, color = Color.White.copy(alpha = 0.8f), fontSize = 11.sp)
                                }
                                Text(CurrencyFormatter.format(card.balance), color = Color.White, fontSize = 22.sp, fontWeight = FontWeight.Bold)
                            }
                            Row(horizontalArrangement = Arrangement.spacedBy(6.dp)) {
                                OutlinedButton(
                                    onClick = { onEditCard(card) },
                                    colors = ButtonDefaults.outlinedButtonColors(contentColor = Color.White)
                                ) { Text("編輯", fontSize = 12.sp) }
                                Button(
                                    onClick = { onEditBalance(card) },
                                    colors = ButtonDefaults.buttonColors(containerColor = Color.White.copy(alpha = 0.25f))
                                ) { Text("更新餘額", color = Color.White, fontSize = 12.sp) }
                            }
                        }
                    }
                }
            }
        }
    }
}

@Composable
private fun WalletTransferDialog(
    availableWallets: List<WalletAccountEntity>,
    allTransactions: List<TransactionRecordEntity>,
    prefs: AppPrefsState,
    onDismiss: () -> Unit,
    onConfirmTransfer: (from: WalletAccountEntity, to: WalletAccountEntity, amount: Double, fee: Double, note: String) -> Unit,
    onDeleteTransfer: (TransactionRecordEntity) -> Unit
) {
    val buttonColor = parseHexColor(prefs.effectiveButtonHex)
    var fromId by remember {
        mutableStateOf(availableWallets.firstOrNull { it.walletType == WalletType.BANK }?.id ?: availableWallets.first().id)
    }
    val fromWallet = availableWallets.firstOrNull { it.id == fromId } ?: availableWallets.first()
    val toCandidates = availableWallets.filter { it.id != fromWallet.id }
    var toId by remember(fromId) {
        mutableStateOf(
            toCandidates.firstOrNull { if (fromWallet.walletType == WalletType.BANK) it.walletType == WalletType.CASH else true }?.id
                ?: toCandidates.firstOrNull()?.id
        )
    }
    val toWallet = toCandidates.firstOrNull { it.id == toId } ?: toCandidates.firstOrNull()

    var amountText by remember { mutableStateOf("") }
    var useFee by remember(fromId) { mutableStateOf(fromWallet.walletType == WalletType.BANK) }
    var feeText by remember { mutableStateOf("5") }
    var note by remember(fromId, toId) {
        mutableStateOf(
            when {
                fromWallet.walletType == WalletType.CASH -> "現金存入銀行"
                toWallet?.walletType == WalletType.CASH -> "ATM 提款領現"
                else -> "銀行帳戶互轉"
            }
        )
    }

    val recentTransfers = remember(allTransactions) {
        allTransactions.filter { it.kind == TransactionKind.TRANSFER && it.amount < 0 }.take(6)
    }
    val parsedAmount = amountText.replace(",", "").toDoubleOrNull() ?: 0.0
    val parsedFee = if (useFee) (feeText.replace(",", "").toDoubleOrNull() ?: 0.0).coerceAtLeast(0.0) else 0.0

    Dialog(onDismissRequest = onDismiss, properties = DialogProperties(usePlatformDefaultWidth = false)) {
        Surface(
            modifier = Modifier
                .fillMaxWidth(0.94f)
                .clip(RoundedCornerShape(20.dp)),
            color = MaterialTheme.colorScheme.surface
        ) {
            Column(
                modifier = Modifier
                    .verticalScroll(rememberScrollState())
                    .padding(18.dp),
                verticalArrangement = Arrangement.spacedBy(12.dp)
            ) {
                Row(
                    modifier = Modifier.fillMaxWidth(),
                    horizontalArrangement = Arrangement.SpaceBetween,
                    verticalAlignment = Alignment.CenterVertically
                ) {
                    Text("提款／錢包互轉", style = MaterialTheme.typography.titleMedium, fontWeight = FontWeight.Bold)
                    TextButton(onClick = onDismiss) { Text("取消") }
                }

                Text("轉出錢包", style = MaterialTheme.typography.labelMedium, color = MaterialTheme.colorScheme.onSurfaceVariant)
                Row(horizontalArrangement = Arrangement.spacedBy(6.dp)) {
                    availableWallets.forEach { w ->
                        FilterChip(selected = w.id == fromWallet.id, onClick = { fromId = w.id }, label = { Text(w.name) })
                    }
                }

                Text("轉入錢包", style = MaterialTheme.typography.labelMedium, color = MaterialTheme.colorScheme.onSurfaceVariant)
                Row(horizontalArrangement = Arrangement.spacedBy(6.dp)) {
                    toCandidates.forEach { w ->
                        FilterChip(selected = w.id == toWallet?.id, onClick = { toId = w.id }, label = { Text(w.name) })
                    }
                }

                OutlinedTextField(
                    value = amountText,
                    onValueChange = { amountText = it },
                    label = { Text("轉出／提領金額 (NT$)") },
                    keyboardOptions = KeyboardOptions(keyboardType = KeyboardType.Decimal),
                    singleLine = true,
                    modifier = Modifier.fillMaxWidth()
                )

                OutlinedTextField(
                    value = note,
                    onValueChange = { note = it },
                    label = { Text("備註") },
                    singleLine = true,
                    modifier = Modifier.fillMaxWidth()
                )

                Row(
                    modifier = Modifier.fillMaxWidth(),
                    horizontalArrangement = Arrangement.SpaceBetween,
                    verticalAlignment = Alignment.CenterVertically
                ) {
                    Text("跨行手續費（僅手續費計入收支明細）", style = MaterialTheme.typography.bodySmall, fontWeight = FontWeight.SemiBold)
                    Switch(checked = useFee, onCheckedChange = { useFee = it })
                }

                if (useFee) {
                    OutlinedTextField(
                        value = feeText,
                        onValueChange = { feeText = it },
                        label = { Text("跨行手續費 (NT$)") },
                        keyboardOptions = KeyboardOptions(keyboardType = KeyboardType.Decimal),
                        singleLine = true,
                        modifier = Modifier.fillMaxWidth()
                    )
                }

                Text(
                    text = if (parsedFee > 0) {
                        "本金 ${CurrencyFormatter.format(parsedAmount)} 僅調整雙方餘額，僅手續費 ${CurrencyFormatter.format(parsedFee)} 加入收支明細。"
                    } else {
                        "互轉本金僅同步調整雙方餘額，不會虛增收支明細與月消費。"
                    },
                    style = MaterialTheme.typography.bodySmall,
                    color = MaterialTheme.colorScheme.onSurfaceVariant
                )

                Button(
                    onClick = {
                        val target = toWallet ?: return@Button
                        onConfirmTransfer(fromWallet, target, parsedAmount, parsedFee, note)
                        onDismiss()
                    },
                    enabled = parsedAmount > 0.0 && toWallet != null,
                    colors = ButtonDefaults.buttonColors(containerColor = buttonColor),
                    modifier = Modifier.fillMaxWidth()
                ) { Text("確認互轉", fontWeight = FontWeight.Bold) }

                if (recentTransfers.isNotEmpty()) {
                    HorizontalDivider()
                    Text("最近互轉紀錄（不計入收支明細）", style = MaterialTheme.typography.labelMedium, color = MaterialTheme.colorScheme.onSurfaceVariant)
                    recentTransfers.forEach { rec ->
                        Row(
                            modifier = Modifier.fillMaxWidth(),
                            horizontalArrangement = Arrangement.SpaceBetween,
                            verticalAlignment = Alignment.CenterVertically
                        ) {
                            Column(modifier = Modifier.weight(1f)) {
                                Text("${rec.displayWalletBadge} ・ ${rec.note}", style = MaterialTheme.typography.bodySmall, maxLines = 1, overflow = TextOverflow.Ellipsis)
                                Text(DateFormatHelper.formatDateTime(rec.dateMillis), fontSize = 10.sp, color = MaterialTheme.colorScheme.onSurfaceVariant)
                            }
                            Text(CurrencyFormatter.format(abs(rec.amount)), style = MaterialTheme.typography.bodySmall, fontWeight = FontWeight.SemiBold)
                            IconButton(onClick = { onDeleteTransfer(rec) }) {
                                Icon(Icons.Default.Delete, contentDescription = "刪除互轉", tint = Color(0xFFDC2626), modifier = Modifier.size(18.dp))
                            }
                        }
                    }
                }
            }
        }
    }
}
