package com.postledger.app.ui.screens

import androidx.compose.foundation.Canvas
import androidx.compose.foundation.background
import androidx.compose.foundation.border
import androidx.compose.foundation.clickable
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.ExperimentalLayoutApi
import androidx.compose.foundation.layout.FlowRow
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
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.foundation.text.KeyboardOptions
import androidx.compose.foundation.verticalScroll
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.filled.Add
import androidx.compose.material.icons.filled.ChevronLeft
import androidx.compose.material.icons.filled.ChevronRight
import androidx.compose.material.icons.filled.Close
import androidx.compose.material.icons.filled.ConfirmationNumber
import androidx.compose.material.icons.filled.DirectionsCar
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
import androidx.compose.material3.OutlinedTextField
import androidx.compose.material3.Scaffold
import androidx.compose.material3.SegmentedButton
import androidx.compose.material3.SegmentedButtonDefaults
import androidx.compose.material3.SingleChoiceSegmentedButtonRow
import androidx.compose.material3.Surface
import androidx.compose.material3.Switch
import androidx.compose.material3.Text
import androidx.compose.material3.TextButton
import androidx.compose.material3.TopAppBar
import androidx.compose.runtime.Composable
import androidx.compose.runtime.collectAsState
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableIntStateOf
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.StrokeCap
import androidx.compose.ui.graphics.drawscope.Stroke
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.input.KeyboardType
import androidx.compose.ui.text.style.TextAlign
import androidx.compose.ui.text.style.TextOverflow
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import androidx.compose.ui.window.Dialog
import androidx.compose.ui.window.DialogProperties
import com.postledger.app.data.CategoryItemEntity
import com.postledger.app.data.TicketDiscountType
import com.postledger.app.data.TransactionKind
import com.postledger.app.data.TransactionRecordEntity
import com.postledger.app.data.TransactionSource
import com.postledger.app.data.TransportQuarter
import com.postledger.app.data.WalletAccountEntity
import com.postledger.app.data.WalletType
import com.postledger.app.service.AppPrefsState
import com.postledger.app.service.CurrencyFormatter
import com.postledger.app.service.LedgerCalculations
import com.postledger.app.ui.components.CategoryIconMapper
import com.postledger.app.ui.components.TransactionEditorDialog
import com.postledger.app.ui.components.TransactionRowItem
import com.postledger.app.ui.theme.parseHexColor
import com.postledger.app.viewmodel.PostLedgerViewModel
import java.time.Instant
import java.time.LocalDate
import java.time.ZoneId
import kotlin.math.abs
import kotlin.math.max

private data class QuickTicketPreset(
    val id: String,
    val label: String,
    val baseAmount: Double,
    val isNonReserved: Boolean,
    val nonReservedDeduction: Double,
    val categoryName: String
) {
    val displayPrice: Double get() = if (isNonReserved) max(0.0, baseAmount - nonReservedDeduction) else baseAmount

    companion object {
        val defaults = listOf(
            QuickTicketPreset("banqiao_yunlin", "板橋->雲林[thsr]", 900.0, false, 30.0, "高鐵"),
            QuickTicketPreset("banqiao_yunlin_free", "板橋->雲林[thsr][自由座]", 900.0, true, 30.0, "高鐵"),
            QuickTicketPreset("yunlin_banqiao", "雲林->板橋[thsr]", 900.0, false, 30.0, "高鐵"),
            QuickTicketPreset("yunlin_banqiao_free", "雲林->板橋[thsr][自由座]", 900.0, true, 30.0, "高鐵")
        )
    }
}

