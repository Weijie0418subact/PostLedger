package com.postledger.app.ui.screens

import androidx.activity.compose.rememberLauncherForActivityResult
import androidx.activity.result.contract.ActivityResultContracts
import androidx.compose.foundation.layout.Arrangement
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
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.foundation.text.KeyboardOptions
import androidx.compose.foundation.verticalScroll
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.filled.Delete
import androidx.compose.material.icons.filled.Edit
import androidx.compose.material.icons.filled.QrCodeScanner
import androidx.compose.material.icons.filled.UploadFile
import androidx.compose.material3.AlertDialog
import androidx.compose.material3.Button
import androidx.compose.material3.ButtonDefaults
import androidx.compose.material3.Card
import androidx.compose.material3.CardDefaults
import androidx.compose.material3.ExperimentalMaterial3Api
import androidx.compose.material3.FilterChip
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
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.text.font.FontFamily
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.input.KeyboardType
import androidx.compose.ui.text.style.TextAlign
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import com.journeyapps.barcodescanner.ScanContract
import com.journeyapps.barcodescanner.ScanOptions
import com.postledger.app.data.CategoryItemEntity
import com.postledger.app.data.InvoiceRecordEntity
import com.postledger.app.data.InvoiceStatus
import com.postledger.app.data.TransactionKind
import com.postledger.app.data.WalletAccountEntity
import com.postledger.app.data.WalletType
import com.postledger.app.service.BankNotificationParser
import com.postledger.app.service.Code39Encoder
import com.postledger.app.service.CurrencyFormatter
import com.postledger.app.service.EInvoiceParser
import com.postledger.app.service.LedgerCalculations
import com.postledger.app.service.ParsedInvoice
import com.postledger.app.ui.components.Code39BarcodeView
import com.postledger.app.ui.components.DateFormatHelper
import com.postledger.app.ui.theme.parseHexColor
import com.postledger.app.viewmodel.PostLedgerViewModel

