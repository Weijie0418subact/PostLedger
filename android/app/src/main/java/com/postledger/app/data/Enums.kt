package com.postledger.app.data

import androidx.annotation.DrawableRes
import com.postledger.app.R

enum class WalletType(val rawValue: String, val displayName: String, val shortName: String) {
    BANK("bank", "銀行（郵局）", "銀行"),
    CASH("cash", "現金", "現金");

    companion object {
        fun fromRaw(raw: String): WalletType = entries.firstOrNull { it.rawValue == raw } ?: CASH
    }
}

enum class TransactionKind(val rawValue: String, val displayName: String) {
    EXPENSE("expense", "支出"),
    INCOME("income", "收入"),
    RECONCILIATION("reconciliation", "校正回歸"),
    TRANSFER("transfer", "錢包互轉");

    companion object {
        val ledgerFilterCases: List<TransactionKind> = listOf(EXPENSE, INCOME, RECONCILIATION)
        fun fromRaw(raw: String): TransactionKind = entries.firstOrNull { it.rawValue == raw } ?: EXPENSE
    }
}

enum class TransactionSource(val rawValue: String, val displayName: String) {
    MANUAL("manual", "手動輸入"),
    POST_SHORTCUT("postShortcut", "銀行通知自動收錄"),
    INVOICE("invoice", "載具發票"),
    RECONCILIATION("reconciliation", "餘額校正");

    companion object {
        fun fromRaw(raw: String): TransactionSource = entries.firstOrNull { it.rawValue == raw } ?: MANUAL
    }
}

enum class InvoiceStatus(val rawValue: String, val displayName: String) {
    PENDING("pending", "待確認"),
    IMPORTED("imported", "已入帳"),
    IGNORED("ignored", "已排除");

    companion object {
        fun fromRaw(raw: String): InvoiceStatus = entries.firstOrNull { it.rawValue == raw } ?: PENDING
    }
}

enum class TransportQuarter(
    val rawValue: String,
    val title: String,
    val subtitle: String,
    val months: List<Int>
) {
    VACATION1("vacation1", "假1", "1–2月", listOf(1, 2)),
    FIRST_HALF("firstHalf", "上", "3–6月", listOf(3, 4, 5, 6)),
    VACATION2("vacation2", "假2", "7–8月", listOf(7, 8)),
    SECOND_HALF("secondHalf", "下", "9–12月", listOf(9, 10, 11, 12));

    val fullLabel: String get() = "$title ($subtitle)"
}

enum class TransitCardPresetStyle(
    val rawValue: String,
    val title: String,
    val styleDescription: String,
    @DrawableRes val drawableRes: Int
) {
    OCEAN_METRO("oceanMetro", "青瀾捷影", "青藍流線・都會捷運", R.drawable.transit_card_ocean),
    SUNSET_TRAM("sunsetTram", "暮光輕軌", "暖橘晚霞・海岸列車", R.drawable.transit_card_sunset),
    NEON_HIGH_SPEED("neonHighSpeed", "星夜疾風", "午夜霓虹・高鐵光軌", R.drawable.transit_card_neon);

    val menuLabel: String get() = "$title（$styleDescription）"

    companion object {
        fun fromRaw(raw: String?): TransitCardPresetStyle =
            entries.firstOrNull { it.rawValue == raw } ?: OCEAN_METRO

        fun random(): TransitCardPresetStyle = entries.random()
    }
}

enum class SupportedShortcutBank(
    val rawValue: String,
    val displayName: String,
    val shortName: String,
    val defaultWalletName: String,
    val walletNameKeywords: List<String>
) {
    AUTO("auto", "自動偵測（郵局／中信／永豐）", "自動偵測", "中華郵政", emptyList()),
    POST_OFFICE("postOffice", "中華郵政（行動郵局）", "中華郵政", "中華郵政", listOf("郵局", "郵政", "中華郵政", "post")),
    CTBC("ctbc", "中國信託（中信銀）", "中國信託", "中國信託", listOf("中信", "中國信託", "ctbc", "home bank", "homebank")),
    SINOPAC("sinopac", "永豐銀行（永豐銀／DAWHO）", "永豐銀行", "永豐銀行", listOf("永豐", "大戶", "dawho", "sinopac"));

    companion object {
        fun fromRaw(raw: String?): SupportedShortcutBank =
            entries.firstOrNull { it.rawValue == raw } ?: AUTO
    }
}

enum class TicketDiscountType(val rawValue: String, val displayName: String) {
    STUDENT("student", "學生優惠"),
    EARLY_BIRD("earlyBird", "早鳥優惠")
}

enum class AlternateAppIconOption(
    val key: String,
    val aliasClassName: String,
    @DrawableRes val previewDrawableRes: Int,
    val title: String,
    val subtitle: String
) {
    CLASSIC_GREEN(
        key = "classicGreen",
        aliasClassName = "com.postledger.app.MainActivityDefault",
        previewDrawableRes = R.drawable.ic_launcher_default_preview,
        title = "郵政經典綠",
        subtitle = "預設翡翠質感"
    ),
    MIDNIGHT(
        key = "midnight",
        aliasClassName = "com.postledger.app.MainActivityMidnight",
        previewDrawableRes = R.drawable.ic_launcher_midnight_preview,
        title = "午夜曜黑",
        subtitle = "深色霧面金屬"
    ),
    SUNSET(
        key = "sunset",
        aliasClassName = "com.postledger.app.MainActivitySunset",
        previewDrawableRes = R.drawable.ic_launcher_sunset_preview,
        title = "落日暖橘",
        subtitle = "暖橘晚霞活力"
    ),
    OCEAN(
        key = "ocean",
        aliasClassName = "com.postledger.app.MainActivityOcean",
        previewDrawableRes = R.drawable.ic_launcher_ocean_preview,
        title = "海鹽晴空藍",
        subtitle = "透亮寶石海藍"
    ),
    VIOLET(
        key = "violet",
        aliasClassName = "com.postledger.app.MainActivityViolet",
        previewDrawableRes = R.drawable.ic_launcher_violet_preview,
        title = "電光紫羅蘭",
        subtitle = "現代潮流霓虹"
    ),
    SAKURA(
        key = "sakura",
        aliasClassName = "com.postledger.app.MainActivitySakura",
        previewDrawableRes = R.drawable.ic_launcher_sakura_preview,
        title = "櫻花蜜桃粉",
        subtitle = "柔和甜美粉彩"
    );

    companion object {
        fun fromKey(key: String?): AlternateAppIconOption =
            entries.firstOrNull { it.key == key } ?: CLASSIC_GREEN
    }
}
