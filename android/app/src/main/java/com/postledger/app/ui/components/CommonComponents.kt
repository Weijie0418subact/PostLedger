package com.postledger.app.ui.components

import androidx.compose.foundation.Canvas
import androidx.compose.foundation.background
import androidx.compose.foundation.border
import androidx.compose.foundation.clickable
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.ExperimentalLayoutApi
import androidx.compose.foundation.layout.FlowRow
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.layout.width
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.foundation.text.KeyboardOptions
import androidx.compose.foundation.verticalScroll
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.filled.AccountBalance
import androidx.compose.material.icons.filled.AttachMoney
import androidx.compose.material.icons.filled.Build
import androidx.compose.material.icons.filled.Checkroom
import androidx.compose.material.icons.filled.Close
import androidx.compose.material.icons.filled.ConfirmationNumber
import androidx.compose.material.icons.filled.CreditCard
import androidx.compose.material.icons.filled.Delete
import androidx.compose.material.icons.filled.Edit
import androidx.compose.material.icons.filled.DirectionsBus
import androidx.compose.material.icons.filled.DirectionsCar
import androidx.compose.material.icons.filled.DirectionsRun
import androidx.compose.material.icons.filled.DirectionsSubway
import androidx.compose.material.icons.filled.ElectricBolt
import androidx.compose.material.icons.filled.Fastfood
import androidx.compose.material.icons.filled.Favorite
import androidx.compose.material.icons.filled.Home
import androidx.compose.material.icons.filled.Laptop
import androidx.compose.material.icons.filled.LocalCafe
import androidx.compose.material.icons.filled.LocalDining
import androidx.compose.material.icons.filled.LocalGasStation
import androidx.compose.material.icons.filled.LocalHospital
import androidx.compose.material.icons.filled.LocalParking
import androidx.compose.material.icons.filled.LocalTaxi
import androidx.compose.material.icons.filled.MenuBook
import androidx.compose.material.icons.filled.MoreHoriz
import androidx.compose.material.icons.filled.NightsStay
import androidx.compose.material.icons.filled.Pets
import androidx.compose.material.icons.filled.ReceiptLong
import androidx.compose.material.icons.filled.Redeem
import androidx.compose.material.icons.filled.Restaurant
import androidx.compose.material.icons.filled.Savings
import androidx.compose.material.icons.filled.ShoppingBasket
import androidx.compose.material.icons.filled.ShoppingCart
import androidx.compose.material.icons.filled.Star
import androidx.compose.material.icons.filled.SwapHoriz
import androidx.compose.material.icons.filled.Train
import androidx.compose.material.icons.filled.Tram
import androidx.compose.material.icons.filled.TrendingUp
import androidx.compose.material.icons.filled.Tune
import androidx.compose.material.icons.filled.Tv
import androidx.compose.material.icons.filled.Undo
import androidx.compose.material.icons.filled.WaterDrop
import androidx.compose.material.icons.filled.WbSunny
import androidx.compose.material.icons.filled.Wifi
import androidx.compose.material3.AlertDialog
import androidx.compose.material3.Button
import androidx.compose.material3.ButtonDefaults
import androidx.compose.material3.ExperimentalMaterial3Api
import androidx.compose.material3.FilterChip
import androidx.compose.material3.Icon
import androidx.compose.material3.IconButton
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.OutlinedButton
import androidx.compose.material3.OutlinedTextField
import androidx.compose.material3.SegmentedButton
import androidx.compose.material3.SegmentedButtonDefaults
import androidx.compose.material3.SingleChoiceSegmentedButtonRow
import androidx.compose.material3.Surface
import androidx.compose.material3.Switch
import androidx.compose.material3.Text
import androidx.compose.material3.TextButton
import androidx.compose.runtime.Composable
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.geometry.Offset
import androidx.compose.ui.geometry.Size
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.vector.ImageVector
import androidx.compose.ui.text.font.FontFamily
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.input.KeyboardType
import androidx.compose.ui.text.style.TextOverflow
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import androidx.compose.ui.window.Dialog
import androidx.compose.ui.window.DialogProperties
import com.postledger.app.data.CategoryItemEntity
import com.postledger.app.data.TransactionKind
import com.postledger.app.data.TransactionRecordEntity
import com.postledger.app.data.TransactionSource
import com.postledger.app.data.WalletAccountEntity
import com.postledger.app.data.WalletType
import com.postledger.app.service.AppPrefsState
import com.postledger.app.service.Code39Encoder
import com.postledger.app.service.CurrencyFormatter
import com.postledger.app.service.LedgerCalculations
import com.postledger.app.ui.theme.parseHexColor
import java.time.Instant
import java.time.ZoneId
import java.time.format.DateTimeFormatter
import kotlin.math.abs