@OptIn(ExperimentalMaterial3Api::class)
@Composable
fun AnalyticsScreen(viewModel: PostLedgerViewModel) {
    val transactions by viewModel.transactions.collectAsState()
    val wallets by viewModel.wallets.collectAsState()
    val categories by viewModel.categories.collectAsState()
    val prefs by viewModel.prefsState.collectAsState()

    val primaryColor = parseHexColor(prefs.primaryHex)
    val buttonColor = parseHexColor(prefs.effectiveButtonHex)
    val chartColor = parseHexColor(prefs.effectiveChartHex)
    val cashColor = parseHexColor(prefs.effectiveCashHex, Color(0xFFD97706))

    val activeWallets = remember(wallets) {
        val banks = wallets.filter { it.walletType == WalletType.BANK && it.isVisibleOnDashboard }
            .sortedWith(compareBy<WalletAccountEntity> { it.sortOrder }.thenBy { it.createdAtMillis })
        val cash = wallets.filter { it.walletType == WalletType.CASH && it.isVisibleOnDashboard }
            .sortedWith(compareBy<WalletAccountEntity> { it.sortOrder }.thenBy { it.createdAtMillis })
        banks + cash
    }

    var selectedYear by remember { mutableIntStateOf(LocalDate.now().year) }
    var selectedMonth by remember { mutableIntStateOf(LocalDate.now().monthValue) }
    var walletFilterId by remember { mutableStateOf<String?>(null) }
    var categoryScopeIsMonth by remember { mutableStateOf(true) }
    var walletMenuOpen by remember { mutableStateOf(false) }
    var monthMenuOpen by remember { mutableStateOf(false) }
    var inspectedQuarter by remember { mutableStateOf<TransportQuarter?>(null) }
    var showQuickTicketDialog by remember { mutableStateOf(false) }
    var showTicketHistoryDialog by remember { mutableStateOf(false) }
    var editingRecord by remember { mutableStateOf<TransactionRecordEntity?>(null) }

    val quarterStats = remember(transactions, selectedYear, walletFilterId, wallets) {
        LedgerCalculations.transportQuarterlyStats(transactions, selectedYear, walletFilterId, wallets)
    }
    val monthlyStats = remember(transactions, selectedYear, walletFilterId, wallets) {
        LedgerCalculations.transportMonthlyStats(transactions, selectedYear, walletFilterId, wallets)
    }
    val yearTicketRecords = remember(transactions, selectedYear, walletFilterId, wallets) {
        LedgerCalculations.transportTicketRecords(transactions, selectedYear, walletFilterId, wallets)
    }
    val annualTransportTotal = remember(quarterStats) { quarterStats.sumOf { it.total } }
    val annualTicketTotal = remember(yearTicketRecords) { yearTicketRecords.sumOf { abs(it.amount) } }
    val annualNonLedgerTickets = remember(yearTicketRecords) {
        yearTicketRecords.filter { it.excludeFromIncomeExpense }.sumOf { abs(it.amount) }
    }
    val categoryStats = remember(transactions, selectedYear, selectedMonth, categoryScopeIsMonth, walletFilterId, wallets) {
        LedgerCalculations.categorySpendingStats(
            transactions = transactions,
            year = selectedYear,
            month = if (categoryScopeIsMonth) selectedMonth else null,
            walletAccountIdFilter = walletFilterId,
            allWallets = wallets
        )
    }

    Scaffold(
        topBar = {
            TopAppBar(
                title = { Text("統計分析", fontWeight = FontWeight.Bold) },
                actions = {
                    TextButton(onClick = { showQuickTicketDialog = true }) {
                        Icon(Icons.Default.ConfirmationNumber, null, tint = buttonColor, modifier = Modifier.size(18.dp))
                        Spacer(Modifier.width(4.dp))
                        Text("新增車票", color = buttonColor, fontWeight = FontWeight.Bold)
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
            // Year & Wallet Scope Card
            item {
                Card(
                    shape = RoundedCornerShape(16.dp),
                    colors = CardDefaults.cardColors(containerColor = MaterialTheme.colorScheme.surface)
                ) {
                    Column(Modifier.padding(14.dp), verticalArrangement = Arrangement.spacedBy(8.dp)) {
                        Row(
                            modifier = Modifier.fillMaxWidth(),
                            horizontalArrangement = Arrangement.SpaceBetween,
                            verticalAlignment = Alignment.CenterVertically
                        ) {
                            IconButton(onClick = { selectedYear -= 1 }) {
                                Icon(Icons.Default.ChevronLeft, null, tint = primaryColor)
                            }
                            Text("$selectedYear 年", style = MaterialTheme.typography.titleMedium, fontWeight = FontWeight.Bold)
                            IconButton(onClick = { selectedYear += 1 }) {
                                Icon(Icons.Default.ChevronRight, null, tint = primaryColor)
                            }
                        }

                        Row(
                            modifier = Modifier.fillMaxWidth(),
                            horizontalArrangement = Arrangement.SpaceBetween,
                            verticalAlignment = Alignment.CenterVertically
                        ) {
                            Text("統計錢包範圍", style = MaterialTheme.typography.bodyMedium, color = MaterialTheme.colorScheme.onSurfaceVariant)
                            Box {
                                val label = activeWallets.firstOrNull { it.id == walletFilterId }?.name ?: "全部錢包"
                                TextButton(onClick = { walletMenuOpen = true }) {
                                    Text(label, color = buttonColor, fontWeight = FontWeight.SemiBold)
                                }
                                DropdownMenu(expanded = walletMenuOpen, onDismissRequest = { walletMenuOpen = false }) {
                                    DropdownMenuItem(text = { Text("全部錢包") }, onClick = { walletFilterId = null; walletMenuOpen = false })
                                    activeWallets.forEach { w ->
                                        DropdownMenuItem(text = { Text(w.name) }, onClick = { walletFilterId = w.id; walletMenuOpen = false })
                                    }
                                }
                            }
                        }
                    }
                }
            }

            // Transport Quarter Section + Ticket Total + Quick Add Ticket Button
            item {
                Card(
                    shape = RoundedCornerShape(16.dp),
                    colors = CardDefaults.cardColors(containerColor = MaterialTheme.colorScheme.surface)
                ) {
                    Column(Modifier.padding(16.dp), verticalArrangement = Arrangement.spacedBy(12.dp)) {
                        Row(
                            modifier = Modifier.fillMaxWidth(),
                            horizontalArrangement = Arrangement.SpaceBetween,
                            verticalAlignment = Alignment.CenterVertically
                        ) {
                            Row(verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(6.dp)) {
                                Icon(Icons.Default.DirectionsCar, null, modifier = Modifier.size(20.dp))
                                Text("交通費季度總支出", style = MaterialTheme.typography.titleMedium, fontWeight = FontWeight.Bold)
                            }
                            Row(
                                verticalAlignment = Alignment.CenterVertically,
                                horizontalArrangement = Arrangement.spacedBy(3.dp),
                                modifier = Modifier
                                    .clip(CircleShape)
                                    .background(buttonColor)
                                    .clickable { showQuickTicketDialog = true }
                                    .padding(horizontal = 10.dp, vertical = 6.dp)
                            ) {
                                Icon(Icons.Default.Add, null, tint = Color.White, modifier = Modifier.size(14.dp))
                                Text("新增車票", color = Color.White, fontSize = 12.sp, fontWeight = FontWeight.Bold)
                            }
                        }

                        // Annual Transport + Ticket Total Summary
                        Row(
                            modifier = Modifier
                                .fillMaxWidth()
                                .clip(RoundedCornerShape(12.dp))
                                .background(MaterialTheme.colorScheme.surfaceVariant.copy(alpha = 0.55f))
                                .padding(12.dp),
                            horizontalArrangement = Arrangement.spacedBy(12.dp),
                            verticalAlignment = Alignment.CenterVertically
                        ) {
                            Column(modifier = Modifier.weight(1f)) {
                                Text("$selectedYear 年交通總花費", fontSize = 11.sp, color = MaterialTheme.colorScheme.onSurfaceVariant)
                                Text(CurrencyFormatter.format(annualTransportTotal), fontWeight = FontWeight.Bold, style = MaterialTheme.typography.titleMedium)
                            }
                            Column(
                                modifier = Modifier
                                    .weight(1f)
                                    .clickable { showTicketHistoryDialog = true }
                            ) {
                                Row(verticalAlignment = Alignment.CenterVertically) {
                                    Text("車票總計（${yearTicketRecords.size} 張）", fontSize = 11.sp, color = MaterialTheme.colorScheme.onSurfaceVariant)
                                    Icon(Icons.Default.ChevronRight, null, tint = primaryColor, modifier = Modifier.size(14.dp))
                                }
                                Text(CurrencyFormatter.format(annualTicketTotal), fontWeight = FontWeight.Bold, color = chartColor, style = MaterialTheme.typography.titleMedium)
                                if (annualNonLedgerTickets > 0) {
                                    Text("含未入收支 ${CurrencyFormatter.format(annualNonLedgerTickets)}", fontSize = 10.sp, color = Color(0xFF4F46E5))
                                }
                            }
                        }

                        // 4-Quarter Bar Chart
                        val maxQuarter = max(quarterStats.maxOfOrNull { it.total } ?: 0.0, 1.0)
                        Row(
                            modifier = Modifier
                                .fillMaxWidth()
                                .height(130.dp),
                            horizontalArrangement = Arrangement.spacedBy(12.dp),
                            verticalAlignment = Alignment.Bottom
                        ) {
                            quarterStats.forEach { stat ->
                                val ratio = if (stat.total > 0) max(0.08f, (stat.total / maxQuarter).toFloat()) else 0f
                                Column(
                                    modifier = Modifier
                                        .weight(1f)
                                        .clickable { inspectedQuarter = stat.quarter },
                                    horizontalAlignment = Alignment.CenterHorizontally,
                                    verticalArrangement = Arrangement.Bottom
                                ) {
                                    if (stat.total > 0) {
                                        Text(
                                            CurrencyFormatter.format(stat.total),
                                            fontSize = 10.sp,
                                            color = MaterialTheme.colorScheme.onSurfaceVariant,
                                            maxLines = 1,
                                            overflow = TextOverflow.Ellipsis
                                        )
                                    }
                                    Spacer(Modifier.height(4.dp))
                                    Box(
                                        modifier = Modifier
                                            .fillMaxWidth(0.65f)
                                            .height(max(6f, 84f * ratio).dp)
                                            .clip(RoundedCornerShape(topStart = 6.dp, topEnd = 6.dp))
                                            .background(if (stat.total > 0) chartColor else MaterialTheme.colorScheme.surfaceVariant)
                                    )
                                    Spacer(Modifier.height(4.dp))
                                    Text(stat.quarter.title, fontWeight = FontWeight.Bold, fontSize = 12.sp)
                                    Text(stat.quarter.subtitle, fontSize = 10.sp, color = MaterialTheme.colorScheme.onSurfaceVariant)
                                }
                            }
                        }

                        // 2x2 Quarter Cards
                        Column(verticalArrangement = Arrangement.spacedBy(10.dp)) {
                            quarterStats.chunked(2).forEach { pair ->
                                Row(modifier = Modifier.fillMaxWidth(), horizontalArrangement = Arrangement.spacedBy(10.dp)) {
                                    pair.forEach { stat ->
                                        Surface(
                                            shape = RoundedCornerShape(12.dp),
                                            color = MaterialTheme.colorScheme.surfaceVariant.copy(alpha = 0.45f),
                                            onClick = { inspectedQuarter = stat.quarter },
                                            modifier = Modifier.weight(1f)
                                        ) {
                                            Column(Modifier.padding(12.dp), verticalArrangement = Arrangement.spacedBy(4.dp)) {
                                                Row(
                                                    modifier = Modifier.fillMaxWidth(),
                                                    horizontalArrangement = Arrangement.SpaceBetween,
                                                    verticalAlignment = Alignment.CenterVertically
                                                ) {
                                                    Text("${stat.quarter.title} ${stat.quarter.subtitle}", fontWeight = FontWeight.Bold, color = chartColor, fontSize = 13.sp)
                                                    Icon(Icons.Default.ChevronRight, null, modifier = Modifier.size(14.dp), tint = MaterialTheme.colorScheme.onSurfaceVariant)
                                                }
                                                Text(CurrencyFormatter.format(stat.total), fontWeight = FontWeight.Bold, style = MaterialTheme.typography.titleMedium)
                                                Text("油費：${CurrencyFormatter.format(stat.fuelTotal)}", fontSize = 11.sp, color = MaterialTheme.colorScheme.onSurfaceVariant)
                                                Text("三鐵／票：${CurrencyFormatter.format(stat.ticketTotal)}", fontSize = 11.sp, color = MaterialTheme.colorScheme.onSurfaceVariant)
                                                if (stat.otherTransportTotal > 0) {
                                                    Text("其他：${CurrencyFormatter.format(stat.otherTransportTotal)}", fontSize = 11.sp, color = MaterialTheme.colorScheme.onSurfaceVariant)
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

            // Monthly Transport Breakdown
            item {
                Card(
                    shape = RoundedCornerShape(16.dp),
                    colors = CardDefaults.cardColors(containerColor = MaterialTheme.colorScheme.surface)
                ) {
                    Column(Modifier.padding(16.dp), verticalArrangement = Arrangement.spacedBy(10.dp)) {
                        Text("交通費每月總支出", style = MaterialTheme.typography.titleMedium, fontWeight = FontWeight.Bold)
                        val maxMonth = max(monthlyStats.maxOfOrNull { it.total } ?: 0.0, 1.0)
                        Row(
                            modifier = Modifier
                                .fillMaxWidth()
                                .height(110.dp),
                            horizontalArrangement = Arrangement.spacedBy(4.dp),
                            verticalAlignment = Alignment.Bottom
                        ) {
                            monthlyStats.forEach { m ->
                                val ratio = if (m.total > 0) max(0.08f, (m.total / maxMonth).toFloat()) else 0f
                                Column(
                                    modifier = Modifier.weight(1f),
                                    horizontalAlignment = Alignment.CenterHorizontally,
                                    verticalArrangement = Arrangement.Bottom
                                ) {
                                    Box(
                                        modifier = Modifier
                                            .fillMaxWidth(0.75f)
                                            .height(max(4f, 82f * ratio).dp)
                                            .clip(RoundedCornerShape(topStart = 4.dp, topEnd = 4.dp))
                                            .background(if (m.total > 0) cashColor else MaterialTheme.colorScheme.surfaceVariant)
                                    )
                                    Spacer(Modifier.height(4.dp))
                                    Text("${m.month}", fontSize = 10.sp, color = MaterialTheme.colorScheme.onSurfaceVariant)
                                }
                            }
                        }

                        val nonZero = monthlyStats.filter { it.total > 0 }
                        if (nonZero.isEmpty()) {
                            Text("$selectedYear 年尚無交通費紀錄", style = MaterialTheme.typography.bodySmall, color = MaterialTheme.colorScheme.onSurfaceVariant)
                        } else {
                            nonZero.forEach { item ->
                                Row(
                                    modifier = Modifier.fillMaxWidth(),
                                    horizontalArrangement = Arrangement.SpaceBetween,
                                    verticalAlignment = Alignment.CenterVertically
                                ) {
                                    Text(item.label, fontWeight = FontWeight.Medium, modifier = Modifier.width(42.dp))
                                    Text(
                                        "油 ${CurrencyFormatter.format(item.fuelTotal)}・票 ${CurrencyFormatter.format(item.ticketTotal)}",
                                        style = MaterialTheme.typography.bodySmall,
                                        color = MaterialTheme.colorScheme.onSurfaceVariant,
                                        modifier = Modifier.weight(1f)
                                    )
                                    Text(CurrencyFormatter.format(item.total), fontWeight = FontWeight.Bold)
                                }
                            }
                        }
                    }
                }
            }

            // All Categories Donut & Ranking
            item {
                Card(
                    shape = RoundedCornerShape(16.dp),
                    colors = CardDefaults.cardColors(containerColor = MaterialTheme.colorScheme.surface)
                ) {
                    Column(Modifier.padding(16.dp), verticalArrangement = Arrangement.spacedBy(12.dp)) {
                        Row(
                            modifier = Modifier.fillMaxWidth(),
                            horizontalArrangement = Arrangement.SpaceBetween,
                            verticalAlignment = Alignment.CenterVertically
                        ) {
                            Text("全部分類支出統計", style = MaterialTheme.typography.titleMedium, fontWeight = FontWeight.Bold)
                            SingleChoiceSegmentedButtonRow {
                                listOf(true to "單月", false to "全年").forEachIndexed { idx, (isMonth, label) ->
                                    SegmentedButton(
                                        selected = categoryScopeIsMonth == isMonth,
                                        onClick = { categoryScopeIsMonth = isMonth },
                                        shape = SegmentedButtonDefaults.itemShape(idx, 2)
                                    ) { Text(label, fontSize = 12.sp) }
                                }
                            }
                        }

                        if (categoryScopeIsMonth) {
                            Box {
                                TextButton(onClick = { monthMenuOpen = true }) {
                                    Text("$selectedMonth 月 ▾", color = buttonColor, fontWeight = FontWeight.SemiBold)
                                }
                                DropdownMenu(expanded = monthMenuOpen, onDismissRequest = { monthMenuOpen = false }) {
                                    (1..12).forEach { m ->
                                        DropdownMenuItem(text = { Text("$m 月") }, onClick = { selectedMonth = m; monthMenuOpen = false })
                                    }
                                }
                            }
                        }

                        if (categoryStats.isEmpty()) {
                            Text("此區間尚無支出資料", style = MaterialTheme.typography.bodyMedium, color = MaterialTheme.colorScheme.onSurfaceVariant)
                        } else {
                            val totalExpense = categoryStats.sumOf { it.total }
                            val palette = listOf(
                                chartColor, Color(0xFFF97316), Color(0xFF3B82F6), Color(0xFF8B5CF6),
                                Color(0xFFEC4899), Color(0xFF10B981), Color(0xFFEAB308), Color(0xFF64748B)
                            )

                            Box(
                                modifier = Modifier
                                    .fillMaxWidth()
                                    .height(170.dp),
                                contentAlignment = Alignment.Center
                            ) {
                                Canvas(modifier = Modifier.size(150.dp)) {
                                    var startAngle = -90f
                                    categoryStats.take(8).forEachIndexed { idx, stat ->
                                        val sweep = ((stat.total / totalExpense) * 360.0).toFloat()
                                        drawArc(
                                            color = palette[idx % palette.size],
                                            startAngle = startAngle,
                                            sweepAngle = (sweep - 1.5f).coerceAtLeast(1f),
                                            useCenter = false,
                                            style = Stroke(width = 28.dp.toPx(), cap = StrokeCap.Butt)
                                        )
                                        startAngle += sweep
                                    }
                                }
                                Column(horizontalAlignment = Alignment.CenterHorizontally) {
                                    Text("總支出", fontSize = 11.sp, color = MaterialTheme.colorScheme.onSurfaceVariant)
                                    Text(CurrencyFormatter.format(totalExpense), fontWeight = FontWeight.Bold, fontSize = 13.sp)
                                }
                            }

                            categoryStats.forEachIndexed { idx, item ->
                                val dotColor = palette[idx % palette.size]
                                Row(
                                    modifier = Modifier.fillMaxWidth(),
                                    verticalAlignment = Alignment.CenterVertically,
                                    horizontalArrangement = Arrangement.spacedBy(10.dp)
                                ) {
                                    Box(
                                        modifier = Modifier
                                            .size(30.dp)
                                            .clip(RoundedCornerShape(8.dp))
                                            .background(dotColor.copy(alpha = 0.14f)),
                                        contentAlignment = Alignment.Center
                                    ) {
                                        Icon(CategoryIconMapper.iconFor(item.icon), null, tint = dotColor, modifier = Modifier.size(16.dp))
                                    }
                                    Column(modifier = Modifier.weight(1f)) {
                                        Row(verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(6.dp)) {
                                            Text(item.categoryName, fontWeight = FontWeight.Medium)
                                            if (item.isTransport) {
                                                Text(
                                                    "交通",
                                                    fontSize = 10.sp,
                                                    color = Color(0xFFEA580C),
                                                    modifier = Modifier
                                                        .clip(CircleShape)
                                                        .background(Color(0xFFF97316).copy(alpha = 0.14f))
                                                        .padding(horizontal = 5.dp, vertical = 1.dp)
                                                )
                                            }
                                        }
                                        Text("${item.count} 筆・${"%.1f%%".format(item.percentage)}", fontSize = 11.sp, color = MaterialTheme.colorScheme.onSurfaceVariant)
                                    }
                                    Text(CurrencyFormatter.format(item.total), fontWeight = FontWeight.Bold)
                                }
                            }
                        }
                    }
                }
            }
        }
    }

    if (showQuickTicketDialog) {
        QuickAddTicketDialog(
            availableWallets = activeWallets,
            categories = categories,
            prefs = prefs,
            onDismiss = { showQuickTicketDialog = false },
            onSave = { viewModel.saveTransaction(it) }
        )
    }

    if (showTicketHistoryDialog) {
        TicketHistoryDialog(
            year = selectedYear,
            tickets = yearTicketRecords,
            prefs = prefs,
            onDismiss = { showTicketHistoryDialog = false },
            onAddTicket = {
                showTicketHistoryDialog = false
                showQuickTicketDialog = true
            },
            onEditRecord = { editingRecord = it }
        )
    }

    inspectedQuarter?.let { quarter ->
        val zone = ZoneId.systemDefault()
        val matching = remember(transactions, selectedYear, quarter, walletFilterId, wallets) {
            LedgerCalculations.filteredTransportExpenses(transactions, selectedYear, walletFilterId, wallets, zone)
                .filter { Instant.ofEpochMilli(it.dateMillis).atZone(zone).monthValue in quarter.months }
        }
        QuarterDetailDialog(
            year = selectedYear,
            quarter = quarter,
            records = matching,
            prefs = prefs,
            onDismiss = { inspectedQuarter = null },
            onEditRecord = { editingRecord = it }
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

@OptIn(ExperimentalLayoutApi::class, ExperimentalMaterial3Api::class)
@Composable
private fun QuickAddTicketDialog(
    availableWallets: List<WalletAccountEntity>,
    categories: List<CategoryItemEntity>,
    prefs: AppPrefsState,
    onDismiss: () -> Unit,
    onSave: (TransactionRecordEntity) -> Unit
) {
    val buttonColor = parseHexColor(prefs.effectiveButtonHex)
    var baseAmountText by remember { mutableStateOf("") }
    var selectedPresetId by remember { mutableStateOf<String?>(null) }
    var includeInIncomeExpense by remember { mutableStateOf(true) }
    var selectedWalletId by remember {
        mutableStateOf(availableWallets.firstOrNull { it.walletType == WalletType.CASH }?.id ?: availableWallets.firstOrNull()?.id)
    }
    var isNonReservedSeat by remember { mutableStateOf(false) }
    var nonReservedDeductionText by remember { mutableStateOf("30") }
    var isDiscountEnabled by remember { mutableStateOf(false) }
    var discountType by remember { mutableStateOf(TicketDiscountType.STUDENT) }
    var discountRateText by remember { mutableStateOf("88") }
    var selectedCategoryName by remember { mutableStateOf("高鐵") }
    var routeNote by remember { mutableStateOf("") }

    val baseAmount = (baseAmountText.replace(",", "").trim().toDoubleOrNull() ?: 0.0).coerceAtLeast(0.0)
    val deduction = (nonReservedDeductionText.replace("-", "").replace(",", "").trim().toDoubleOrNull() ?: 0.0).coerceAtLeast(0.0)
    val discountMultiplier = LedgerCalculations.parseTaiwanDiscountMultiplier(discountRateText)
    val finalPrice = LedgerCalculations.computeTicketPrice(
        baseAmount = baseAmount,
        isNonReservedSeat = isNonReservedSeat,
        nonReservedDeduction = deduction,
        isDiscountEnabled = isDiscountEnabled,
        discountText = discountRateText
    )
    val canSave = finalPrice > 0.0 && (!isDiscountEnabled || discountMultiplier != null)

    fun syncPresetWithFreeSeat(freeSeat: Boolean) {
        when {
            selectedPresetId == "banqiao_yunlin" && freeSeat -> {
                selectedPresetId = "banqiao_yunlin_free"
                routeNote = "板橋->雲林[thsr][自由座]"
            }
            selectedPresetId == "banqiao_yunlin_free" && !freeSeat -> {
                selectedPresetId = "banqiao_yunlin"
                routeNote = "板橋->雲林[thsr]"
            }
            selectedPresetId == "yunlin_banqiao" && freeSeat -> {
                selectedPresetId = "yunlin_banqiao_free"
                routeNote = "雲林->板橋[thsr][自由座]"
            }
            selectedPresetId == "yunlin_banqiao_free" && !freeSeat -> {
                selectedPresetId = "yunlin_banqiao"
                routeNote = "雲林->板橋[thsr]"
            }
        }
    }

    Dialog(onDismissRequest = onDismiss, properties = DialogProperties(usePlatformDefaultWidth = false)) {
        Surface(
            modifier = Modifier
                .fillMaxWidth(0.95f)
                .clip(RoundedCornerShape(22.dp)),
            color = MaterialTheme.colorScheme.surface
        ) {
            Column(
                modifier = Modifier
                    .verticalScroll(rememberScrollState())
                    .padding(18.dp),
                verticalArrangement = Arrangement.spacedBy(12.dp)
            ) {
                // Header + circular X button
                Row(
                    modifier = Modifier.fillMaxWidth(),
                    horizontalArrangement = Arrangement.SpaceBetween,
                    verticalAlignment = Alignment.CenterVertically
                ) {
                    Row(verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(6.dp)) {
                        Icon(Icons.Default.ConfirmationNumber, null, tint = buttonColor)
                        Text("快速新增車票", style = MaterialTheme.typography.titleMedium, fontWeight = FontWeight.Bold)
                    }
                    IconButton(onClick = onDismiss) {
                        Icon(Icons.Default.Close, contentDescription = "關閉")
                    }
                }

                // 金額 input
                OutlinedTextField(
                    value = baseAmountText,
                    onValueChange = {
                        baseAmountText = it
                        if (it.trim() != "900") selectedPresetId = null
                    },
                    label = { Text("金額 (NT$)") },
                    keyboardOptions = KeyboardOptions(keyboardType = KeyboardType.Decimal),
                    singleLine = true,
                    modifier = Modifier.fillMaxWidth()
                )

                if (baseAmount > 0 && (isNonReservedSeat || isDiscountEnabled)) {
                    Row(
                        modifier = Modifier
                            .fillMaxWidth()
                            .clip(RoundedCornerShape(10.dp))
                            .background(buttonColor.copy(alpha = 0.12f))
                            .padding(horizontal = 12.dp, vertical = 8.dp),
                        horizontalArrangement = Arrangement.SpaceBetween,
                        verticalAlignment = Alignment.CenterVertically
                    ) {
                        val breakdown = buildList {
                            add("原價 ${CurrencyFormatter.format(baseAmount)}")
                            if (isNonReservedSeat && deduction > 0) add("自由座 -${deduction.toInt()}")
                            if (isDiscountEnabled) add("${discountType.displayName} ${discountRateText.trim()}折")
                        }.joinToString(" → ")
                        Text(breakdown, fontSize = 11.sp, modifier = Modifier.weight(1f))
                        Text(CurrencyFormatter.format(finalPrice), fontWeight = FontWeight.Bold, color = buttonColor)
                    }
                }

                // 4 Quick-input THSR presets
                Text("快速輸入", style = MaterialTheme.typography.labelMedium, color = MaterialTheme.colorScheme.onSurfaceVariant)
                Column(verticalArrangement = Arrangement.spacedBy(8.dp)) {
                    QuickTicketPreset.defaults.chunked(2).forEach { rowPresets ->
                        Row(modifier = Modifier.fillMaxWidth(), horizontalArrangement = Arrangement.spacedBy(8.dp)) {
                            rowPresets.forEach { preset ->
                                val selected = selectedPresetId == preset.id
                                Surface(
                                    shape = RoundedCornerShape(10.dp),
                                    color = if (selected) buttonColor else MaterialTheme.colorScheme.surfaceVariant.copy(alpha = 0.55f),
                                    onClick = {
                                        selectedPresetId = preset.id
                                        baseAmountText = "%.0f".format(preset.baseAmount)
                                        nonReservedDeductionText = "%.0f".format(preset.nonReservedDeduction)
                                        isNonReservedSeat = preset.isNonReserved
                                        selectedCategoryName = preset.categoryName
                                        routeNote = preset.label
                                    },
                                    modifier = Modifier.weight(1f)
                                ) {
                                    Column(Modifier.padding(10.dp), verticalArrangement = Arrangement.spacedBy(2.dp)) {
                                        Text(
                                            preset.label,
                                            fontSize = 11.sp,
                                            fontWeight = FontWeight.SemiBold,
                                            color = if (selected) Color.White else MaterialTheme.colorScheme.onSurface,
                                            maxLines = 1,
                                            overflow = TextOverflow.Ellipsis
                                        )
                                        Text(
                                            "NT$ ${preset.displayPrice.toInt()}",
                                            fontSize = 11.sp,
                                            fontWeight = FontWeight.Bold,
                                            color = if (selected) Color.White.copy(alpha = 0.9f) else MaterialTheme.colorScheme.onSurfaceVariant
                                        )
                                    }
                                }
                            }
                        }
                    }
                }

                HorizontalDivider()

                // Toggle 1: 加入統計支出收入
                Row(
                    modifier = Modifier.fillMaxWidth(),
                    horizontalArrangement = Arrangement.SpaceBetween,
                    verticalAlignment = Alignment.CenterVertically
                ) {
                    Column(modifier = Modifier.weight(1f)) {
                        Text("加入統計支出收入", fontWeight = FontWeight.SemiBold)
                        Text(
                            if (includeInIncomeExpense) "計入交通統計、收支明細並扣除所選錢包餘額"
                            else "僅計入交通總花費（例如花父母的錢，不影響個人收支與餘額）",
                            fontSize = 11.sp,
                            color = MaterialTheme.colorScheme.onSurfaceVariant
                        )
                    }
                    Switch(checked = includeInIncomeExpense, onCheckedChange = { includeInIncomeExpense = it })
                }

                if (includeInIncomeExpense && availableWallets.isNotEmpty()) {
                    FlowRow(horizontalArrangement = Arrangement.spacedBy(6.dp)) {
                        availableWallets.forEach { w ->
                            FilterChip(
                                selected = selectedWalletId == w.id,
                                onClick = { selectedWalletId = w.id },
                                label = { Text(w.name, fontSize = 12.sp) }
                            )
                        }
                    }
                }

                HorizontalDivider()

                // Toggle 2: 自由座(高鐵) [-30] [Switch]
                Row(
                    modifier = Modifier.fillMaxWidth(),
                    verticalAlignment = Alignment.CenterVertically,
                    horizontalArrangement = Arrangement.spacedBy(10.dp)
                ) {
                    Text("自由座(高鐵)", fontWeight = FontWeight.SemiBold)
                    OutlinedTextField(
                        value = nonReservedDeductionText,
                        onValueChange = { nonReservedDeductionText = it },
                        prefix = { Text("-") },
                        keyboardOptions = KeyboardOptions(keyboardType = KeyboardType.Number),
                        singleLine = true,
                        modifier = Modifier.width(86.dp)
                    )
                    Spacer(Modifier.weight(1f))
                    Switch(
                        checked = isNonReservedSeat,
                        onCheckedChange = {
                            isNonReservedSeat = it
                            syncPresetWithFreeSeat(it)
                        }
                    )
                }

                HorizontalDivider()

                // Toggle 3: 折扣優惠（學生優惠 / 早鳥優惠 + 折數預填 88 折）
                Row(
                    modifier = Modifier.fillMaxWidth(),
                    horizontalArrangement = Arrangement.SpaceBetween,
                    verticalAlignment = Alignment.CenterVertically
                ) {
                    Text("折扣優惠", fontWeight = FontWeight.SemiBold)
                    Switch(checked = isDiscountEnabled, onCheckedChange = { isDiscountEnabled = it })
                }

                if (isDiscountEnabled) {
                    SingleChoiceSegmentedButtonRow(modifier = Modifier.fillMaxWidth()) {
                        TicketDiscountType.entries.forEachIndexed { idx, opt ->
                            SegmentedButton(
                                selected = discountType == opt,
                                onClick = { discountType = opt },
                                shape = SegmentedButtonDefaults.itemShape(idx, TicketDiscountType.entries.size)
                            ) { Text(opt.displayName) }
                        }
                    }

                    OutlinedTextField(
                        value = discountRateText,
                        onValueChange = { discountRateText = it },
                        label = { Text("折數（預設 88 折，可修改）") },
                        suffix = { Text("折") },
                        keyboardOptions = KeyboardOptions(keyboardType = KeyboardType.Decimal),
                        singleLine = true,
                        isError = discountMultiplier == null,
                        supportingText = {
                            Text(
                                if (discountMultiplier != null) "套用 ${discountType.displayName}（×${"%.2f".format(discountMultiplier)}）"
                                else "請輸入有效折數（例如 88、75、65 或 5）"
                            )
                        },
                        modifier = Modifier.fillMaxWidth()
                    )
                }

                // Category Chips + Route Note
                FlowRow(horizontalArrangement = Arrangement.spacedBy(6.dp)) {
                    listOf("高鐵", "台鐵", "捷運", "輕軌", "公車／客運").forEach { cat ->
                        FilterChip(
                            selected = selectedCategoryName == cat,
                            onClick = { selectedCategoryName = cat },
                            label = { Text(cat, fontSize = 12.sp) }
                        )
                    }
                }

                OutlinedTextField(
                    value = routeNote,
                    onValueChange = { routeNote = it },
                    label = { Text("路線／備註（選填）") },
                    singleLine = true,
                    modifier = Modifier.fillMaxWidth()
                )

                Button(
                    onClick = {
                        val wallet = if (includeInIncomeExpense) {
                            availableWallets.firstOrNull { it.id == selectedWalletId } ?: availableWallets.firstOrNull()
                        } else null
                        val matchedCat = categories.firstOrNull { it.name == selectedCategoryName }
                        val iconKey = matchedCat?.iconKey ?: when (selectedCategoryName) {
                            "高鐵" -> "hsr"
                            "台鐵" -> "train"
                            "捷運" -> "mrt"
                            "輕軌" -> "tram"
                            else -> "bus"
                        }
                        val noteParts = buildList {
                            val trimmed = routeNote.trim()
                            if (trimmed.isNotEmpty()) add(trimmed)
                            if (isNonReservedSeat && !trimmed.contains("自由座")) add("自由座(-${deduction.toInt()})")
                            if (isDiscountEnabled) add("${discountType.displayName} ${discountRateText.trim()}折")
                            if (!includeInIncomeExpense) add("未計入收支")
                        }.joinToString("・")

                        onSave(
                            TransactionRecordEntity(
                                walletTypeRaw = (wallet?.walletType ?: WalletType.CASH).rawValue,
                                kindRaw = TransactionKind.EXPENSE.rawValue,
                                amount = finalPrice,
                                dateMillis = System.currentTimeMillis(),
                                categoryName = matchedCat?.name ?: selectedCategoryName,
                                categoryIcon = iconKey,
                                isTransport = true,
                                note = noteParts,
                                merchant = if (selectedCategoryName == "高鐵") "台灣高鐵" else selectedCategoryName,
                                sourceRaw = TransactionSource.MANUAL.rawValue,
                                walletAccountId = wallet?.id,
                                walletNameSnapshot = if (includeInIncomeExpense) (wallet?.name ?: "現金") else "僅計交通",
                                excludeFromIncomeExpense = !includeInIncomeExpense
                            )
                        )
                        onDismiss()
                    },
                    enabled = canSave,
                    colors = ButtonDefaults.buttonColors(containerColor = buttonColor),
                    modifier = Modifier.fillMaxWidth()
                ) {
                    Text(
                        if (canSave) "新增車票・${CurrencyFormatter.format(finalPrice)}" else "請輸入有效車票金額",
                        fontWeight = FontWeight.Bold
                    )
                }
            }
        }
    }
}

@Composable
private fun TicketHistoryDialog(
    year: Int,
    tickets: List<TransactionRecordEntity>,
    prefs: AppPrefsState,
    onDismiss: () -> Unit,
    onAddTicket: () -> Unit,
    onEditRecord: (TransactionRecordEntity) -> Unit
) {
    val total = tickets.sumOf { abs(it.amount) }
    val selfPaid = tickets.filter { !it.excludeFromIncomeExpense }.sumOf { abs(it.amount) }
    val nonLedger = tickets.filter { it.excludeFromIncomeExpense }.sumOf { abs(it.amount) }

    Dialog(onDismissRequest = onDismiss, properties = DialogProperties(usePlatformDefaultWidth = false)) {
        Surface(
            modifier = Modifier
                .fillMaxWidth(0.95f)
                .clip(RoundedCornerShape(20.dp)),
            color = MaterialTheme.colorScheme.surface
        ) {
            Column(
                modifier = Modifier
                    .verticalScroll(rememberScrollState())
                    .padding(16.dp),
                verticalArrangement = Arrangement.spacedBy(10.dp)
            ) {
                Row(
                    modifier = Modifier.fillMaxWidth(),
                    horizontalArrangement = Arrangement.SpaceBetween,
                    verticalAlignment = Alignment.CenterVertically
                ) {
                    Text("$year 年車票總計（${tickets.size} 張）", style = MaterialTheme.typography.titleMedium, fontWeight = FontWeight.Bold)
                    Row {
                        TextButton(onClick = onAddTicket) { Text("＋新增") }
                        TextButton(onClick = onDismiss) { Text("完成") }
                    }
                }
                Text("總花費：${CurrencyFormatter.format(total)}", fontWeight = FontWeight.Bold)
                Text("自付（已入收支）：${CurrencyFormatter.format(selfPaid)}", style = MaterialTheme.typography.bodySmall)
                if (nonLedger > 0) {
                    Text("僅計交通（未入收支）：${CurrencyFormatter.format(nonLedger)}", style = MaterialTheme.typography.bodySmall, color = Color(0xFF4F46E5))
                }
                HorizontalDivider()
                if (tickets.isEmpty()) {
                    Text("尚無車票紀錄", modifier = Modifier.fillMaxWidth().padding(20.dp), textAlign = TextAlign.Center, color = MaterialTheme.colorScheme.onSurfaceVariant)
                } else {
                    tickets.forEachIndexed { idx, rec ->
                        TransactionRowItem(record = rec, prefs = prefs, onClick = { onEditRecord(rec) })
                        if (idx < tickets.lastIndex) HorizontalDivider()
                    }
                }
            }
        }
    }
}

@Composable
private fun QuarterDetailDialog(
    year: Int,
    quarter: TransportQuarter,
    records: List<TransactionRecordEntity>,
    prefs: AppPrefsState,
    onDismiss: () -> Unit,
    onEditRecord: (TransactionRecordEntity) -> Unit
) {
    val total = records.sumOf { abs(it.amount) }
    Dialog(onDismissRequest = onDismiss, properties = DialogProperties(usePlatformDefaultWidth = false)) {
        Surface(
            modifier = Modifier
                .fillMaxWidth(0.95f)
                .clip(RoundedCornerShape(20.dp)),
            color = MaterialTheme.colorScheme.surface
        ) {
            Column(
                modifier = Modifier
                    .verticalScroll(rememberScrollState())
                    .padding(16.dp),
                verticalArrangement = Arrangement.spacedBy(10.dp)
            ) {
                Row(
                    modifier = Modifier.fillMaxWidth(),
                    horizontalArrangement = Arrangement.SpaceBetween,
                    verticalAlignment = Alignment.CenterVertically
                ) {
                    Text("$year 年 ${quarter.fullLabel} 交通明細", style = MaterialTheme.typography.titleMedium, fontWeight = FontWeight.Bold)
                    TextButton(onClick = onDismiss) { Text("完成") }
                }
                Text("本季總計：${CurrencyFormatter.format(total)}", fontWeight = FontWeight.Bold)
                HorizontalDivider()
                if (records.isEmpty()) {
                    Text("本季尚無交通支出", modifier = Modifier.fillMaxWidth().padding(20.dp), textAlign = TextAlign.Center, color = MaterialTheme.colorScheme.onSurfaceVariant)
                } else {
                    records.forEachIndexed { idx, rec ->
                        TransactionRowItem(record = rec, prefs = prefs, onClick = { onEditRecord(rec) })
                        if (idx < records.lastIndex) HorizontalDivider()
                    }
                }
            }
        }
    }
}
