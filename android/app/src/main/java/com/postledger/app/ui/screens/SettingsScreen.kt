package com.postledger.app.ui.screens

import androidx.compose.foundation.Image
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
import androidx.compose.material.icons.filled.AccountBalance
import androidx.compose.material.icons.filled.Apps
import androidx.compose.material.icons.filled.Build
import androidx.compose.material.icons.filled.Category
import androidx.compose.material.icons.filled.CheckCircle
import androidx.compose.material.icons.filled.ChevronRight
import androidx.compose.material.icons.filled.CreditCard
import androidx.compose.material.icons.filled.Delete
import androidx.compose.material.icons.filled.Notifications
import androidx.compose.material.icons.filled.NotificationsActive
import androidx.compose.material.icons.filled.Palette
import androidx.compose.material3.AlertDialog
import androidx.compose.material3.Button
import androidx.compose.material3.ButtonDefaults
import androidx.compose.material3.Card
import androidx.compose.material3.CardDefaults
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
import androidx.compose.runtime.collectAsState
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.vector.ImageVector
import androidx.compose.ui.layout.ContentScale
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.res.painterResource
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.input.KeyboardType
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import androidx.compose.ui.window.Dialog
import androidx.compose.ui.window.DialogProperties
import com.postledger.app.data.AlternateAppIconOption
import com.postledger.app.data.SupportedShortcutBank
import com.postledger.app.data.TransitCardEntity
import com.postledger.app.data.WalletAccountEntity
import com.postledger.app.data.WalletType
import com.postledger.app.service.AppPreferences
import com.postledger.app.service.BankNotificationParser
import com.postledger.app.service.CurrencyFormatter
import com.postledger.app.service.LedgerCalculations
import com.postledger.app.service.NotificationAccessHelper
import com.postledger.app.ui.components.CategoryIconMapper
import com.postledger.app.ui.theme.parseHexColor
import com.postledger.app.viewmodel.PostLedgerViewModel