object AppVersionInfo {
    const val DISPLAY_VERSION = "v2.0.2"
    const val BUILD_BADGE_TEXT = "build9"
    const val VERSION_STRING = "v2.0.2[build9]"
}

@Composable
fun AppVersionBadgeRow(
    tint: Color,
    versionFontSize: androidx.compose.ui.unit.TextUnit = 13.sp,
    badgeFontSize: androidx.compose.ui.unit.TextUnit = 11.sp,
    monospace: Boolean = false
) {
    val family = if (monospace) FontFamily.Monospace else FontFamily.Default
    Row(
        verticalAlignment = Alignment.CenterVertically,
        horizontalArrangement = Arrangement.spacedBy(6.dp)
    ) {
        Text(
            text = AppVersionInfo.DISPLAY_VERSION,
            fontSize = versionFontSize,
            fontFamily = family,
            color = MaterialTheme.colorScheme.onSurfaceVariant
        )
        Box(
            modifier = Modifier
                .clip(RoundedCornerShape(6.dp))
                .background(tint.copy(alpha = 0.14f))
                .border(0.8.dp, tint.copy(alpha = 0.30f), RoundedCornerShape(6.dp))
                .padding(horizontal = 7.dp, vertical = 2.dp)
        ) {
            Text(
                text = AppVersionInfo.BUILD_BADGE_TEXT,
                fontSize = badgeFontSize,
                fontFamily = FontFamily.Monospace,
                fontWeight = FontWeight.SemiBold,
                color = tint
            )
        }
    }
}

object CategoryIconMapper {
    fun iconFor(key: String): ImageVector = when (key) {
        "fuel" -> Icons.Default.LocalGasStation
        "train" -> Icons.Default.Train
        "hsr" -> Icons.Default.ConfirmationNumber
        "mrt" -> Icons.Default.DirectionsSubway
        "tram" -> Icons.Default.Tram
        "bus" -> Icons.Default.DirectionsBus
        "parking" -> Icons.Default.LocalParking
        "wrench" -> Icons.Default.Build
        "taxi" -> Icons.Default.LocalTaxi
        "car" -> Icons.Default.DirectionsCar
        "breakfast" -> Icons.Default.WbSunny
        "lunch" -> Icons.Default.Restaurant
        "dinner" -> Icons.Default.NightsStay
        "drink" -> Icons.Default.LocalCafe
        "snack" -> Icons.Default.Fastfood
        "dining" -> Icons.Default.LocalDining
        "grocery" -> Icons.Default.ShoppingBasket
        "bolt" -> Icons.Default.ElectricBolt
        "water" -> Icons.Default.WaterDrop
        "home" -> Icons.Default.Home
        "wifi" -> Icons.Default.Wifi
        "cart" -> Icons.Default.ShoppingCart
        "clothing" -> Icons.Default.Checkroom
        "medical" -> Icons.Default.LocalHospital
        "tv" -> Icons.Default.Tv
        "device" -> Icons.Default.Laptop
        "book" -> Icons.Default.MenuBook
        "gift" -> Icons.Default.Redeem
        "fitness" -> Icons.Default.DirectionsRun
        "pet" -> Icons.Default.Pets
        "fee" -> Icons.Default.ReceiptLong
        "salary" -> Icons.Default.AttachMoney
        "allowance" -> Icons.Default.Favorite
        "invest" -> Icons.Default.TrendingUp
        "refund" -> Icons.Default.Undo
        "prize" -> Icons.Default.Star
        "income" -> Icons.Default.Savings
        "tune" -> Icons.Default.Tune
        "transfer_out", "transfer_in" -> Icons.Default.SwapHoriz
        else -> Icons.Default.MoreHoriz
    }

