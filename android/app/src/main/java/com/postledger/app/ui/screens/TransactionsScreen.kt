package com.postledger.app.ui.screens

import androidx.compose.foundation.background
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.PaddingValues
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.layout.width
import androidx.compose.foundation.lazy.LazyColumn
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.filled.Add
import androidx.compose.material.icons.filled.ChevronLeft
import androidx.compose.material.icons.filled.ChevronRight
import androidx.compose.material.icons.filled.Search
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
import androidx.compose.material3.SegmentedButton
import androidx.compose.material3.SegmentedButtonDefaults
import androidx.compose.material3.SingleChoiceSegmentedButtonRow
import androidx.compose.material3.Text
import androidx.compose.material3.TopAppBar
import androidx.compose.runtime.Composable
import androidx.compose.runtime.collectAsState
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import com.postledger.app.data.TransactionKind
import com.postledger.app.data.TransactionRecordEntity
import com.postledger.app.data.WalletAccountEntity
import com.postledger.app.data.WalletType
import com.postledger.app.service.CurrencyFormatter
import com.postledger.app.service.LedgerCalculations
import com.postledger.app.ui.components.DateFormatHelper
import com.postledger.app.ui.components.TransactionEditorDialog
import com.postledger.app.ui.components.TransactionRowItem
import com.postledger.app.ui.theme.parseHexColor
import com.postledger.app.viewmodel.PostLedgerViewModel
import java.time.Instant
import java.time.LocalDate
import java.time.YearMonth
import java.time.ZoneId
import kotlin.math.abs
import kotlin.math.max
import kotlin.math.roundToInt

private enum class LedgerPeriodMode(val title: String) {
    MONTH("月明細"),
    WEEK("週明細")
}