@OptIn(ExperimentalMaterial3Api::class)
@Composable
fun SettingsScreen(viewModel: PostLedgerViewModel) {
    val context = LocalContext.current
    val wallets by viewModel.wallets.collectAsState()
    val transactions by viewModel.transactions.collectAsState()
    val transitCards by viewModel.transitCards.collectAsState()
    val categories by viewModel.categories.collectAsState()
    val prefs by viewModel.prefsState.collectAsState()

    val primaryColor = parseHexColor(prefs.primaryHex)
    val buttonColor = parseHexColor(prefs.effectiveButtonHex)
    val activeBanks = remember(wallets) {
        wallets.filter { it.walletType == WalletType.BANK && it.isVisibleOnDashboard }
            .sortedWith(compareBy<WalletAccountEntity> { it.sortOrder }.thenBy { it.createdAtMillis })
    }
    val currentIcon = remember(prefs.activeIconKey) { AlternateAppIconOption.fromKey(prefs.activeIconKey) }
    var listenerGranted by remember { mutableStateOf(NotificationAccessHelper.isNotificationListenerEnabled(context)) }

    var showBankManager by remember { mutableStateOf(false) }
    var showTransitManager by remember { mutableStateOf(false) }
    var showAppIconPicker by remember { mutableStateOf(false) }
    var showThemeSettings by remember { mutableStateOf(false) }
    var showCategoryManager by remember { mutableStateOf(false) }
    var showNotificationGuide by remember { mutableStateOf(false) }

    Scaffold(
        topBar = { TopAppBar(title = { Text("設定", fontWeight = FontWeight.Bold) }) }
    ) { padding ->
        LazyColumn(
            modifier = Modifier
                .fillMaxSize()
                .padding(padding),
            contentPadding = PaddingValues(16.dp),
            verticalArrangement = Arrangement.spacedBy(14.dp)
        ) {
            // Section 1: Assets & Cards
            item {
                SettingsCardSection(title = "資產與卡片管理") {
                    SettingsNavRow(
                        icon = Icons.Default.AccountBalance,
                        tint = primaryColor,
                        title = "銀行帳戶管理",
                        trailingText = if (activeBanks.isEmpty()) "無" else "${activeBanks.size} 個",
                        onClick = { showBankManager = true }
                    )
                    HorizontalDivider(Modifier.padding(start = 52.dp))
                    SettingsNavRow(
                        icon = Icons.Default.CreditCard,
                        tint = primaryColor,
                        title = "電子票證（悠遊卡）管理",
                        trailingText = if (transitCards.isEmpty()) "無" else "${transitCards.size} 張",
                        onClick = { showTransitManager = true }
                    )
                    HorizontalDivider(Modifier.padding(start = 52.dp))
                    SettingsNavRow(
                        icon = Icons.Default.NotificationsActive,
                        tint = primaryColor,
                        title = "銀行通知自動收錄（郵局／中信／永豐）",
                        trailingText = if (listenerGranted) "已授權" else "去設定",
                        onClick = {
                            listenerGranted = NotificationAccessHelper.isNotificationListenerEnabled(context)
                            showNotificationGuide = true
                        }
                    )
                }
            }

            // Section 2: Appearance, Alternate App Icons & Categories
            item {
                SettingsCardSection(title = "外觀與分類") {
                    Row(
                        modifier = Modifier
                            .fillMaxWidth()
                            .clickable { showAppIconPicker = true }
                            .padding(horizontal = 14.dp, vertical = 12.dp),
                        verticalAlignment = Alignment.CenterVertically
                    ) {
                        Icon(Icons.Default.Apps, null, tint = primaryColor, modifier = Modifier.size(22.dp))
                        Spacer(Modifier.width(14.dp))
                        Text("App 圖示（替代圖標）", modifier = Modifier.weight(1f), fontWeight = FontWeight.Medium)
                        Text(currentIcon.title, fontSize = 12.sp, color = MaterialTheme.colorScheme.onSurfaceVariant)
                        Spacer(Modifier.width(8.dp))
                        Image(
                            painter = painterResource(currentIcon.previewDrawableRes),
                            contentDescription = currentIcon.title,
                            contentScale = ContentScale.Crop,
                            modifier = Modifier
                                .size(26.dp)
                                .clip(RoundedCornerShape(6.dp))
                        )
                        Icon(Icons.Default.ChevronRight, null, tint = MaterialTheme.colorScheme.onSurfaceVariant)
                    }
                    HorizontalDivider(Modifier.padding(start = 52.dp))
                    Row(
                        modifier = Modifier
                            .fillMaxWidth()
                            .clickable { showThemeSettings = true }
                            .padding(horizontal = 14.dp, vertical = 12.dp),
                        verticalAlignment = Alignment.CenterVertically
                    ) {
                        Icon(Icons.Default.Palette, null, tint = primaryColor, modifier = Modifier.size(22.dp))
                        Spacer(Modifier.width(14.dp))
                        Text("主題色與元件配色", modifier = Modifier.weight(1f), fontWeight = FontWeight.Medium)
                        Box(
                            modifier = Modifier
                                .size(18.dp)
                                .clip(CircleShape)
                                .background(primaryColor)
                        )
                        Spacer(Modifier.width(6.dp))
                        Icon(Icons.Default.ChevronRight, null, tint = MaterialTheme.colorScheme.onSurfaceVariant)
                    }
                    HorizontalDivider(Modifier.padding(start = 52.dp))
                    SettingsNavRow(
                        icon = Icons.Default.Category,
                        tint = primaryColor,
                        title = "消費與收入項目管理",
                        trailingText = "${categories.size} 項",
                        onClick = { showCategoryManager = true }
                    )
                }
            }

            // Section 3: Daily Reminder
            item {
                SettingsCardSection(title = "每日晚間記帳提醒（預設 21:00）") {
                    Row(
                        modifier = Modifier
                            .fillMaxWidth()
                            .padding(horizontal = 14.dp, vertical = 8.dp),
                        verticalAlignment = Alignment.CenterVertically
                    ) {
                        Icon(Icons.Default.Notifications, null, tint = primaryColor, modifier = Modifier.size(22.dp))
                        Spacer(Modifier.width(14.dp))
                        Column(modifier = Modifier.weight(1f)) {
                            Text("開啟每日記帳提醒", fontWeight = FontWeight.Medium)
                            Text(
                                "提醒時間：%02d:%02d".format(prefs.reminderHour, prefs.reminderMinute),
                                fontSize = 12.sp,
                                color = MaterialTheme.colorScheme.onSurfaceVariant
                            )
                        }
                        Switch(
                            checked = prefs.reminderEnabled,
                            onCheckedChange = { viewModel.updateReminder(it, prefs.reminderHour, prefs.reminderMinute) }
                        )
                    }
                    if (prefs.reminderEnabled) {
                        Row(
                            modifier = Modifier
                                .fillMaxWidth()
                                .padding(horizontal = 14.dp, vertical = 6.dp),
                            horizontalArrangement = Arrangement.spacedBy(8.dp)
                        ) {
                            OutlinedButton(onClick = { viewModel.updateReminder(true, 21, 0) }) { Text("設為 21:00", fontSize = 12.sp) }
                            OutlinedButton(onClick = { viewModel.updateReminder(true, 22, 0) }) { Text("設為 22:00", fontSize = 12.sp) }
                            if (prefs.developerModeEnabled) {
                                Button(
                                    onClick = { viewModel.sendTestReminder() },
                                    colors = ButtonDefaults.buttonColors(containerColor = buttonColor)
                                ) { Text("測試通知", fontSize = 12.sp) }
                            }
                        }
                    }
                }
            }

            // Section 4: Developer Mode
            item {
                SettingsCardSection(title = "進階與開發者模式") {
                    Row(
                        modifier = Modifier
                            .fillMaxWidth()
                            .padding(horizontal = 14.dp, vertical = 8.dp),
                        verticalAlignment = Alignment.CenterVertically
                    ) {
                        Icon(Icons.Default.Build, null, tint = primaryColor, modifier = Modifier.size(22.dp))
                        Spacer(Modifier.width(14.dp))
                        Column(modifier = Modifier.weight(1f)) {
                            Text("開發者模式", fontWeight = FontWeight.Medium)
                            Text("顯示範例發票、測試通知與解析測試工具", fontSize = 11.sp, color = MaterialTheme.colorScheme.onSurfaceVariant)
                        }
                        Switch(
                            checked = prefs.developerModeEnabled,
                            onCheckedChange = { viewModel.setDeveloperMode(it) }
                        )
                    }
                }
            }

            // Section 5: About
            item {
                SettingsCardSection(title = "關於郵袋記帳") {
                    AboutRow("App 版本", "v2.0.0 (AOS 1.0.0)")
                    HorizontalDivider(Modifier.padding(horizontal = 14.dp))
                    AboutRow("版本定位", "雙平台正式版 (iOS 2.0.0 / AOS 1.0.0)")
                    HorizontalDivider(Modifier.padding(horizontal = 14.dp))
                    AboutRow("錢包架構", "多銀行帳戶 ＋ 現金 ＋ 電子票證")
                    HorizontalDivider(Modifier.padding(horizontal = 14.dp))
                    AboutRow("交通季度", "假1(1-2) / 上(3-6) / 假2(7-8) / 下(9-12)")
                }
            }
        }
    }

    if (showBankManager) {
        BankManagerDialog(
            activeBanks = activeBanks,
            allWallets = wallets,
            transactions = transactions,
            viewModel = viewModel,
            onDismiss = { showBankManager = false }
        )
    }

    if (showTransitManager) {
        TransitCardManagerDialog(
            cards = transitCards,
            viewModel = viewModel,
            onDismiss = { showTransitManager = false }
        )
    }

    if (showAppIconPicker) {
        AppIconPickerDialog(
            activeIcon = currentIcon,
            accentColor = buttonColor,
            onSelect = { viewModel.selectAlternateAppIcon(it) },
            onDismiss = { showAppIconPicker = false }
        )
    }

    if (showThemeSettings) {
        ThemeSettingsDialog(viewModel = viewModel, onDismiss = { showThemeSettings = false })
    }

    if (showCategoryManager) {
        CategoryManagerDialog(viewModel = viewModel, onDismiss = { showCategoryManager = false })
    }

    if (showNotificationGuide) {
        BankNotificationTesterDialog(
            isListenerEnabled = listenerGranted,
            onOpenSystemSettings = {
                NotificationAccessHelper.openNotificationListenerSettings(context)
                listenerGranted = NotificationAccessHelper.isNotificationListenerEnabled(context)
            },
            viewModel = viewModel,
            onDismiss = { showNotificationGuide = false }
        )
    }
}