    val selectableIcons = listOf(
        "fuel", "hsr", "train", "bus", "car", "drink", "lunch",
        "bolt", "cart", "home", "gift", "medical", "book", "tv", "pet", "other"
    )
}

object DateFormatHelper {
    private val dateTimeFmt = DateTimeFormatter.ofPattern("yyyy/MM/dd HH:mm")
    private val dateOnlyFmt = DateTimeFormatter.ofPattern("yyyy/MM/dd (E)")

    fun formatDateTime(millis: Long): String =
        Instant.ofEpochMilli(millis).atZone(ZoneId.systemDefault()).format(dateTimeFmt)

    fun formatDateHeader(millis: Long): String =
        Instant.ofEpochMilli(millis).atZone(ZoneId.systemDefault()).format(dateOnlyFmt)
}

@Composable
fun TransactionRowItem(
    record: TransactionRecordEntity,
    prefs: AppPrefsState,
    onClick: () -> Unit,
    modifier: Modifier = Modifier
) {
    val badgeColor = when {
        record.excludeFromIncomeExpense -> Color(0xFF4F46E5)
        record.walletType == WalletType.BANK -> parseHexColor(prefs.effectiveBankHex)
        else -> parseHexColor(prefs.effectiveCashHex, Color(0xFFD97706))
    }

    val amountColor = when {
        record.excludeFromIncomeExpense -> Color(0xFF4F46E5)
        record.kind == TransactionKind.INCOME -> Color(0xFF16A34A)
        record.kind == TransactionKind.RECONCILIATION -> if (record.amount >= 0) Color(0xFF0D9488) else Color(0xFFEA580C)
        record.kind == TransactionKind.TRANSFER -> MaterialTheme.colorScheme.onSurfaceVariant
        else -> MaterialTheme.colorScheme.onSurface
    }

    val amountText = if (record.excludeFromIncomeExpense) {
        CurrencyFormatter.format(abs(record.amount))
    } else {
        CurrencyFormatter.format(record.signedImpact, showSign = true)
    }

    Row(
        modifier = modifier
            .fillMaxWidth()
            .clickable(onClick = onClick)
            .padding(horizontal = 14.dp, vertical = 10.dp),
        verticalAlignment = Alignment.CenterVertically
    ) {
        Box(
            modifier = Modifier
                .size(40.dp)
                .clip(RoundedCornerShape(10.dp))
                .background(badgeColor.copy(alpha = 0.14f)),
            contentAlignment = Alignment.Center
        ) {
            Icon(
                imageVector = CategoryIconMapper.iconFor(record.categoryIcon),
                contentDescription = record.categoryName,
                tint = badgeColor,
                modifier = Modifier.size(20.dp)
            )
        }

        Spacer(Modifier.width(12.dp))

        Column(modifier = Modifier.weight(1f)) {
            Row(verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(6.dp)) {
                Text(
                    text = record.categoryName,
                    style = MaterialTheme.typography.bodyMedium,
                    fontWeight = FontWeight.SemiBold,
                    maxLines = 1,
                    overflow = TextOverflow.Ellipsis
                )
                Text(
                    text = record.displayWalletBadge,
                    fontSize = 10.sp,
                    fontWeight = FontWeight.SemiBold,
                    color = badgeColor,
                    modifier = Modifier
                        .clip(CircleShape)
                        .background(badgeColor.copy(alpha = 0.14f))
                        .padding(horizontal = 6.dp, vertical = 2.dp)
                )
                if (record.needsReview) {
                    Text(
                        text = "待確認",
                        fontSize = 10.sp,
                        fontWeight = FontWeight.Bold,
                        color = Color.White,
                        modifier = Modifier
                            .clip(CircleShape)
                            .background(Color(0xFFF97316))
                            .padding(horizontal = 6.dp, vertical = 2.dp)
                    )
                }
            }

            val subtitle = listOf(record.merchant.trim(), record.note.trim())
                .filter { it.isNotEmpty() }
                .joinToString("・")
            if (subtitle.isNotEmpty()) {
                Text(
                    text = subtitle,
                    style = MaterialTheme.typography.bodySmall,
                    color = MaterialTheme.colorScheme.onSurfaceVariant,
                    maxLines = 1,
                    overflow = TextOverflow.Ellipsis
                )
            }

            Text(
                text = buildString {
                    append(DateFormatHelper.formatDateTime(record.dateMillis))
                    if (record.source != TransactionSource.MANUAL) {
                        append(" ・ ${record.source.displayName}")
                    }
                },
                fontSize = 11.sp,
                color = MaterialTheme.colorScheme.onSurfaceVariant.copy(alpha = 0.72f)
            )
        }

        Spacer(Modifier.width(8.dp))

        Text(
            text = amountText,
            style = MaterialTheme.typography.bodyMedium,
            fontWeight = FontWeight.Bold,
            color = amountColor
        )
    }
}