@OptIn(ExperimentalMaterial3Api::class)
@Composable
fun TransactionsScreen(viewModel: PostLedgerViewModel) {
    val transactions by viewModel.transactions.collectAsState()
    val wallets by viewModel.wallets.collectAsState()
    val categories by viewModel.categories.collectAsState()
    val prefs by viewModel.prefsState.collectAsState()

    val primaryColor = parseHexColor(prefs.primaryHex)
    val buttonColor = parseHexColor(prefs.effectiveButtonHex)
    val chartColor = parseHexColor(prefs.effectiveChartHex)

    val activeWallets = remember(wallets) {
        val banks = wallets.filter { it.walletType == WalletType.BANK && it.isVisibleOnDashboard }
            .sortedWith(compareBy<WalletAccountEntity> { it.sortOrder }.thenBy { it.createdAtMillis })
        val cash = wallets.filter { it.walletType == WalletType.CASH && it.isVisibleOnDashboard }
            .sortedWith(compareBy<WalletAccountEntity> { it.sortOrder }.thenBy { it.createdAtMillis })
        banks + cash
    }

    var periodMode by remember { mutableStateOf(LedgerPeriodMode.MONTH) }
    var selectedYearMonth by remember { mutableStateOf(YearMonth.now()) }
    var selectedWeekAnchor by remember { mutableStateOf(LocalDate.now()) }
    var selectedWalletId by remember { mutableStateOf<String?>(null) }
    var selectedKind by remember { mutableStateOf<TransactionKind?>(null) }
    var onlyPending by remember { mutableStateOf(false) }
    var searchText by remember { mutableStateOf("") }
    var showAddDialog by remember { mutableStateOf(false) }
    var editingRecord by remember { mutableStateOf<TransactionRecordEntity?>(null) }
    var walletMenuOpen by remember { mutableStateOf(false) }
    var kindMenuOpen by remember { mutableStateOf(false) }

    val zone = ZoneId.systemDefault()
    val weekBounds = remember(selectedWeekAnchor) { LedgerCalculations.weekBounds(selectedWeekAnchor, zone) }
    val todayWeekBounds = remember { LedgerCalculations.weekBounds(LocalDate.now(), zone) }
    val isCurrentWeek = weekBounds.start == todayWeekBounds.start

    val filtered = remember(
        transactions, periodMode, selectedYearMonth, weekBounds,
        selectedWalletId, selectedKind, onlyPending, searchText, wallets
    ) {
        val q = searchText.trim()
        transactions.filter { rec ->
            if (!rec.isVisibleInLedger) return@filter false
            when (periodMode) {
                LedgerPeriodMode.MONTH -> {
                    val d = Instant.ofEpochMilli(rec.dateMillis).atZone(zone).toLocalDate()
                    if (d.year != selectedYearMonth.year || d.monthValue != selectedYearMonth.monthValue) return@filter false
                }
                LedgerPeriodMode.WEEK -> {
                    if (rec.dateMillis < weekBounds.startMillis || rec.dateMillis >= weekBounds.endExclusiveMillis) return@filter false
                }
            }
            if (selectedWalletId != null) {
                val target = wallets.firstOrNull { it.id == selectedWalletId }
                if (target != null && !LedgerCalculations.matches(rec, target, wallets)) return@filter false
            }
            if (selectedKind != null && rec.kind != selectedKind) return@filter false
            if (onlyPending && !rec.needsReview) return@filter false
            if (q.isNotEmpty()) {
                val hay = "${rec.categoryName} ${rec.merchant} ${rec.note} ${rec.displayWalletBadge} ${rec.rawNotificationText.orEmpty()}"
                if (!hay.contains(q, ignoreCase = true)) return@filter false
            }
            true
        }
    }

    val totalExpense = remember(filtered) { filtered.filter { it.countsAsLedgerExpense }.sumOf { abs(it.amount) } }
    val totalIncome = remember(filtered) { filtered.filter { it.countsAsLedgerIncome }.sumOf { abs(it.amount) } }

    val groupedByDay = remember(filtered) {
        filtered.groupBy { Instant.ofEpochMilli(it.dateMillis).atZone(zone).toLocalDate() }
            .entries
            .sortedByDescending { it.key }
    }

    val weekRangeTitle = remember(weekBounds) {
        val s = weekBounds.start
        val e = weekBounds.sunday
        if (s.year != e.year) "${s.year}/${s.monthValue}/${s.dayOfMonth} – ${e.year}/${e.monthValue}/${e.dayOfMonth}"
        else "${s.monthValue}/${s.dayOfMonth} (一) – ${e.monthValue}/${e.dayOfMonth} (日)"
    }

    Scaffold(
        topBar = {
            TopAppBar(
                title = { Text("收支明細", fontWeight = FontWeight.Bold) },
                actions = {
                    IconButton(onClick = { showAddDialog = true }) {
                        Icon(Icons.Default.Add, contentDescription = "新增記帳", tint = buttonColor)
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
            verticalArrangement = Arrangement.spacedBy(12.dp)
        ) {
            // Period Mode Segmented Control
            item {
                SingleChoiceSegmentedButtonRow(modifier = Modifier.fillMaxWidth()) {
                    LedgerPeriodMode.entries.forEachIndexed { idx, mode ->
                        SegmentedButton(
                            selected = periodMode == mode,
                            onClick = { periodMode = mode },
                            shape = SegmentedButtonDefaults.itemShape(index = idx, count = LedgerPeriodMode.entries.size)
                        ) {
                            Text(mode.title)
                        }
                    }
                }
            }

            // Month / Week Switcher & Totals Card
            item {
                Card(
                    shape = RoundedCornerShape(16.dp),
                    colors = CardDefaults.cardColors(containerColor = MaterialTheme.colorScheme.surface)
                ) {
                    Column(Modifier.padding(14.dp), verticalArrangement = Arrangement.spacedBy(10.dp)) {
                        Row(
                            modifier = Modifier.fillMaxWidth(),
                            verticalAlignment = Alignment.CenterVertically,
                            horizontalArrangement = Arrangement.SpaceBetween
                        ) {
                            IconButton(onClick = {
                                if (periodMode == LedgerPeriodMode.MONTH) selectedYearMonth = selectedYearMonth.minusMonths(1)
                                else selectedWeekAnchor = selectedWeekAnchor.minusWeeks(1)
                            }) {
                                Icon(Icons.Default.ChevronLeft, contentDescription = "上一期", tint = primaryColor)
                            }

                            Column(horizontalAlignment = Alignment.CenterHorizontally) {
                                Text(
                                    text = if (periodMode == LedgerPeriodMode.MONTH) {
                                        "${selectedYearMonth.year} 年 ${selectedYearMonth.monthValue} 月"
                                    } else weekRangeTitle,
                                    fontWeight = FontWeight.Bold,
                                    style = MaterialTheme.typography.titleSmall
                                )
                                if (periodMode == LedgerPeriodMode.WEEK) {
                                    Row(horizontalArrangement = Arrangement.spacedBy(6.dp), verticalAlignment = Alignment.CenterVertically) {
                                        Text(
                                            "${weekBounds.yearForWeekOfYear} 年 第 ${weekBounds.weekOfYear} 週",
                                            fontSize = 11.sp,
                                            color = MaterialTheme.colorScheme.onSurfaceVariant
                                        )
                                        if (isCurrentWeek) {
                                            Text(
                                                "本週",
                                                fontSize = 10.sp,
                                                fontWeight = FontWeight.Bold,
                                                color = primaryColor,
                                                modifier = Modifier
                                                    .clip(CircleShape)
                                                    .background(primaryColor.copy(alpha = 0.14f))
                                                    .padding(horizontal = 6.dp, vertical = 1.dp)
                                            )
                                        }
                                    }
                                }
                            }

                            IconButton(onClick = {
                                if (periodMode == LedgerPeriodMode.MONTH) selectedYearMonth = selectedYearMonth.plusMonths(1)
                                else selectedWeekAnchor = selectedWeekAnchor.plusWeeks(1)
                            }) {
                                Icon(Icons.Default.ChevronRight, contentDescription = "下一期", tint = primaryColor)
                            }
                        }

                        Row(
                            modifier = Modifier.fillMaxWidth(),
                            horizontalArrangement = Arrangement.SpaceBetween,
                            verticalAlignment = Alignment.Bottom
                        ) {
                            Column {
                                Text(if (periodMode == LedgerPeriodMode.MONTH) "本月總消費" else "本週總消費", fontSize = 11.sp, color = MaterialTheme.colorScheme.onSurfaceVariant)
                                Text(CurrencyFormatter.format(totalExpense), color = Color(0xFFDC2626), fontSize = 20.sp, fontWeight = FontWeight.Bold)
                            }
                            if (periodMode == LedgerPeriodMode.WEEK && !isCurrentWeek) {
                                OutlinedButton(onClick = { selectedWeekAnchor = LocalDate.now() }) {
                                    Text("回本週", fontSize = 12.sp)
                                }
                            }
                            Column(horizontalAlignment = Alignment.End) {
                                Text(if (periodMode == LedgerPeriodMode.MONTH) "本月總收入" else "本週總收入", fontSize = 11.sp, color = MaterialTheme.colorScheme.onSurfaceVariant)
                                Text(CurrencyFormatter.format(totalIncome), color = Color(0xFF16A34A), fontWeight = FontWeight.SemiBold)
                            }
                        }

                        // 7-day Mon..Sun mini breakdown strip in Weekly mode
                        if (periodMode == LedgerPeriodMode.WEEK) {
                            val labels = listOf("一", "二", "三", "四", "五", "六", "日")
                            val today = LocalDate.now()
                            val dailyTotals = (0..6).map { offset ->
                                val day = weekBounds.start.plusDays(offset.toLong())
                                val exp = filtered.filter {
                                    it.countsAsLedgerExpense &&
                                        Instant.ofEpochMilli(it.dateMillis).atZone(zone).toLocalDate() == day
                                }.sumOf { abs(it.amount) }
                                Triple(day, labels[offset], exp)
                            }
                            val maxVal = max(dailyTotals.maxOfOrNull { it.third } ?: 0.0, 1.0)
                            Row(modifier = Modifier.fillMaxWidth(), horizontalArrangement = Arrangement.spacedBy(4.dp)) {
                                dailyTotals.forEach { (day, label, exp) ->
                                    val isToday = day == today
                                    val ratio = if (exp > 0) max(0.14f, (exp / maxVal).toFloat()) else 0f
                                    Column(
                                        modifier = Modifier
                                            .weight(1f)
                                            .clip(RoundedCornerShape(8.dp))
                                            .background(if (isToday) primaryColor.copy(alpha = 0.09f) else Color.Transparent)
                                            .padding(vertical = 4.dp),
                                        horizontalAlignment = Alignment.CenterHorizontally,
                                        verticalArrangement = Arrangement.spacedBy(3.dp)
                                    ) {
                                        Box(
                                            modifier = Modifier
                                                .width(8.dp)
                                                .height(26.dp)
                                                .clip(CircleShape)
                                                .background(MaterialTheme.colorScheme.surfaceVariant),
                                            contentAlignment = Alignment.BottomCenter
                                        ) {
                                            if (exp > 0) {
                                                Box(
                                                    modifier = Modifier
                                                        .fillMaxWidth()
                                                        .height((26f * ratio).dp)
                                                        .clip(CircleShape)
                                                        .background(if (isToday) primaryColor else chartColor.copy(alpha = 0.78f))
                                                )
                                            }
                                        }
                                        Text(
                                            label,
                                            fontSize = 11.sp,
                                            fontWeight = if (isToday) FontWeight.Bold else FontWeight.Medium,
                                            color = if (isToday) primaryColor else MaterialTheme.colorScheme.onSurfaceVariant
                                        )
                                        Text(
                                            text = if (exp > 0) {
                                                if (exp >= 10000) "%.1f萬".format(exp / 10000.0) else "$${exp.roundToInt()}"
                                            } else "—",
                                            fontSize = 9.sp,
                                            color = if (exp > 0) MaterialTheme.colorScheme.onSurface else MaterialTheme.colorScheme.onSurfaceVariant.copy(alpha = 0.5f)
                                        )
                                    }
                                }
                            }
                        }
                    }
                }
            }

            // Search & Filter Bar
            item {
                Column(verticalArrangement = Arrangement.spacedBy(8.dp)) {
                    OutlinedTextField(
                        value = searchText,
                        onValueChange = { searchText = it },
                        placeholder = { Text("搜尋分類、商家、錢包或備註") },
                        leadingIcon = { Icon(Icons.Default.Search, null) },
                        singleLine = true,
                        modifier = Modifier.fillMaxWidth(),
                        shape = RoundedCornerShape(14.dp)
                    )

                    Row(
                        modifier = Modifier.fillMaxWidth(),
                        horizontalArrangement = Arrangement.spacedBy(8.dp),
                        verticalAlignment = Alignment.CenterVertically
                    ) {
                        Box {
                            val label = activeWallets.firstOrNull { it.id == selectedWalletId }?.name ?: "全部錢包"
                            FilterChip(
                                selected = selectedWalletId != null,
                                onClick = { walletMenuOpen = true },
                                label = { Text(label, fontSize = 12.sp) }
                            )
                            DropdownMenu(expanded = walletMenuOpen, onDismissRequest = { walletMenuOpen = false }) {
                                DropdownMenuItem(text = { Text("全部錢包") }, onClick = { selectedWalletId = null; walletMenuOpen = false })
                                activeWallets.forEach { w ->
                                    DropdownMenuItem(text = { Text(w.name) }, onClick = { selectedWalletId = w.id; walletMenuOpen = false })
                                }
                            }
                        }

                        Box {
                            FilterChip(
                                selected = selectedKind != null,
                                onClick = { kindMenuOpen = true },
                                label = { Text(selectedKind?.displayName ?: "全部類型", fontSize = 12.sp) }
                            )
                            DropdownMenu(expanded = kindMenuOpen, onDismissRequest = { kindMenuOpen = false }) {
                                DropdownMenuItem(text = { Text("全部類型") }, onClick = { selectedKind = null; kindMenuOpen = false })
                                TransactionKind.ledgerFilterCases.forEach { k ->
                                    DropdownMenuItem(text = { Text(k.displayName) }, onClick = { selectedKind = k; kindMenuOpen = false })
                                }
                            }
                        }

                        FilterChip(
                            selected = onlyPending,
                            onClick = { onlyPending = !onlyPending },
                            label = { Text("待確認", fontSize = 12.sp) }
                        )

                        Spacer(Modifier.weight(1f))
                        Text("${filtered.size} 筆", style = MaterialTheme.typography.bodySmall, color = MaterialTheme.colorScheme.onSurfaceVariant)
                    }
                }
            }

            if (groupedByDay.isEmpty()) {
                item {
                    Card(
                        shape = RoundedCornerShape(16.dp),
                        colors = CardDefaults.cardColors(containerColor = MaterialTheme.colorScheme.surface)
                    ) {
                        Column(
                            modifier = Modifier
                                .fillMaxWidth()
                                .padding(32.dp),
                            horizontalAlignment = Alignment.CenterHorizontally
                        ) {
                            Text("此區間無符合明細", fontWeight = FontWeight.SemiBold)
                            Spacer(Modifier.height(4.dp))
                            Text("點擊右上角「＋」新增記帳，或切換區間與篩選條件。", style = MaterialTheme.typography.bodySmall, color = MaterialTheme.colorScheme.onSurfaceVariant)
                        }
                    }
                }
            } else {
                groupedByDay.forEach { (day, items) ->
                    item(key = day.toString()) {
                        val dayExp = items.filter { it.countsAsLedgerExpense }.sumOf { abs(it.amount) }
                        val dayInc = items.filter { it.countsAsLedgerIncome }.sumOf { abs(it.amount) }
                        Column(verticalArrangement = Arrangement.spacedBy(6.dp)) {
                            Row(
                                modifier = Modifier
                                    .fillMaxWidth()
                                    .padding(horizontal = 4.dp),
                                horizontalArrangement = Arrangement.SpaceBetween
                            ) {
                                Text(
                                    DateFormatHelper.formatDateHeader(day.atStartOfDay(zone).toInstant().toEpochMilli()),
                                    style = MaterialTheme.typography.labelMedium,
                                    color = MaterialTheme.colorScheme.onSurfaceVariant
                                )
                                Row(horizontalArrangement = Arrangement.spacedBy(8.dp)) {
                                    if (dayExp > 0) Text("支 ${CurrencyFormatter.format(dayExp)}", fontSize = 11.sp, color = Color(0xFFDC2626))
                                    if (dayInc > 0) Text("收 ${CurrencyFormatter.format(dayInc)}", fontSize = 11.sp, color = Color(0xFF16A34A))
                                }
                            }

                            Card(
                                shape = RoundedCornerShape(16.dp),
                                colors = CardDefaults.cardColors(containerColor = MaterialTheme.colorScheme.surface)
                            ) {
                                Column {
                                    items.forEachIndexed { idx, rec ->
                                        TransactionRowItem(
                                            record = rec,
                                            prefs = prefs,
                                            onClick = { editingRecord = rec }
                                        )
                                        if (idx < items.lastIndex) {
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
    }

    if (showAddDialog) {
        val initialWallet = activeWallets.firstOrNull { it.id == selectedWalletId }
            ?: activeWallets.firstOrNull { it.walletType == WalletType.CASH }
            ?: activeWallets.firstOrNull()
        TransactionEditorDialog(
            existing = null,
            initialWallet = initialWallet,
            activeWallets = activeWallets,
            categories = categories,
            prefs = prefs,
            onDismiss = { showAddDialog = false },
            onSave = { viewModel.saveTransaction(it) }
        )
    }

    editingRecord?.let { rec ->
        TransactionEditorDialog(
            existing = rec,
            initialWallet = null,
            activeWallets = activeWallets,
            categories = categories,
            prefs = prefs,
            onDismiss = { editingRecord = null },
            onSave = { viewModel.saveTransaction(it) },
            onDelete = { viewModel.deleteTransaction(it) }
        )
    }
}