@Composable
private fun SettingsCardSection(title: String, content: @Composable () -> Unit) {
    Column(verticalArrangement = Arrangement.spacedBy(6.dp)) {
        Text(
            text = title,
            style = MaterialTheme.typography.labelLarge,
            color = MaterialTheme.colorScheme.onSurfaceVariant,
            modifier = Modifier.padding(horizontal = 4.dp)
        )
        Card(
            shape = RoundedCornerShape(16.dp),
            colors = CardDefaults.cardColors(containerColor = MaterialTheme.colorScheme.surface)
        ) {
            Column { content() }
        }
    }
}

@Composable
private fun SettingsNavRow(
    icon: ImageVector,
    tint: Color,
    title: String,
    trailingText: String,
    onClick: () -> Unit
) {
    Row(
        modifier = Modifier
            .fillMaxWidth()
            .clickable(onClick = onClick)
            .padding(horizontal = 14.dp, vertical = 13.dp),
        verticalAlignment = Alignment.CenterVertically
    ) {
        Icon(icon, null, tint = tint, modifier = Modifier.size(22.dp))
        Spacer(Modifier.width(14.dp))
        Text(title, modifier = Modifier.weight(1f), fontWeight = FontWeight.Medium)
        Text(trailingText, fontSize = 12.sp, color = MaterialTheme.colorScheme.onSurfaceVariant)
        Icon(Icons.Default.ChevronRight, null, tint = MaterialTheme.colorScheme.onSurfaceVariant)
    }
}