@Composable
fun Code39BarcodeView(code: String, modifier: Modifier = Modifier) {
    val segments = remember(code) { Code39Encoder.encode(code) }
    val totalUnits = remember(segments) { segments.sumOf { it.second }.coerceAtLeast(1) }

    Canvas(
        modifier = modifier
            .fillMaxWidth()
            .background(Color.White, RoundedCornerShape(8.dp))
            .padding(horizontal = 12.dp, vertical = 8.dp)
    ) {
        val unitWidth = size.width / totalUnits.toFloat()
        var cursorX = 0f
        for ((isBar, units) in segments) {
            val segWidth = units * unitWidth
            if (isBar) {
                drawRect(
                    color = Color.Black,
                    topLeft = Offset(cursorX, 0f),
                    size = Size(segWidth, size.height)
                )
            }
            cursorX += segWidth
        }
    }
}

@OptIn(ExperimentalLayoutApi::class, ExperimentalMaterial3Api::class)
@Composable
fun TransactionEditorDialog(
    existing: TransactionRecordEntity?,
    initialWallet: WalletAccountEntity?,
    activeWallets: List<WalletAccountEntity>,
    categories: List<CategoryItemEntity>,
    prefs: AppPrefsState,
    onDismiss: () -> Unit,
    onSave: (TransactionRecordEntity) -> Unit,
    onDelete: ((TransactionRecordEntity) -> Unit)? = null
) {
    val buttonColor = parseHexColor(prefs.effectiveButtonHex)
    var kind by remember { mutableStateOf(existing?.kind ?: TransactionKind.EXPENSE) }
    var selectedWalletId by remember {
        mutableStateOf(
            existing?.walletAccountId ?: initialWallet?.id ?: activeWallets.firstOrNull()?.id
        )
    }
    var amountText by remember {
        mutableStateOf(
            existing?.let {
                if (it.kind == TransactionKind.RECONCILIATION) it.amount.toString()
                else "%.0f".format(abs(it.amount))
            } ?: ""
        )
    }
    val availableCategories = remember(categories, kind) {
        val wantIncome = (kind == TransactionKind.INCOME)
        categories.filter { it.isIncome == wantIncome && !it.isArchived }
    }

    val initialCategoryAndCustom = remember(existing?.id, categories.size) {
        if (existing == null) {
            val suggested = LedgerCalculations.suggestedMealCategory()
            val hasSuggested = categories.any { !it.isIncome && !it.isArchived && it.name == suggested }
            val fallback = categories.firstOrNull { !it.isIncome && !it.isArchived }?.name ?: "午餐費"
            (if (hasSuggested) suggested else fallback) to ""
        } else if (existing.kind == TransactionKind.RECONCILIATION) {
            existing.categoryName to ""
        } else {
            val wantIncome = existing.kind == TransactionKind.INCOME
            val pool = categories.filter { it.isIncome == wantIncome && !it.isArchived }
            val otherName = pool.firstOrNull { LedgerCalculations.isOtherCategoryName(it.name) }?.name ?: "其他項目"
            when {
                LedgerCalculations.isOtherCategoryName(existing.categoryName) -> otherName to ""
                pool.none { it.name == existing.categoryName } -> otherName to existing.categoryName
                else -> existing.categoryName to ""
            }
        }
    }

    var selectedCategoryName by remember(existing?.id) { mutableStateOf(initialCategoryAndCustom.first) }
    var customOtherCategoryName by remember(existing?.id) { mutableStateOf(initialCategoryAndCustom.second) }
    var merchant by remember { mutableStateOf(existing?.merchant ?: "") }
    var note by remember { mutableStateOf(existing?.note ?: "") }
    var markReviewed by remember { mutableStateOf(!(existing?.needsReview ?: false)) }
    var includeInLedger by remember { mutableStateOf(!(existing?.excludeFromIncomeExpense ?: false)) }

    val isOtherSelected = LedgerCalculations.isOtherCategoryName(selectedCategoryName)

    Dialog(
        onDismissRequest = onDismiss,
        properties = DialogProperties(usePlatformDefaultWidth = false)
    ) {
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
                    Text(
                        text = if (existing == null) "新增記帳" else "編輯紀錄",
                        style = MaterialTheme.typography.titleMedium,
                        fontWeight = FontWeight.Bold
                    )
                    TextButton(onClick = onDismiss) { Text("取消") }
                }

                if (!existing?.rawNotificationText.isNullOrBlank()) {
                    Surface(
                        color = Color(0xFFF97316).copy(alpha = 0.10f),
                        shape = RoundedCornerShape(12.dp)
                    ) {
                        Column(Modifier.padding(12.dp), verticalArrangement = Arrangement.spacedBy(6.dp)) {
                            Text("銀行原始通知內容", style = MaterialTheme.typography.labelMedium, fontWeight = FontWeight.Bold)
                            Text(existing?.rawNotificationText.orEmpty(), style = MaterialTheme.typography.bodySmall)
                            Row(
                                modifier = Modifier.fillMaxWidth(),
                                horizontalArrangement = Arrangement.SpaceBetween,
                                verticalAlignment = Alignment.CenterVertically
                            ) {
                                Text("已核對無誤（清除待確認）", style = MaterialTheme.typography.bodySmall)
                                Switch(checked = markReviewed, onCheckedChange = { markReviewed = it })
                            }
                        }
                    }
                }

                if (existing?.excludeFromIncomeExpense == true || !includeInLedger) {
                    Row(
                        modifier = Modifier.fillMaxWidth(),
                        horizontalArrangement = Arrangement.SpaceBetween,
                        verticalAlignment = Alignment.CenterVertically
                    ) {
                        Text("加入統計支出收入", style = MaterialTheme.typography.bodyMedium, fontWeight = FontWeight.SemiBold)
                        Switch(checked = includeInLedger, onCheckedChange = { includeInLedger = it })
                    }
                }

                if (includeInLedger && activeWallets.isNotEmpty()) {
                    Text("錢包帳戶", style = MaterialTheme.typography.labelMedium, color = MaterialTheme.colorScheme.onSurfaceVariant)
                    FlowRow(horizontalArrangement = Arrangement.spacedBy(8.dp)) {
                        activeWallets.forEach { w ->
                            FilterChip(
                                selected = selectedWalletId == w.id,
                                onClick = { selectedWalletId = w.id },
                                label = { Text(w.name) }
                            )
                        }
                    }
                }

                if (existing?.kind != TransactionKind.RECONCILIATION) {
                    SingleChoiceSegmentedButtonRow(modifier = Modifier.fillMaxWidth()) {
                        listOf(TransactionKind.EXPENSE, TransactionKind.INCOME).forEachIndexed { idx, k ->
                            SegmentedButton(
                                selected = kind == k,
                                onClick = {
                                    kind = k
                                    val matching = categories.filter { it.isIncome == (k == TransactionKind.INCOME) && !it.isArchived }
                                    if (matching.none { it.name == selectedCategoryName }) {
                                        selectedCategoryName = matching.firstOrNull()?.name ?: selectedCategoryName
                                    }
                                },
                                shape = SegmentedButtonDefaults.itemShape(index = idx, count = 2)
                            ) {
                                Text(k.displayName)
                            }
                        }
                    }
                }

                OutlinedTextField(
                    value = amountText,
                    onValueChange = { amountText = it },
                    label = { Text(if (kind == TransactionKind.RECONCILIATION) "校正差額 (NT$)" else "金額 (NT$)") },
                    keyboardOptions = KeyboardOptions(keyboardType = KeyboardType.Decimal),
                    singleLine = true,
                    modifier = Modifier.fillMaxWidth()
                )

                if (kind != TransactionKind.RECONCILIATION) {
                    Text("消費／收入項目", style = MaterialTheme.typography.labelMedium, color = MaterialTheme.colorScheme.onSurfaceVariant)
                    FlowRow(
                        horizontalArrangement = Arrangement.spacedBy(6.dp),
                        verticalArrangement = Arrangement.spacedBy(6.dp)
                    ) {
                        availableCategories.forEach { cat ->
                            val selected = selectedCategoryName == cat.name
                            FilterChip(
                                selected = selected,
                                onClick = { selectedCategoryName = cat.name },
                                label = { Text(cat.name, fontSize = 12.sp) },
                                leadingIcon = {
                                    Icon(
                                        imageVector = CategoryIconMapper.iconFor(cat.iconKey),
                                        contentDescription = null,
                                        modifier = Modifier.size(16.dp)
                                    )
                                }
                            )
                        }
                    }

                    if (isOtherSelected) {
                        Column(verticalArrangement = Arrangement.spacedBy(4.dp)) {
                            OutlinedTextField(
                                value = customOtherCategoryName,
                                onValueChange = { customOtherCategoryName = it },
                                label = {
                                    Text(
                                        if (kind == TransactionKind.INCOME) "輸入自訂收入項目名稱（選填）"
                                        else "輸入自訂消費項目名稱（選填）"
                                    )
                                },
                                leadingIcon = {
                                    Icon(Icons.Default.Edit, contentDescription = null, tint = buttonColor, modifier = Modifier.size(18.dp))
                                },
                                trailingIcon = if (customOtherCategoryName.isNotEmpty()) {
                                    {
                                        IconButton(onClick = { customOtherCategoryName = "" }) {
                                            Icon(Icons.Default.Close, contentDescription = "清除", modifier = Modifier.size(18.dp))
                                        }
                                    }
                                } else null,
                                singleLine = true,
                                modifier = Modifier.fillMaxWidth()
                            )
                            Text(
                                "若未輸入直接按「完成」，項目名稱將維持「其他項目」。",
                                fontSize = 11.sp,
                                color = MaterialTheme.colorScheme.onSurfaceVariant
                            )
                        }
                    }
                }

                OutlinedTextField(
                    value = merchant,
                    onValueChange = { merchant = it },
                    label = { Text("商家／來源（選填）") },
                    singleLine = true,
                    modifier = Modifier.fillMaxWidth()
                )

                OutlinedTextField(
                    value = note,
                    onValueChange = { note = it },
                    label = { Text("備註說明（選填）") },
                    singleLine = true,
                    modifier = Modifier.fillMaxWidth()
                )

                val parsedAmt = amountText.replace(",", "").trim().toDoubleOrNull()
                val canSave = parsedAmt != null && (kind == TransactionKind.RECONCILIATION || parsedAmt > 0.0)

                Row(
                    modifier = Modifier.fillMaxWidth(),
                    horizontalArrangement = Arrangement.spacedBy(10.dp)
                ) {
                    if (existing != null && onDelete != null) {
                        OutlinedButton(
                            onClick = {
                                onDelete(existing)
                                onDismiss()
                            },
                            colors = ButtonDefaults.outlinedButtonColors(contentColor = Color(0xFFDC2626)),
                            modifier = Modifier.weight(1f)
                        ) {
                            Icon(Icons.Default.Delete, contentDescription = null, modifier = Modifier.size(18.dp))
                            Spacer(Modifier.width(4.dp))
                            Text("刪除")
                        }
                    }

                    Button(
                        onClick = {
                            val amountVal = parsedAmt ?: return@Button
                            val wallet = activeWallets.firstOrNull { it.id == selectedWalletId } ?: activeWallets.firstOrNull()
                            val wantIncome = kind == TransactionKind.INCOME
                            val finalCategoryName = if (kind == TransactionKind.RECONCILIATION) {
                                "校正回歸"
                            } else {
                                LedgerCalculations.resolveCategoryName(selectedCategoryName, customOtherCategoryName)
                            }
                            val matchedCat = categories.firstOrNull { it.name == finalCategoryName && it.isIncome == wantIncome }
                                ?: categories.firstOrNull { it.name == selectedCategoryName && it.isIncome == wantIncome }
                                ?: categories.firstOrNull { it.name == finalCategoryName }
                                ?: categories.firstOrNull { it.name == selectedCategoryName }
                            val isTransport = kind == TransactionKind.EXPENSE &&
                                (matchedCat?.isTransport ?: LedgerCalculations.isTransportCategoryName(finalCategoryName))

                            val updated = (existing ?: TransactionRecordEntity(
                                walletTypeRaw = (wallet?.walletType ?: WalletType.CASH).rawValue,
                                kindRaw = kind.rawValue,
                                amount = abs(amountVal),
                                categoryName = finalCategoryName
                            )).copy(
                                walletTypeRaw = (wallet?.walletType ?: WalletType.CASH).rawValue,
                                walletAccountId = if (includeInLedger) wallet?.id else null,
                                walletNameSnapshot = if (includeInLedger) (wallet?.name ?: "現金") else "僅計交通",
                                excludeFromIncomeExpense = !includeInLedger,
                                kindRaw = kind.rawValue,
                                amount = if (kind == TransactionKind.RECONCILIATION) amountVal else abs(amountVal),
                                categoryName = finalCategoryName,
                                categoryIcon = if (kind == TransactionKind.RECONCILIATION) "tune" else (matchedCat?.iconKey ?: "other"),
                                isTransport = isTransport,
                                merchant = merchant.trim(),
                                note = note.trim(),
                                needsReview = !markReviewed
                            )
                            onSave(updated)
                            onDismiss()
                        },
                        enabled = canSave,
                        colors = ButtonDefaults.buttonColors(containerColor = buttonColor),
                        modifier = Modifier.weight(1.4f)
                    ) {
                        Text("完成", fontWeight = FontWeight.Bold)
                    }
                }
            }
        }
    }
}