@OptIn(ExperimentalMaterial3Api::class, ExperimentalLayoutApi::class)
@Composable
fun InvoicesScreen(viewModel: PostLedgerViewModel) {
    val context = LocalContext.current
    val invoices by viewModel.invoices.collectAsState()
    val wallets by viewModel.wallets.collectAsState()
    val categories by viewModel.categories.collectAsState()
    val prefs by viewModel.prefsState.collectAsState()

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
    val cashWallet = activeCashWallets.firstOrNull()
    val activeWallets = remember(activeBanks, activeCashWallets) { activeBanks + activeCashWallets }
    val expenseCategories = remember(categories) { categories.filter { !it.isIncome && !it.isArchived } }

    var selectedStatus by remember { mutableStateOf(InvoiceStatus.PENDING) }
    var showBarcodeDialog by remember { mutableStateOf(false) }
    var showManualDialog by remember { mutableStateOf(false) }
    var importTarget by remember { mutableStateOf<Pair<InvoiceRecordEntity, WalletAccountEntity?>?>(null) }
    var ignoreTarget by remember { mutableStateOf<InvoiceRecordEntity?>(null) }

    val qrLauncher = rememberLauncherForActivityResult(ScanContract()) { result ->
        val raw = result.contents ?: return@rememberLauncherForActivityResult
        val parsed = EInvoiceParser.parseQRCode(raw)
        if (parsed != null) {
            viewModel.insertParsedInvoices(listOf(parsed)) { added ->
                viewModel.showMessage(
                    if (added > 0) "已掃描匯入發票 ${parsed.invoiceNumber}（${CurrencyFormatter.format(parsed.amount)}）"
                    else "發票 ${parsed.invoiceNumber} 已存在清單中。"
                )
            }
        } else {
            viewModel.showMessage("無法解析 QR Code，請掃描電子發票證明聯左側 QR Code。")
        }
    }

    val csvLauncher = rememberLauncherForActivityResult(ActivityResultContracts.OpenDocument()) { uri ->
        if (uri == null) return@rememberLauncherForActivityResult
        val text = runCatching {
            context.contentResolver.openInputStream(uri)?.bufferedReader(Charsets.UTF_8)?.use { it.readText() }
        }.getOrNull()
        if (text.isNullOrBlank()) {
            viewModel.showMessage("讀取 CSV 失敗，請確認檔案為 UTF-8 編碼。")
            return@rememberLauncherForActivityResult
        }
        val parsed = EInvoiceParser.parseCSV(text)
        viewModel.insertParsedInvoices(parsed) { added ->
            viewModel.showMessage(
                if (parsed.isEmpty()) "CSV 中找不到符合格式的發票資料。"
                else "成功從 CSV 匯入 $added 筆新發票（共解析 ${parsed.size} 筆）。"
            )
        }
    }

    val filtered = remember(invoices, selectedStatus) { invoices.filter { it.status == selectedStatus } }

    Scaffold(
        topBar = {
            TopAppBar(title = { Text("載具發票", fontWeight = FontWeight.Bold) })
        }
    ) { padding ->
        LazyColumn(
            modifier = Modifier
                .fillMaxSize()
                .padding(padding),
            contentPadding = PaddingValues(16.dp),
            verticalArrangement = Arrangement.spacedBy(12.dp)
        ) {
            // Mobile Carrier Code 39 Card
            item {
                Card(
                    shape = RoundedCornerShape(16.dp),
                    colors = CardDefaults.cardColors(containerColor = MaterialTheme.colorScheme.surface)
                ) {
                    Column(
                        Modifier.padding(16.dp),
                        horizontalAlignment = Alignment.CenterHorizontally,
                        verticalArrangement = Arrangement.spacedBy(10.dp)
                    ) {
                        Row(
                            modifier = Modifier.fillMaxWidth(),
                            horizontalArrangement = Arrangement.SpaceBetween,
                            verticalAlignment = Alignment.CenterVertically
                        ) {
                            Text("手機條碼載具", style = MaterialTheme.typography.titleMedium, fontWeight = FontWeight.Bold)
                            TextButton(onClick = { showBarcodeDialog = true }) { Text("編輯", color = buttonColor) }
                        }
                        Code39BarcodeView(code = prefs.carrierBarcode, modifier = Modifier.height(74.dp))
                        Text(
                            text = prefs.carrierBarcode,
                            fontFamily = FontFamily.Monospace,
                            fontWeight = FontWeight.Bold,
                            fontSize = 18.sp,
                            letterSpacing = 2.sp
                        )
                    }
                }
            }

            // Import Action Buttons
            item {
                Card(
                    shape = RoundedCornerShape(16.dp),
                    colors = CardDefaults.cardColors(containerColor = MaterialTheme.colorScheme.surface)
                ) {
                    Column(Modifier.padding(14.dp), verticalArrangement = Arrangement.spacedBy(8.dp)) {
                        Row(modifier = Modifier.fillMaxWidth(), horizontalArrangement = Arrangement.spacedBy(8.dp)) {
                            Button(
                                onClick = {
                                    val opts = ScanOptions().apply {
                                        setPrompt("請對準紙本電子發票左側 QR Code")
                                        setBeepEnabled(false)
                                        setOrientationLocked(false)
                                    }
                                    qrLauncher.launch(opts)
                                },
                                colors = ButtonDefaults.buttonColors(containerColor = buttonColor),
                                modifier = Modifier.weight(1f)
                            ) {
                                Icon(Icons.Default.QrCodeScanner, null, tint = Color.White, modifier = Modifier.size(18.dp))
                                Spacer(Modifier.width(6.dp))
                                Text("掃描 QR", color = Color.White)
                            }

                            OutlinedButton(
                                onClick = { csvLauncher.launch(arrayOf("text/*", "text/csv", "application/csv")) },
                                modifier = Modifier.weight(1f)
                            ) {
                                Icon(Icons.Default.UploadFile, null, modifier = Modifier.size(18.dp))
                                Spacer(Modifier.width(6.dp))
                                Text("匯入 CSV")
                            }
                        }

                        Row(modifier = Modifier.fillMaxWidth(), horizontalArrangement = Arrangement.spacedBy(8.dp)) {
                            OutlinedButton(
                                onClick = { showManualDialog = true },
                                modifier = Modifier.weight(1f)
                            ) {
                                Icon(Icons.Default.Edit, null, modifier = Modifier.size(16.dp))
                                Spacer(Modifier.width(6.dp))
                                Text("手動新增發票")
                            }

                            if (prefs.developerModeEnabled) {
                                OutlinedButton(
                                    onClick = {
                                        val now = System.currentTimeMillis()
                                        val samples = listOf(
                                            ParsedInvoice("XY88421035", now, "台灣中油直營站", 145.0, "95無鉛汽油"),
                                            ParsedInvoice("XY88421099", now - 3_600_000L * 3, "全家便利商店", 95.0, "大冰拿鐵、飯糰"),
                                            ParsedInvoice("XY88421120", now - 3_600_000L * 6, "饗食天堂（家人聚餐）", 2680.0, "聚餐帳單（可測試排除）")
                                        )
                                        viewModel.insertParsedInvoices(samples) { added ->
                                            viewModel.showMessage(if (added > 0) "已載入 $added 張範例發票。" else "範例發票已存在。")
                                        }
                                    },
                                    modifier = Modifier.weight(1f)
                                ) { Text("載入範例") }
                            }
                        }
                        Text(
                            "家人代付或代掃載具可點「非本人付款」排除，避免造成個人帳面誤差。",
                            fontSize = 11.sp,
                            color = MaterialTheme.colorScheme.onSurfaceVariant
                        )
                    }
                }
            }

            // Status Segmented Switch
            item {
                SingleChoiceSegmentedButtonRow(modifier = Modifier.fillMaxWidth()) {
                    InvoiceStatus.entries.forEachIndexed { idx, status ->
                        val count = invoices.count { it.status == status }
                        SegmentedButton(
                            selected = selectedStatus == status,
                            onClick = { selectedStatus = status },
                            shape = SegmentedButtonDefaults.itemShape(idx, InvoiceStatus.entries.size)
                        ) {
                            Text("${status.displayName} ($count)", fontSize = 12.sp)
                        }
                    }
                }
            }

            if (filtered.isEmpty()) {
                item {
                    Card(
                        shape = RoundedCornerShape(16.dp),
                        colors = CardDefaults.cardColors(containerColor = MaterialTheme.colorScheme.surface)
                    ) {
                        Text(
                            "目前沒有「${selectedStatus.displayName}」發票",
                            modifier = Modifier
                                .fillMaxWidth()
                                .padding(28.dp),
                            textAlign = TextAlign.Center,
                            color = MaterialTheme.colorScheme.onSurfaceVariant
                        )
                    }
                }
            } else {
                items(filtered.size, key = { filtered[it].id }) { idx ->
                    val inv = filtered[idx]
                    Card(
                        shape = RoundedCornerShape(16.dp),
                        colors = CardDefaults.cardColors(containerColor = MaterialTheme.colorScheme.surface)
                    ) {
                        Column(Modifier.padding(14.dp), verticalArrangement = Arrangement.spacedBy(8.dp)) {
                            Row(
                                modifier = Modifier.fillMaxWidth(),
                                horizontalArrangement = Arrangement.SpaceBetween,
                                verticalAlignment = Alignment.Top
                            ) {
                                Column(modifier = Modifier.weight(1f)) {
                                    Text(inv.sellerName, fontWeight = FontWeight.SemiBold)
                                    Text(
                                        "${inv.invoiceNumber} ・ ${DateFormatHelper.formatDateHeader(inv.dateMillis)}",
                                        fontSize = 11.sp,
                                        fontFamily = FontFamily.Monospace,
                                        color = MaterialTheme.colorScheme.onSurfaceVariant
                                    )
                                    if (inv.itemsSummary.isNotEmpty()) {
                                        Text(inv.itemsSummary, fontSize = 12.sp, color = MaterialTheme.colorScheme.onSurfaceVariant)
                                    }
                                }
                                Text(CurrencyFormatter.format(inv.amount), fontWeight = FontWeight.Bold, style = MaterialTheme.typography.titleMedium)
                            }

                            when (inv.status) {
                                InvoiceStatus.PENDING -> {
                                    FlowRow(horizontalArrangement = Arrangement.spacedBy(6.dp), verticalArrangement = Arrangement.spacedBy(6.dp)) {
                                        if (activeBanks.isNotEmpty()) {
                                            val defaultBank = activeBanks.firstOrNull { it.isShortcutTarget } ?: activeBanks.first()
                                            Button(
                                                onClick = { importTarget = inv to defaultBank },
                                                colors = ButtonDefaults.buttonColors(containerColor = bankColor),
                                                contentPadding = PaddingValues(horizontal = 10.dp, vertical = 4.dp)
                                            ) { Text("入銀行", fontSize = 12.sp) }
                                        }
                                        Button(
                                            onClick = { importTarget = inv to cashWallet },
                                            colors = ButtonDefaults.buttonColors(containerColor = cashColor),
                                            contentPadding = PaddingValues(horizontal = 10.dp, vertical = 4.dp)
                                        ) { Text("入現金", fontSize = 12.sp) }

                                        OutlinedButton(
                                            onClick = { ignoreTarget = inv },
                                            contentPadding = PaddingValues(horizontal = 10.dp, vertical = 4.dp)
                                        ) { Text("非本人付款", fontSize = 12.sp) }

                                        IconButton(onClick = { viewModel.deleteInvoice(inv) }) {
                                            Icon(Icons.Default.Delete, contentDescription = "刪除", tint = Color(0xFFDC2626))
                                        }
                                    }
                                }
                                InvoiceStatus.IMPORTED -> {
                                    Row(
                                        modifier = Modifier.fillMaxWidth(),
                                        horizontalArrangement = Arrangement.SpaceBetween,
                                        verticalAlignment = Alignment.CenterVertically
                                    ) {
                                        Text("✓ 已入帳至 ${inv.importedWalletName ?: "錢包"}", fontSize = 12.sp, color = Color(0xFF16A34A))
                                        OutlinedButton(
                                            onClick = { viewModel.deleteInvoice(inv) },
                                            colors = ButtonDefaults.outlinedButtonColors(contentColor = Color(0xFFDC2626))
                                        ) { Text("刪除發票與記帳", fontSize = 11.sp) }
                                    }
                                }
                                InvoiceStatus.IGNORED -> {
                                    Row(
                                        modifier = Modifier.fillMaxWidth(),
                                        horizontalArrangement = Arrangement.SpaceBetween,
                                        verticalAlignment = Alignment.CenterVertically
                                    ) {
                                        Text(inv.ignoreReason.ifBlank { "已排除" }, fontSize = 12.sp, color = MaterialTheme.colorScheme.onSurfaceVariant)
                                        OutlinedButton(onClick = { viewModel.restoreInvoiceToPending(inv) }) {
                                            Text("移回待確認", fontSize = 11.sp)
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

    if (showBarcodeDialog) {
        var draft by remember { mutableStateOf(prefs.carrierBarcode) }
        AlertDialog(
            onDismissRequest = { showBarcodeDialog = false },
            title = { Text("編輯手機條碼載具") },
            text = {
                OutlinedTextField(
                    value = draft,
                    onValueChange = { draft = it.uppercase() },
                    label = { Text("例如 /AB12345（/ 開頭共 8 碼）") },
                    singleLine = true,
                    modifier = Modifier.fillMaxWidth()
                )
            },
            confirmButton = {
                Button(
                    onClick = {
                        val cleaned = draft.trim().uppercase()
                        if (Code39Encoder.isValidMobileCarrier(cleaned)) {
                            viewModel.setCarrierBarcode(cleaned)
                            showBarcodeDialog = false
                        } else {
                            viewModel.showMessage("條碼格式錯誤：須為 / 開頭共 8 碼。")
                        }
                    },
                    colors = ButtonDefaults.buttonColors(containerColor = buttonColor)
                ) { Text("儲存") }
            },
            dismissButton = { TextButton(onClick = { showBarcodeDialog = false }) { Text("取消") } }
        )
    }

    if (showManualDialog) {
        var invNo by remember { mutableStateOf("") }
        var seller by remember { mutableStateOf("") }
        var amountText by remember { mutableStateOf("") }
        var summary by remember { mutableStateOf("") }
        val validNo = EInvoiceParser.isValidInvoiceNumber(invNo)
        val validAmt = (amountText.replace(",", "").toDoubleOrNull() ?: 0.0) > 0.0

        AlertDialog(
            onDismissRequest = { showManualDialog = false },
            title = { Text("手動新增發票") },
            text = {
                Column(verticalArrangement = Arrangement.spacedBy(8.dp)) {
                    OutlinedTextField(value = invNo, onValueChange = { invNo = it.uppercase() }, label = { Text("發票號碼（例如 AB12345678）") }, singleLine = true)
                    OutlinedTextField(value = seller, onValueChange = { seller = it }, label = { Text("商店名稱") }, singleLine = true)
                    OutlinedTextField(value = amountText, onValueChange = { amountText = it }, label = { Text("消費金額 (NT$)") }, keyboardOptions = KeyboardOptions(keyboardType = KeyboardType.Decimal), singleLine = true)
                    OutlinedTextField(value = summary, onValueChange = { summary = it }, label = { Text("品項備註（選填）") }, singleLine = true)
                }
            },
            confirmButton = {
                Button(
                    onClick = {
                        val amt = amountText.replace(",", "").toDoubleOrNull() ?: return@Button
                        val parsed = ParsedInvoice(invNo.trim().uppercase(), System.currentTimeMillis(), seller.ifBlank { "載具商店" }, amt, summary.trim())
                        viewModel.insertParsedInvoices(listOf(parsed)) { added ->
                            viewModel.showMessage(if (added > 0) "已新增發票 ${parsed.invoiceNumber}" else "發票號碼已存在")
                        }
                        showManualDialog = false
                    },
                    enabled = validNo && validAmt,
                    colors = ButtonDefaults.buttonColors(containerColor = buttonColor)
                ) { Text("新增") }
            },
            dismissButton = { TextButton(onClick = { showManualDialog = false }) { Text("取消") } }
        )
    }

    importTarget?.let { (inv, initialW) ->
        var chosenWalletId by remember(inv.id) { mutableStateOf(initialW?.id ?: activeWallets.firstOrNull()?.id) }
        val suggestedName = remember(inv.id) {
            BankNotificationParser.inferCategory("${inv.sellerName} ${inv.itemsSummary}", TransactionKind.EXPENSE).first
        }
        var chosenCatId by remember(inv.id) {
            mutableStateOf((expenseCategories.firstOrNull { it.name == suggestedName } ?: expenseCategories.firstOrNull())?.id)
        }
        var customOtherCategoryName by remember(inv.id) { mutableStateOf("") }
        val chosenCat = expenseCategories.firstOrNull { it.id == chosenCatId } ?: expenseCategories.firstOrNull()
        val isOtherChosen = chosenCat != null && LedgerCalculations.isOtherCategoryName(chosenCat.name)

        AlertDialog(
            onDismissRequest = { importTarget = null },
            title = { Text("發票入帳・${CurrencyFormatter.format(inv.amount)}") },
            text = {
                Column(
                    modifier = Modifier.verticalScroll(rememberScrollState()),
                    verticalArrangement = Arrangement.spacedBy(8.dp)
                ) {
                    Text("${inv.sellerName}（${inv.invoiceNumber}）", fontWeight = FontWeight.SemiBold)
                    Text("扣款錢包", style = MaterialTheme.typography.labelMedium)
                    FlowRow(horizontalArrangement = Arrangement.spacedBy(6.dp)) {
                        activeWallets.forEach { w ->
                            FilterChip(selected = chosenWalletId == w.id, onClick = { chosenWalletId = w.id }, label = { Text(w.name, fontSize = 12.sp) })
                        }
                    }
                    Text("消費分類", style = MaterialTheme.typography.labelMedium)
                    FlowRow(horizontalArrangement = Arrangement.spacedBy(6.dp)) {
                        expenseCategories.forEach { cat ->
                            FilterChip(selected = chosenCatId == cat.id, onClick = { chosenCatId = cat.id }, label = { Text(cat.name, fontSize = 11.sp) })
                        }
                    }
                    if (isOtherChosen) {
                        OutlinedTextField(
                            value = customOtherCategoryName,
                            onValueChange = { customOtherCategoryName = it },
                            label = { Text("自訂消費項目名稱（選填）") },
                            supportingText = { Text("留空直接按完成則維持「其他項目」", fontSize = 11.sp) },
                            singleLine = true,
                            modifier = Modifier.fillMaxWidth()
                        )
                    }
                }
            },
            confirmButton = {
                Button(
                    onClick = {
                        val w = activeWallets.firstOrNull { it.id == chosenWalletId } ?: activeWallets.firstOrNull()
                        val c = expenseCategories.firstOrNull { it.id == chosenCatId } ?: expenseCategories.firstOrNull()
                        if (w != null && c != null) {
                            val resolved = LedgerCalculations.resolveCategoryName(c.name, customOtherCategoryName)
                            viewModel.importInvoiceToWallet(inv, w, c, resolved)
                        }
                        importTarget = null
                    },
                    colors = ButtonDefaults.buttonColors(containerColor = buttonColor)
                ) { Text("完成") }
            },
            dismissButton = { TextButton(onClick = { importTarget = null }) { Text("取消") } }
        )
    }

    ignoreTarget?.let { inv ->
        AlertDialog(
            onDismissRequest = { ignoreTarget = null },
            title = { Text("排除此張發票") },
            text = {
                Column(verticalArrangement = Arrangement.spacedBy(8.dp)) {
                    Text("排除後不會計入銀行或現金餘額。")
                    OutlinedButton(onClick = { viewModel.ignoreInvoice(inv, "家人付款（不計入個人錢包）"); ignoreTarget = null }, modifier = Modifier.fillMaxWidth()) {
                        Text("家人付款／非本人消費")
                    }
                    OutlinedButton(onClick = { viewModel.ignoreInvoice(inv, "代掃載具（不計入個人錢包）"); ignoreTarget = null }, modifier = Modifier.fillMaxWidth()) {
                        Text("幫朋友代刷／代掃載具")
                    }
                    OutlinedButton(onClick = { viewModel.ignoreInvoice(inv, "公司報帳"); ignoreTarget = null }, modifier = Modifier.fillMaxWidth()) {
                        Text("公司報帳")
                    }
                }
            },
            confirmButton = {},
            dismissButton = { TextButton(onClick = { ignoreTarget = null }) { Text("取消") } }
        )
    }
}