@Composable
private fun AboutRow(label: String, value: String) {
    Row(
        modifier = Modifier
            .fillMaxWidth()
            .padding(horizontal = 14.dp, vertical = 11.dp),
        horizontalArrangement = Arrangement.SpaceBetween
    ) {
        Text(label, style = MaterialTheme.typography.bodyMedium)
        Text(value, style = MaterialTheme.typography.bodySmall, color = MaterialTheme.colorScheme.onSurfaceVariant)
    }
}

@Composable
private fun AppIconPickerDialog(
    activeIcon: AlternateAppIconOption,
    accentColor: Color,
    onSelect: (AlternateAppIconOption) -> Unit,
    onDismiss: () -> Unit
) {
    Dialog(onDismissRequest = onDismiss, properties = DialogProperties(usePlatformDefaultWidth = false)) {
        Surface(
            modifier = Modifier
                .fillMaxWidth(0.94f)
                .clip(RoundedCornerShape(22.dp)),
            color = MaterialTheme.colorScheme.surface
        ) {
            Column(
                modifier = Modifier
                    .verticalScroll(rememberScrollState())
                    .padding(18.dp),
                verticalArrangement = Arrangement.spacedBy(14.dp)
            ) {
                Row(
                    modifier = Modifier.fillMaxWidth(),
                    horizontalArrangement = Arrangement.SpaceBetween,
                    verticalAlignment = Alignment.CenterVertically
                ) {
                    Text("選擇 App 圖示", style = MaterialTheme.typography.titleMedium, fontWeight = FontWeight.Bold)
                    TextButton(onClick = onDismiss) { Text("完成") }
                }

                Column(verticalArrangement = Arrangement.spacedBy(10.dp)) {
                    AlternateAppIconOption.entries.chunked(2).forEach { pair ->
                        Row(modifier = Modifier.fillMaxWidth(), horizontalArrangement = Arrangement.spacedBy(10.dp)) {
                            pair.forEach { option ->
                                val selected = option == activeIcon
                                Surface(
                                    shape = RoundedCornerShape(16.dp),
                                    color = MaterialTheme.colorScheme.surfaceVariant.copy(alpha = 0.45f),
                                    onClick = { onSelect(option) },
                                    modifier = Modifier
                                        .weight(1f)
                                        .border(
                                            width = if (selected) 2.dp else 0.dp,
                                            color = if (selected) accentColor else Color.Transparent,
                                            shape = RoundedCornerShape(16.dp)
                                        )
                                ) {
                                    Column(
                                        modifier = Modifier.padding(12.dp),
                                        horizontalAlignment = Alignment.CenterHorizontally,
                                        verticalArrangement = Arrangement.spacedBy(8.dp)
                                    ) {
                                        Box {
                                            Image(
                                                painter = painterResource(option.previewDrawableRes),
                                                contentDescription = option.title,
                                                contentScale = ContentScale.Crop,
                                                modifier = Modifier
                                                    .size(72.dp)
                                                    .clip(RoundedCornerShape(16.dp))
                                            )
                                            if (selected) {
                                                Icon(
                                                    Icons.Default.CheckCircle,
                                                    contentDescription = "已選擇",
                                                    tint = accentColor,
                                                    modifier = Modifier
                                                        .align(Alignment.TopEnd)
                                                        .size(22.dp)
                                                        .background(Color.White, CircleShape)
                                                )
                                            }
                                        }
                                        Text(option.title, fontWeight = FontWeight.SemiBold, fontSize = 13.sp)
                                        Text(option.subtitle, fontSize = 11.sp, color = MaterialTheme.colorScheme.onSurfaceVariant)
                                    }
                                }
                            }
                        }
                    }
                }

                Text(
                    "Android 切換桌面圖示時，部分啟動器（Launcher）會需要約 2–5 秒重新載入桌面捷徑。",
                    fontSize = 11.sp,
                    color = MaterialTheme.colorScheme.onSurfaceVariant
                )
            }
        }
    }
}