@Composable
fun ReconciliationDialog(
    wallet: WalletAccountEntity,
    currentBookBalance: Double,
    prefs: AppPrefsState,
    onDismiss: () -> Unit,
    onConfirm: (actualBalance: Double, note: String) -> Unit
) {
    var actualText by remember { mutableStateOf("%.0f".format(currentBookBalance)) }
    var note by remember { mutableStateOf("") }
    val parsedActual = actualText.replace(",", "").trim().toDoubleOrNull()
    val delta = parsedActual?.let { it - currentBookBalance }

    AlertDialog(
        onDismissRequest = onDismiss,
        title = { Text("餘額校正回歸・${wallet.name}") },
        text = {
            Column(verticalArrangement = Arrangement.spacedBy(10.dp)) {
                Text("目前帳面餘額：${CurrencyFormatter.format(currentBookBalance)}", style = MaterialTheme.typography.bodyMedium)
                OutlinedTextField(
                    value = actualText,
                    onValueChange = { actualText = it },
                    label = { Text("實際盤點餘額 (NT$)") },
                    keyboardOptions = KeyboardOptions(keyboardType = KeyboardType.Decimal),
                    singleLine = true,
                    modifier = Modifier.fillMaxWidth()
                )
                if (delta != null) {
                    val deltaColor = when {
                        abs(delta) < 0.01 -> Color(0xFF16A34A)
                        delta > 0 -> Color(0xFF16A34A)
                        else -> Color(0xFFDC2626)
                    }
                    Text(
                        text = if (abs(delta) < 0.01) "帳目完全相符"
                        else "${if (delta > 0) "盤盈" else "盤虧"} ${CurrencyFormatter.format(delta, showSign = true)}",
                        color = deltaColor,
                        fontWeight = FontWeight.Bold
                    )
                }
                OutlinedTextField(
                    value = note,
                    onValueChange = { note = it },
                    label = { Text("誤差原因備註（選填）") },
                    singleLine = true,
                    modifier = Modifier.fillMaxWidth()
                )
                Text(
                    "僅調整「${wallet.name}」帳面餘額，不計入日常消費統計。",
                    style = MaterialTheme.typography.bodySmall,
                    color = MaterialTheme.colorScheme.onSurfaceVariant
                )
            }
        },
        confirmButton = {
            Button(
                onClick = {
                    val v = parsedActual ?: return@Button
                    onConfirm(v, note)
                    onDismiss()
                },
                enabled = parsedActual != null,
                colors = ButtonDefaults.buttonColors(containerColor = parseHexColor(prefs.effectiveButtonHex))
            ) {
                Text("寫入校正")
            }
        },
        dismissButton = {
            TextButton(onClick = onDismiss) { Text("取消") }
        }
    )
}