@OptIn(ExperimentalLayoutApi::class)
@Composable
private fun BankManagerDialog(
    activeBanks: List<WalletAccountEntity>,
    allWallets: List<WalletAccountEntity>,
    transactions: List<com.postledger.app.data.TransactionRecordEntity>,
    viewModel: PostLedgerViewModel,
    onDismiss: () -> Unit
) {
    val prefs by viewModel.prefsState.collectAsState()
    val buttonColor = parseHexColor(prefs.effectiveButtonHex)
    var editingBank by remember { mutableStateOf<WalletAccountEntity?>(null) }
    var showAddBank by remember { mutableStateOf(false) }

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
                Row(modifier = Modifier.fillMaxWidth(), horizontalArrangement = Arrangement.SpaceBetween, verticalAlignment = Alignment.CenterVertically) {
                    Text("銀行帳戶管理", style = MaterialTheme.typography.titleMedium, fontWeight = FontWeight.Bold)
                    Row {
                        TextButton(onClick = { showAddBank = true }) { Text("＋新增") }
                        TextButton(onClick = onDismiss) { Text("完成") }
                    }
                }

                if (activeBanks.isEmpty()) {
                    Text("尚未新增銀行帳戶，點右上角「＋新增」建立中華郵政、中國信託或永豐銀行。", style = MaterialTheme.typography.bodySmall, color = MaterialTheme.colorScheme.onSurfaceVariant)
                } else {
                    activeBanks.forEach { bank ->
                        val bal = LedgerCalculations.balance(bank, transactions, allWallets)
                        Row(
                            modifier = Modifier
                                .fillMaxWidth()
                                .clickable { editingBank = bank }
                                .padding(vertical = 6.dp),
                            verticalAlignment = Alignment.CenterVertically
                        ) {
                            Column(modifier = Modifier.weight(1f)) {
                                Text(bank.name + if (bank.isShortcutTarget) "（通知預設）" else "", fontWeight = FontWeight.SemiBold)
                                Text("目前餘額：${CurrencyFormatter.format(bal)}", fontSize = 12.sp, color = MaterialTheme.colorScheme.onSurfaceVariant)
                            }
                            IconButton(onClick = { viewModel.hideBank(bank) }) {
                                Icon(Icons.Default.Delete, contentDescription = "移除", tint = Color(0xFFDC2626))
                            }
                        }
                        HorizontalDivider()
                    }
                }
            }
        }
    }

    if (showAddBank || editingBank != null) {
        val target = editingBank
        var name by remember(target?.id) { mutableStateOf(target?.name ?: "") }
        var initialText by remember(target?.id) { mutableStateOf(target?.let { "%.0f".format(it.initialBalance) } ?: "0") }
        var isDefault by remember(target?.id) { mutableStateOf(target?.isShortcutTarget ?: activeBanks.isEmpty()) }
        val suggestions = listOf("中華郵政", "中國信託", "永豐銀行", "國泰世華", "台新銀行", "玉山銀行", "台灣銀行")

        AlertDialog(
            onDismissRequest = { showAddBank = false; editingBank = null },
            title = { Text(if (target == null) "新增銀行帳戶" else "編輯銀行帳戶") },
            text = {
                Column(verticalArrangement = Arrangement.spacedBy(10.dp)) {
                    OutlinedTextField(value = name, onValueChange = { name = it }, label = { Text("銀行名稱") }, singleLine = true, modifier = Modifier.fillMaxWidth())
                    FlowRow(horizontalArrangement = Arrangement.spacedBy(6.dp)) {
                        suggestions.forEach { sug ->
                            FilterChip(selected = name == sug, onClick = { name = sug }, label = { Text(sug, fontSize = 11.sp) })
                        }
                    }
                    OutlinedTextField(
                        value = initialText,
                        onValueChange = { initialText = it },
                        label = { Text("初始餘額 (NT$)") },
                        keyboardOptions = KeyboardOptions(keyboardType = KeyboardType.Decimal),
                        singleLine = true,
                        modifier = Modifier.fillMaxWidth()
                    )
                    Row(modifier = Modifier.fillMaxWidth(), horizontalArrangement = Arrangement.SpaceBetween, verticalAlignment = Alignment.CenterVertically) {
                        Text("設為通知預設匯入帳戶", style = MaterialTheme.typography.bodySmall)
                        Switch(checked = isDefault, onCheckedChange = { isDefault = it })
                    }
                }
            },
            confirmButton = {
                Button(
                    onClick = {
                        viewModel.saveBank(target, name, initialText.replace(",", "").toDoubleOrNull() ?: 0.0, isDefault)
                        showAddBank = false
                        editingBank = null
                    },
                    enabled = name.trim().isNotEmpty(),
                    colors = ButtonDefaults.buttonColors(containerColor = buttonColor)
                ) { Text("儲存") }
            },
            dismissButton = {
                TextButton(onClick = { showAddBank = false; editingBank = null }) { Text("取消") }
            }
        )
    }
}

@Composable
private fun TransitCardManagerDialog(
    cards: List<TransitCardEntity>,
    viewModel: PostLedgerViewModel,
    onDismiss: () -> Unit
) {
    val prefs by viewModel.prefsState.collectAsState()
    var editingCard by remember { mutableStateOf<TransitCardEntity?>(null) }
    var showAdd by remember { mutableStateOf(false) }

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
                Row(modifier = Modifier.fillMaxWidth(), horizontalArrangement = Arrangement.SpaceBetween, verticalAlignment = Alignment.CenterVertically) {
                    Text("電子票證管理", style = MaterialTheme.typography.titleMedium, fontWeight = FontWeight.Bold)
                    Row {
                        TextButton(onClick = { showAdd = true }) { Text("＋新增") }
                        TextButton(onClick = onDismiss) { Text("完成") }
                    }
                }

                if (cards.isEmpty()) {
                    Text("尚未新增電子票證，點右上角「＋新增」加入悠遊卡或一卡通。", style = MaterialTheme.typography.bodySmall, color = MaterialTheme.colorScheme.onSurfaceVariant)
                } else {
                    cards.forEach { card ->
                        Row(
                            modifier = Modifier
                                .fillMaxWidth()
                                .clickable { editingCard = card }
                                .padding(vertical = 6.dp),
                            verticalAlignment = Alignment.CenterVertically,
                            horizontalArrangement = Arrangement.spacedBy(10.dp)
                        ) {
                            TransitCardArtwork(
                                card = card,
                                modifier = Modifier
                                    .width(68.dp)
                                    .height(42.dp)
                                    .clip(RoundedCornerShape(7.dp))
                            )
                            Column(modifier = Modifier.weight(1f)) {
                                Text(card.displayTitle, fontWeight = FontWeight.SemiBold)
                                Text("餘額：${CurrencyFormatter.format(card.balance)}", fontSize = 12.sp, color = MaterialTheme.colorScheme.onSurfaceVariant)
                            }
                            IconButton(onClick = { viewModel.deleteTransitCard(card) }) {
                                Icon(Icons.Default.Delete, contentDescription = "刪除", tint = Color(0xFFDC2626))
                            }
                        }
                        HorizontalDivider()
                    }
                }
            }
        }
    }

    if (showAdd) {
        TransitCardEditorDialog(existing = null, viewModel = viewModel, prefs = prefs, onDismiss = { showAdd = false })
    }
    editingCard?.let { c ->
        TransitCardEditorDialog(existing = c, viewModel = viewModel, prefs = prefs, onDismiss = { editingCard = null })
    }
}

@Composable
private fun ThemeSettingsDialog(viewModel: PostLedgerViewModel, onDismiss: () -> Unit) {
    val prefs by viewModel.prefsState.collectAsState()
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
                Row(modifier = Modifier.fillMaxWidth(), horizontalArrangement = Arrangement.SpaceBetween, verticalAlignment = Alignment.CenterVertically) {
                    Text("主題色與元件配色", style = MaterialTheme.typography.titleMedium, fontWeight = FontWeight.Bold)
                    TextButton(onClick = onDismiss) { Text("完成") }
                }

                Column(verticalArrangement = Arrangement.spacedBy(8.dp)) {
                    AppPreferences.presets.chunked(2).forEach { pair ->
                        Row(modifier = Modifier.fillMaxWidth(), horizontalArrangement = Arrangement.spacedBy(8.dp)) {
                            pair.forEach { preset ->
                                val color = parseHexColor(preset.hex)
                                val selected = prefs.primaryHex.equals(preset.hex, ignoreCase = true)
                                Surface(
                                    shape = RoundedCornerShape(12.dp),
                                    color = if (selected) color.copy(alpha = 0.14f) else MaterialTheme.colorScheme.surfaceVariant.copy(alpha = 0.45f),
                                    onClick = { viewModel.applyThemePreset(preset) },
                                    modifier = Modifier
                                        .weight(1f)
                                        .border(if (selected) 1.5.dp else 0.dp, if (selected) color else Color.Transparent, RoundedCornerShape(12.dp))
                                ) {
                                    Row(Modifier.padding(10.dp), verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(8.dp)) {
                                        Box(Modifier.size(22.dp).clip(CircleShape).background(color))
                                        Column {
                                            Text(preset.name, fontSize = 12.sp, fontWeight = FontWeight.SemiBold)
                                            Text(preset.subtitle, fontSize = 10.sp, color = MaterialTheme.colorScheme.onSurfaceVariant)
                                        }
                                    }
                                }
                            }
                        }
                    }
                }

                OutlinedButton(
                    onClick = { viewModel.resetThemeToDefault() },
                    colors = ButtonDefaults.outlinedButtonColors(contentColor = Color(0xFFDC2626)),
                    modifier = Modifier.fillMaxWidth()
                ) { Text("恢復原廠預設配色") }
            }
        }
    }
}

@OptIn(ExperimentalLayoutApi::class)
@Composable
private fun CategoryManagerDialog(viewModel: PostLedgerViewModel, onDismiss: () -> Unit) {
    val categories by viewModel.categories.collectAsState()
    val prefs by viewModel.prefsState.collectAsState()
    val buttonColor = parseHexColor(prefs.effectiveButtonHex)
    var showAdd by remember { mutableStateOf(false) }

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
                verticalArrangement = Arrangement.spacedBy(10.dp)
            ) {
                Row(modifier = Modifier.fillMaxWidth(), horizontalArrangement = Arrangement.SpaceBetween, verticalAlignment = Alignment.CenterVertically) {
                    Text("消費與收入項目管理", style = MaterialTheme.typography.titleMedium, fontWeight = FontWeight.Bold)
                    Row {
                        TextButton(onClick = { showAdd = true }) { Text("＋新增") }
                        TextButton(onClick = onDismiss) { Text("完成") }
                    }
                }
                categories.filter { !it.isArchived }.forEach { cat ->
                    Row(modifier = Modifier.fillMaxWidth(), verticalAlignment = Alignment.CenterVertically) {
                        Icon(CategoryIconMapper.iconFor(cat.iconKey), null, modifier = Modifier.size(18.dp))
                        Spacer(Modifier.width(10.dp))
                        Text(cat.name, modifier = Modifier.weight(1f))
                        if (cat.isTransport) Text("交通", fontSize = 11.sp, color = Color(0xFFEA580C))
                        if (cat.isIncome) Text("收入", fontSize = 11.sp, color = Color(0xFF16A34A))
                        if (!cat.isSystemDefault) {
                            IconButton(onClick = { viewModel.deleteCategory(cat) }) {
                                Icon(Icons.Default.Delete, contentDescription = "刪除", tint = Color(0xFFDC2626), modifier = Modifier.size(18.dp))
                            }
                        }
                    }
                }
            }
        }
    }

    if (showAdd) {
        var name by remember { mutableStateOf("") }
        var isIncome by remember { mutableStateOf(false) }
        var isTransport by remember { mutableStateOf(false) }
        var iconKey by remember { mutableStateOf("other") }
        AlertDialog(
            onDismissRequest = { showAdd = false },
            title = { Text("新增項目") },
            text = {
                Column(verticalArrangement = Arrangement.spacedBy(8.dp)) {
                    OutlinedTextField(value = name, onValueChange = { name = it }, label = { Text("項目名稱") }, singleLine = true)
                    Row(modifier = Modifier.fillMaxWidth(), horizontalArrangement = Arrangement.SpaceBetween, verticalAlignment = Alignment.CenterVertically) {
                        Text("屬於收入項目")
                        Switch(checked = isIncome, onCheckedChange = { isIncome = it })
                    }
                    if (!isIncome) {
                        Row(modifier = Modifier.fillMaxWidth(), horizontalArrangement = Arrangement.SpaceBetween, verticalAlignment = Alignment.CenterVertically) {
                            Text("計入交通費月／季統計")
                            Switch(checked = isTransport, onCheckedChange = { isTransport = it })
                        }
                    }
                    FlowRow(horizontalArrangement = Arrangement.spacedBy(6.dp), verticalArrangement = Arrangement.spacedBy(6.dp)) {
                        CategoryIconMapper.selectableIcons.forEach { key ->
                            FilterChip(
                                selected = iconKey == key,
                                onClick = { iconKey = key },
                                label = { Icon(CategoryIconMapper.iconFor(key), null, modifier = Modifier.size(16.dp)) }
                            )
                        }
                    }
                }
            },
            confirmButton = {
                Button(
                    onClick = {
                        viewModel.addCategory(name, iconKey, isIncome, isTransport)
                        showAdd = false
                    },
                    enabled = name.trim().isNotEmpty(),
                    colors = ButtonDefaults.buttonColors(containerColor = buttonColor)
                ) { Text("新增") }
            },
            dismissButton = { TextButton(onClick = { showAdd = false }) { Text("取消") } }
        )
    }
}

@OptIn(ExperimentalLayoutApi::class)
@Composable
private fun BankNotificationTesterDialog(
    isListenerEnabled: Boolean,
    onOpenSystemSettings: () -> Unit,
    viewModel: PostLedgerViewModel,
    onDismiss: () -> Unit
) {
    val prefs by viewModel.prefsState.collectAsState()
    val buttonColor = parseHexColor(prefs.effectiveButtonHex)
    var selectedBank by remember { mutableStateOf(SupportedShortcutBank.AUTO) }
    var sampleTitle by remember { mutableStateOf("中國信託 Home Bank") }
    var sampleBody by remember { mutableStateOf("您尾數1234之臺幣活儲帳戶於2026/12/15 14:20轉出TWD 1,500元，帳戶餘額TWD 25,000元。") }
    var previewText by remember { mutableStateOf<String?>(null) }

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
                    .padding(18.dp),
                verticalArrangement = Arrangement.spacedBy(10.dp)
            ) {
                Row(modifier = Modifier.fillMaxWidth(), horizontalArrangement = Arrangement.SpaceBetween, verticalAlignment = Alignment.CenterVertically) {
                    Text("銀行推播自動收錄（Android）", style = MaterialTheme.typography.titleMedium, fontWeight = FontWeight.Bold)
                    TextButton(onClick = onDismiss) { Text("完成") }
                }

                Text(
                    "Android 版內建 NotificationListenerService，開啟通知存取權後即可背景自動監聽「行動郵局」、「中國信託（Home Bank）」、「永豐銀行（含 DAWHO）」推播並自動分流入帳。",
                    style = MaterialTheme.typography.bodySmall,
                    color = MaterialTheme.colorScheme.onSurfaceVariant
                )

                Button(
                    onClick = onOpenSystemSettings,
                    colors = ButtonDefaults.buttonColors(containerColor = if (isListenerEnabled) Color(0xFF16A34A) else buttonColor),
                    modifier = Modifier.fillMaxWidth()
                ) {
                    Text(if (isListenerEnabled) "✓ 已開啟通知存取權（點擊管理）" else "前往系統開啟「通知存取權」")
                }

                HorizontalDivider()
                Text("通知解析測試器", fontWeight = FontWeight.Bold)
                FlowRow(horizontalArrangement = Arrangement.spacedBy(6.dp)) {
                    SupportedShortcutBank.entries.forEach { bank ->
                        FilterChip(
                            selected = selectedBank == bank,
                            onClick = { selectedBank = bank },
                            label = { Text(bank.shortName, fontSize = 11.sp) }
                        )
                    }
                }
                OutlinedTextField(value = sampleTitle, onValueChange = { sampleTitle = it }, label = { Text("通知標題") }, singleLine = true, modifier = Modifier.fillMaxWidth())
                OutlinedTextField(value = sampleBody, onValueChange = { sampleBody = it }, label = { Text("通知內容") }, minLines = 3, modifier = Modifier.fillMaxWidth())

                Row(horizontalArrangement = Arrangement.spacedBy(8.dp)) {
                    OutlinedButton(
                        onClick = {
                            val parsed = BankNotificationParser.parse(sampleTitle, sampleBody, preferredBank = selectedBank)
                            previewText = if (parsed != null) {
                                "辨識銀行：${parsed.detectedBank.displayName}\n類型：${parsed.kind.displayName} ${CurrencyFormatter.format(parsed.amount)}\n分類：${parsed.suggestedCategory} / 商家：${parsed.merchant}\n末碼：${parsed.accountTail ?: "未偵測"}"
                            } else "無法解析出有效金額。"
                        },
                        modifier = Modifier.weight(1f)
                    ) { Text("測試解析") }
                    Button(
                        onClick = {
                            viewModel.importBankNotification(sampleTitle, sampleBody, selectedBank) { previewText = it }
                        },
                        colors = ButtonDefaults.buttonColors(containerColor = buttonColor),
                        modifier = Modifier.weight(1f)
                    ) { Text("直接匯入") }
                }

                previewText?.let {
                    Text(it, style = MaterialTheme.typography.bodySmall, color = MaterialTheme.colorScheme.primary)
                }

                FlowRow(horizontalArrangement = Arrangement.spacedBy(6.dp), verticalArrangement = Arrangement.spacedBy(6.dp)) {
                    OutlinedButton(onClick = {
                        selectedBank = SupportedShortcutBank.AUTO
                        sampleTitle = "行動郵局帳務異動"
                        sampleBody = "您的郵局帳戶***5678於2026/12/11 14:20台灣Pay消費扣款NT$135元，特約商店：台灣中油。"
                    }) { Text("郵局範本", fontSize = 11.sp) }

                    OutlinedButton(onClick = {
                        selectedBank = SupportedShortcutBank.AUTO
                        sampleTitle = "中國信託消費通知"
                        sampleBody = "您尾號8899的中國信託卡於12/15 18:45在台灣高鐵刷卡消費NT$900元。"
                    }) { Text("中信範本", fontSize = 11.sp) }

                    OutlinedButton(onClick = {
                        selectedBank = SupportedShortcutBank.AUTO
                        sampleTitle = "永豐銀行"
                        sampleBody = "【永豐銀行】您帳號***5678於2026/12/15 15:30轉出TWD 2,000元，手續費0元，帳戶餘額TWD 30,000元。"
                    }) { Text("永豐範本", fontSize = 11.sp) }

                    OutlinedButton(onClick = {
                        selectedBank = SupportedShortcutBank.AUTO
                        sampleTitle = "DAWHO 通知"
                        sampleBody = "【DAWHO】您的臺幣帳戶末四碼9012於12/15 11:20入帳NT$15,000元。"
                    }) { Text("DAWHO 範本", fontSize = 11.sp) }
                }
            }
        }
    }
}
