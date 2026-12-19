package com.postledger.app.service

import com.postledger.app.data.PostLedgerDao
import com.postledger.app.data.SubscriptionRuleEntity
import com.postledger.app.data.SupportedShortcutBank
import com.postledger.app.data.TransactionKind
import com.postledger.app.data.TransactionRecordEntity
import com.postledger.app.data.TransactionSource
import com.postledger.app.data.WalletAccountEntity
import com.postledger.app.data.WalletType
import java.time.Instant
import java.time.LocalDateTime
import java.time.ZoneId
import java.time.format.DateTimeFormatter
import kotlin.math.abs
import kotlin.math.min

data class ParsedBankNotification(
    val detectedBank: SupportedShortcutBank,
    val kind: TransactionKind,
    val amount: Double,
    val dateMillis: Long,
    val merchant: String,
    val accountTail: String?,
    val suggestedCategory: String,
    val suggestedIcon: String,
    val isTransport: Boolean,
    val rawText: String
)

data class BankImportOutcome(
    val record: TransactionRecordEntity,
    val wasDuplicate: Boolean,
    val matchedSubscriptionName: String? = null
)

object BankNotificationParser {
    private val refundIncomeKeywords = listOf("退刷", "退款", "退費", "刷退")

    private val incomeKeywords = listOf(
        "轉入", "存入", "入帳", "匯入", "薪資", "薪水", "薪轉", "獎金",
        "利息", "退款", "退費", "退刷", "刷退", "撥入", "發放", "收款", "入款",
        "跨轉入", "回饋金", "現金回饋"
    )

    private val expenseKeywords = listOf(
        "轉出", "扣款", "消費", "提款", "提領", "支付", "付款",
        "刷卡", "VISA", "Mastercard", "JCB", "金融卡", "信用卡",
        "台灣Pay", "台灣PAY", "街口", "LINE Pay", "Apple Pay", "一卡通MONEY",
        "繳費", "手續費", "匯出", "支出", "扣繳", "代扣", "授權"
    )

    fun parse(
        title: String?,
        body: String,
        receivedAtMillis: Long = System.currentTimeMillis(),
        preferredBank: SupportedShortcutBank = SupportedShortcutBank.AUTO
    ): ParsedBankNotification? {
        val cleanTitle = title?.trim().orEmpty()
        val cleanBody = body.trim()
        val combined = listOf(cleanTitle, cleanBody).filter { it.isNotEmpty() }.joinToString(" ")
        if (combined.isEmpty()) return null

        val amount = extractAmount(combined) ?: return null
        if (!amount.isFinite() || amount <= 0.0) return null

        val bank = detectBank(title = cleanTitle, body = cleanBody, preferred = preferredBank)
        val kind = inferKind(combined)
        val parsedMillis = extractDateMillis(combined, receivedAtMillis) ?: receivedAtMillis
        val accountTail = extractAccountTail(combined)
        val merchant = extractMerchant(cleanBody.ifEmpty { combined }, kind, bank)
        val (catName, catIcon, isTransport) = inferCategory(combined, kind)

        return ParsedBankNotification(
            detectedBank = bank,
            kind = kind,
            amount = amount,
            dateMillis = parsedMillis,
            merchant = merchant,
            accountTail = accountTail,
            suggestedCategory = catName,
            suggestedIcon = catIcon,
            isTransport = isTransport,
            rawText = combined
        )
    }

    fun detectBank(
        title: String?,
        body: String,
        preferred: SupportedShortcutBank = SupportedShortcutBank.AUTO
    ): SupportedShortcutBank {
        if (preferred != SupportedShortcutBank.AUTO) return preferred
        val cleanTitle = title?.trim().orEmpty()
        if (cleanTitle.isNotEmpty()) {
            val fromTitle = detectBank(cleanTitle, SupportedShortcutBank.AUTO)
            if (fromTitle != SupportedShortcutBank.AUTO) return fromTitle
        }
        return detectBank(body, SupportedShortcutBank.AUTO)
    }

    fun detectBank(
        text: String,
        preferred: SupportedShortcutBank = SupportedShortcutBank.AUTO
    ): SupportedShortcutBank {
        if (preferred != SupportedShortcutBank.AUTO) return preferred
        val lower = text.lowercase()

        // Pass 1: Explicit unambiguous markers
        val explicitPost = listOf("行動郵局", "中華郵政", "存簿儲金", "局帳號", "郵局帳戶")
        if (explicitPost.any { lower.contains(it) }) return SupportedShortcutBank.POST_OFFICE

        val explicitCtbc = listOf("中國信託", "中信銀", "中信卡", "中信行動", "ctbc", "home bank", "homebank")
        if (explicitCtbc.any { lower.contains(it) }) return SupportedShortcutBank.CTBC

        val explicitSinopac = listOf("永豐銀行", "永豐銀", "永豐行動", "永豐信用卡", "永豐卡", "sinopac", "dawho", "大咖", "幣倍卡", "sport卡")
        if (explicitSinopac.any { lower.contains(it) }) return SupportedShortcutBank.SINOPAC

        // Pass 2: Short keywords guarded against common merchant false positives
        if (lower.contains("郵局") || lower.contains("郵政")) return SupportedShortcutBank.POST_OFFICE

        val sanitizedCtbc = lower
            .replace("中信兄弟", "")
            .replace("中信園區", "")
            .replace("中信金融園區", "")
        if (sanitizedCtbc.contains("中信")) return SupportedShortcutBank.CTBC

        val sanitizedSinopac = lower
            .replace("大戶屋", "")
            .replace("永豐餘", "")
            .replace("永豐棧", "")
        if (sanitizedSinopac.contains("永豐") || sanitizedSinopac.contains("大戶")) return SupportedShortcutBank.SINOPAC

        return SupportedShortcutBank.AUTO
    }

    suspend fun importNotification(
        title: String?,
        body: String,
        receivedAtMillis: Long = System.currentTimeMillis(),
        preferredBank: SupportedShortcutBank = SupportedShortcutBank.AUTO,
        dao: PostLedgerDao
    ): BankImportOutcome? {
        val parsed = parse(title, body, receivedAtMillis, preferredBank) ?: return null

        val existing = dao.findLatestByRawNotification(parsed.rawText)
        if (existing != null && abs(existing.dateMillis - parsed.dateMillis) <= 120_000L) {
            return BankImportOutcome(existing, wasDuplicate = true, matchedSubscriptionName = null)
        }

        val wallets = dao.getAllWallets()
        val targetBank = resolveTargetBank(parsed.detectedBank, wallets, dao)
        val subscriptions = dao.getAllSubscriptions()
        val matchedSub = matchSubscription(parsed, subscriptions)

        val categories = dao.getAllCategories()
        val desiredCategoryName = matchedSub?.categoryName ?: parsed.suggestedCategory
        val matchedCat = categories.firstOrNull { it.name == desiredCategoryName && it.isIncome == (parsed.kind == TransactionKind.INCOME) }
            ?: categories.firstOrNull { it.name == desiredCategoryName }

        val bankPrefix = if (parsed.detectedBank == SupportedShortcutBank.AUTO) targetBank.name else parsed.detectedBank.shortName
        val baseNote = if (parsed.accountTail != null) "$bankPrefix 末碼 ${parsed.accountTail}" else "${bankPrefix}自動匯入"

        val finalMerchant: String
        val finalNote: String
        val finalIcon: String
        val finalIsTransport: Boolean
        if (matchedSub != null) {
            finalMerchant = "${matchedSub.name} 訂閱費"
            finalNote = "自動符合訂閱「${matchedSub.name}」（每月 ${matchedSub.billingDay} 日・請確認）｜$baseNote"
            finalIcon = matchedCat?.iconKey ?: "tv"
            finalIsTransport = matchedCat?.isTransport ?: false
        } else {
            finalMerchant = parsed.merchant
            finalNote = baseNote
            finalIcon = matchedCat?.iconKey ?: parsed.suggestedIcon
            finalIsTransport = matchedCat?.isTransport ?: parsed.isTransport
        }

        val record = TransactionRecordEntity(
            walletTypeRaw = WalletType.BANK.rawValue,
            kindRaw = parsed.kind.rawValue,
            amount = parsed.amount,
            dateMillis = parsed.dateMillis,
            categoryName = matchedCat?.name ?: desiredCategoryName,
            categoryIcon = finalIcon,
            isTransport = finalIsTransport,
            note = finalNote,
            merchant = finalMerchant,
            sourceRaw = TransactionSource.POST_SHORTCUT.rawValue,
            rawNotificationText = parsed.rawText,
            needsReview = true,
            walletAccountId = targetBank.id,
            walletNameSnapshot = targetBank.name
        )
        dao.upsertTransaction(record)
        return BankImportOutcome(record, wasDuplicate = false, matchedSubscriptionName = matchedSub?.name)
    }

    /**
     * Matches an expense notification against enabled monthly subscription rules
     * by billing day of month (clamped to month length for 29-31) and exact amount.
     */
    fun matchSubscription(
        parsed: ParsedBankNotification,
        rules: List<SubscriptionRuleEntity>,
        zoneId: ZoneId = ZoneId.systemDefault()
    ): SubscriptionRuleEntity? {
        if (parsed.kind != TransactionKind.EXPENSE) return null
        val localDate = Instant.ofEpochMilli(parsed.dateMillis).atZone(zoneId).toLocalDate()
        val txDay = localDate.dayOfMonth
        val daysInMonth = localDate.lengthOfMonth()

        val matches = rules.filter { rule ->
            if (!rule.isEnabled || rule.amount <= 0.0) return@filter false
            val effectiveDay = min(rule.billingDay.coerceAtLeast(1), daysInMonth)
            txDay == effectiveDay && abs(parsed.amount - rule.amount) < 0.01
        }
        if (matches.isEmpty()) return null
        return matches.firstOrNull { parsed.rawText.contains(it.name, ignoreCase = true) }
            ?: matches.first()
    }

    private suspend fun resolveTargetBank(
        detectedBank: SupportedShortcutBank,
        wallets: List<WalletAccountEntity>,
        dao: PostLedgerDao
    ): WalletAccountEntity {
        val banks = wallets.filter { it.walletType == WalletType.BANK }

        fun findMatching(keywords: List<String>): WalletAccountEntity? {
            val predicate: (WalletAccountEntity) -> Boolean = { w ->
                val lower = w.name.lowercase()
                keywords.any { lower.contains(it.lowercase()) }
            }
            return banks.firstOrNull { it.isVisibleOnDashboard && predicate(it) }
                ?: banks.firstOrNull(predicate)
        }

        return when (detectedBank) {
            SupportedShortcutBank.CTBC, SupportedShortcutBank.SINOPAC -> {
                val matched = findMatching(detectedBank.walletNameKeywords)
                if (matched != null) {
                    if (!matched.isVisibleOnDashboard) {
                        val visible = matched.copy(isVisibleOnDashboard = true)
                        dao.upsertWallet(visible)
                        visible
                    } else matched
                } else {
                    val created = WalletAccountEntity(
                        walletTypeRaw = WalletType.BANK.rawValue,
                        name = detectedBank.defaultWalletName,
                        initialBalance = 0.0,
                        isVisibleOnDashboard = true,
                        isShortcutTarget = banks.isEmpty(),
                        sortOrder = (banks.maxOfOrNull { it.sortOrder } ?: -1) + 1
                    )
                    dao.upsertWallet(created)
                    created
                }
            }
            SupportedShortcutBank.POST_OFFICE -> {
                val matched = findMatching(detectedBank.walletNameKeywords)
                    ?: banks.firstOrNull { it.isVisibleOnDashboard && it.isShortcutTarget }
                    ?: banks.firstOrNull { it.isVisibleOnDashboard }
                    ?: banks.firstOrNull()
                if (matched != null) {
                    if (!matched.isVisibleOnDashboard) {
                        val visible = matched.copy(isVisibleOnDashboard = true)
                        dao.upsertWallet(visible)
                        visible
                    } else matched
                } else {
                    val created = WalletAccountEntity(
                        walletTypeRaw = WalletType.BANK.rawValue,
                        name = "中華郵政",
                        initialBalance = 0.0,
                        isVisibleOnDashboard = true,
                        isShortcutTarget = true,
                        sortOrder = 0
                    )
                    dao.upsertWallet(created)
                    created
                }
            }
            SupportedShortcutBank.AUTO -> {
                val preferred = banks.firstOrNull { it.isVisibleOnDashboard && it.isShortcutTarget }
                    ?: banks.firstOrNull { it.isVisibleOnDashboard }
                    ?: banks.firstOrNull()
                if (preferred != null) {
                    if (!preferred.isVisibleOnDashboard) {
                        val visible = preferred.copy(isVisibleOnDashboard = true)
                        dao.upsertWallet(visible)
                        visible
                    } else preferred
                } else {
                    val created = WalletAccountEntity(
                        walletTypeRaw = WalletType.BANK.rawValue,
                        name = "中華郵政",
                        initialBalance = 0.0,
                        isVisibleOnDashboard = true,
                        isShortcutTarget = true,
                        sortOrder = 0
                    )
                    dao.upsertWallet(created)
                    created
                }
            }
        }
    }

    private fun stripBalancesAndZeroFee(text: String): String {
        val balanceRegex = Regex(
            """(?:目前|帳戶|可用|活儲|活存|儲金|最新)?餘額(?:為)?[：:\s]*(?:新[臺台]幣|TWD|NTD|NT\$|TW\$|(?<![A-Za-z])\$)?\s*[+-]?(?:\d{1,3}(?:,\d{3})+|\d+)(?:\.\d{1,2})?\s*元?""",
            RegexOption.IGNORE_CASE
        )
        val zeroFeeRegex = Regex(
            """手續費[：:\s]*(?:新[臺台]幣|TWD|NTD|NT\$|TW\$|(?<![A-Za-z])\$)?\s*0(?:\.00?)?\s*元?""",
            RegexOption.IGNORE_CASE
        )
        val foreignRegex = Regex(
            """(?:USD|US\$|JPY|JP¥|EUR|HKD|HK\$|GBP|AUD|AU\$|CAD|CA\$|SGD|SG\$|KRW|CNY|RMB)\s*[+-]?(?:\d{1,3}(?:,\d{3})+|\d+)(?:\.\d{1,2})?""",
            RegexOption.IGNORE_CASE
        )
        return text
            .replace(balanceRegex, " ")
            .replace(zeroFeeRegex, " ")
            .replace(foreignRegex, " ")
    }

    fun extractAmount(text: String): Double? {
        val sanitized = stripBalancesAndZeroFee(text)
        return matchAmountPatterns(sanitized)
    }

    private fun matchAmountPatterns(text: String): Double? {
        val numberToken = """([+-]?\d{1,3}(?:,\d{3})+(?:\.\d{1,2})?|[+-]?\d+(?:\.\d{1,2})?)"""
        val patterns = listOf(
            Regex("""(?:新[臺台]幣|TWD|NTD|NT\$|TW\$|(?<![A-Za-z])\$)\s*$numberToken(?![/:\-年])\s*元?""", RegexOption.IGNORE_CASE),
            Regex("""(?:交易|消費|扣款|刷卡|轉帳|提款|入帳)?金額(?:為)?[：:\s]*$numberToken(?![/:\-年月號%折])""", RegexOption.IGNORE_CASE),
            Regex("""$numberToken\s*元""", RegexOption.IGNORE_CASE),
            Regex("""(?:刷卡消費|消費|刷卡|轉入|存入|入帳|匯入|轉出|扣款|提款|提領|付款|支付|匯出)(?:為)?[：:\s]*$numberToken(?![\d/:\-年月號%折A-Za-z\u4E00-\u9FFF])""", RegexOption.IGNORE_CASE)
        )
        for (regex in patterns) {
            val match = regex.find(text) ?: continue
            val raw = match.groupValues.getOrNull(1) ?: continue
            val cleaned = raw.replace(",", "").replace("+", "").replace("-", "")
            val value = cleaned.toDoubleOrNull()
            if (value != null && value.isFinite() && value > 0.0) return value
        }
        return null
    }

    fun inferKind(text: String): TransactionKind {
        val lower = text.lowercase()
        if (refundIncomeKeywords.any { lower.contains(it.lowercase()) }) {
            return TransactionKind.INCOME
        }
        val cleaned = stripBalancesAndZeroFee(text).replace("免手續費", "").lowercase()
        val hasIncome = incomeKeywords.any { cleaned.contains(it.lowercase()) }
        val hasExpense = expenseKeywords.any { cleaned.contains(it.lowercase()) }
        if (hasIncome && !hasExpense) return TransactionKind.INCOME
        if (hasExpense && !hasIncome) return TransactionKind.EXPENSE
        if (hasIncome && hasExpense) {
            val firstInc = incomeKeywords.mapNotNull { cleaned.indexOf(it.lowercase()).takeIf { idx -> idx >= 0 } }.minOrNull()
            val firstExp = expenseKeywords.mapNotNull { cleaned.indexOf(it.lowercase()).takeIf { idx -> idx >= 0 } }.minOrNull()
            if (firstInc != null && firstExp != null) {
                return if (firstInc < firstExp) TransactionKind.INCOME else TransactionKind.EXPENSE
            }
        }
        val plusRegex = Regex("""(?:TWD|NTD|NT\$|TW\$|新[臺台]幣|金額[：:\s]*)\s*\+\d""", RegexOption.IGNORE_CASE)
        if (plusRegex.containsMatchIn(text)) return TransactionKind.INCOME
        return TransactionKind.EXPENSE
    }

    fun extractDateMillis(text: String, referenceMillis: Long = System.currentTimeMillis()): Long? {
        val zone = ZoneId.systemDefault()
        val fullPatterns = listOf(
            Regex("""(\d{4}/\d{1,2}/\d{1,2}\s+\d{1,2}:\d{2}:\d{2})""") to "yyyy/M/d H:mm:ss",
            Regex("""(\d{4}/\d{1,2}/\d{1,2}\s+\d{1,2}:\d{2})""") to "yyyy/M/d H:mm",
            Regex("""(\d{4}-\d{1,2}-\d{1,2}\s+\d{1,2}:\d{2}:\d{2})""") to "yyyy-M-d H:mm:ss",
            Regex("""(\d{4}-\d{1,2}-\d{1,2}\s+\d{1,2}:\d{2})""") to "yyyy-M-d H:mm"
        )
        for ((regex, fmt) in fullPatterns) {
            val captured = regex.find(text)?.groupValues?.getOrNull(1)?.replace(Regex("""\s+"""), " ") ?: continue
            runCatching {
                val ldt = LocalDateTime.parse(captured, DateTimeFormatter.ofPattern(fmt))
                return ldt.atZone(zone).toInstant().toEpochMilli()
            }
        }
        val shortMatch = Regex("""(?<!\d[/\-])(\d{1,2}/\d{1,2}\s+\d{1,2}:\d{2})""").find(text)
        val shortCaptured = shortMatch?.groupValues?.getOrNull(1)?.replace(Regex("""\s+"""), " ")
        if (shortCaptured != null) {
            val refYear = Instant.ofEpochMilli(referenceMillis).atZone(zone).year
            runCatching {
                val ldt = LocalDateTime.parse("$refYear/$shortCaptured", DateTimeFormatter.ofPattern("yyyy/M/d H:mm"))
                var candidateMillis = ldt.atZone(zone).toInstant().toEpochMilli()
                if (candidateMillis - referenceMillis > 86_400_000L * 7) {
                    candidateMillis = ldt.minusYears(1).atZone(zone).toInstant().toEpochMilli()
                }
                return candidateMillis
            }
        }
        return null
    }

    fun extractAccountTail(text: String): String? {
        val patterns = listOf(
            Regex("""(?:尾數|尾號|尾碼|末四碼|末4碼|末五碼|末5碼|末碼)[^\d]{0,4}(\d{4,5})"""),
            Regex("""(?:帳號|帳戶|局帳號|卡號)[^\d]{0,8}[*＊xX]*(\d{4,5})"""),
            Regex("""[*＊]{2,}(\d{4,5})""")
        )
        for (regex in patterns) {
            val tail = regex.find(text)?.groupValues?.getOrNull(1)
            if (!tail.isNullOrBlank()) return tail
        }
        return null
    }

    fun extractMerchant(
        text: String,
        kind: TransactionKind,
        bank: SupportedShortcutBank = SupportedShortcutBank.AUTO
    ): String {
        val patterns = listOf(
            Regex("""(?:特約商店|特店名稱|特店|消費商店|商店|商家|消費地點|摘要|備註|說明)[：:\s]*([^\n，,。()（）]{2,28})"""),
            Regex("""在([^\n，,。()（）\s]{2,24}?)(?:刷卡消費|刷卡|消費)""")
        )
        for (regex in patterns) {
            val captured = regex.find(text)?.groupValues?.getOrNull(1)?.trim()
            if (!captured.isNullOrBlank()) return captured
        }
        val known = listOf(
            "台灣中油", "中油", "台塑石油", "全國加油",
            "台灣高鐵", "高鐵", "台鐵", "臺鐵", "台北捷運", "高雄捷運", "淡海輕軌", "高雄輕軌", "悠遊卡", "一卡通",
            "台灣電力", "台電", "中華電信", "台灣大哥大", "遠傳",
            "7-ELEVEN", "7-11", "全家", "萊爾富", "OK超商",
            "全聯福利中心", "全聯", "家樂福", "好市多", "Costco", "寶雅", "屈臣氏", "康是美",
            "50嵐", "迷客夏", "清心福全", "麻古", "星巴克", "可不可", "得正", "路易莎",
            "麥當勞", "肯德基", "摩斯漢堡", "Uber Eats", "foodpanda",
            "Uber", "55688", "台灣Pay", "LINE Pay", "Apple Pay", "街口支付", "蝦皮", "momo", "PChome"
        )
        for (item in known) {
            if (text.contains(item, ignoreCase = true)) return item
        }
        return when (bank) {
            SupportedShortcutBank.CTBC -> if (kind == TransactionKind.INCOME) "中國信託入帳" else "中國信託交易"
            SupportedShortcutBank.SINOPAC -> if (kind == TransactionKind.INCOME) "永豐銀行入帳" else "永豐銀行交易"
            SupportedShortcutBank.POST_OFFICE, SupportedShortcutBank.AUTO ->
                if (kind == TransactionKind.INCOME) "行動郵局入帳" else "行動郵局交易"
        }
    }

    fun inferCategory(text: String, kind: TransactionKind): Triple<String, String, Boolean> {
        if (kind == TransactionKind.INCOME) {
            if (listOf("薪資", "薪水", "薪轉", "獎金", "年終").any { text.contains(it) } || text.contains("薪")) {
                return Triple("薪資／獎金", "salary", false)
            }
            if (listOf("利息", "配息", "股息", "孳息", "投資收益").any { text.contains(it) }) {
                return Triple("利息／投資", "invest", false)
            }
            if (listOf("退刷", "退款", "退費", "刷退", "退稅").any { text.contains(it) }) {
                return Triple("退款／退費", "refund", false)
            }
            if (text.contains("中獎")) return Triple("發票中獎", "prize", false)
            return Triple("其他項目", "income", false)
        }
        val cleaned = stripBalancesAndZeroFee(text)
            .replace("免手續費", "")
            .replace("無手續費", "")
        val rules = listOf(
            Pair(listOf("中油", "台塑", "全國加油", "加油", "油費", "山隆"), Triple("油費", "fuel", true)),
            Pair(listOf("高鐵", "台灣高鐵", "THSR"), Triple("高鐵", "hsr", true)),
            Pair(listOf("台鐵", "臺鐵", "火車"), Triple("台鐵", "train", true)),
            Pair(listOf("捷運", "北捷", "高捷", "桃捷", "中捷"), Triple("捷運", "mrt", true)),
            Pair(listOf("輕軌", "淡海輕軌", "安坑輕軌", "高雄輕軌"), Triple("輕軌", "tram", true)),
            Pair(listOf("公車", "客運", "統聯", "國光", "和欣", "葛瑪蘭", "悠遊卡", "一卡通", "車票"), Triple("公車／客運", "bus", true)),
            Pair(listOf("停車", "eTag", "遠通", "過路費"), Triple("停車／過路費", "parking", true)),
            Pair(listOf("Uber Eats", "foodpanda"), Triple("晚餐費", "dinner", false)),
            Pair(listOf("Uber", "55688", "GoShare", "iRent", "WeMo", "計程車", "yoxi"), Triple("計程車／共享運具", "taxi", true)),
            Pair(listOf("台電", "電力", "電費"), Triple("電費", "bolt", false)),
            Pair(listOf("水費", "自來水", "瓦斯", "天然氣"), Triple("水費／瓦斯費", "water", false)),
            Pair(listOf("中華電信", "台灣大哥大", "遠傳", "電信", "網路"), Triple("電信／網路費", "wifi", false)),
            Pair(listOf("50嵐", "85度C", "迷客夏", "清心", "麻古", "星巴克", "可不可", "得正", "手搖", "路易莎", "茶湯會", "龜記", "CoCo"), Triple("飲料費", "drink", false)),
            Pair(listOf("早餐", "美而美", "拉亞", "麥味登", "永和豆漿"), Triple("早餐費", "breakfast", false)),
            Pair(listOf("便當", "午餐", "自助餐", "大戶屋"), Triple("午餐費", "lunch", false)),
            Pair(listOf("晚餐", "宵夜"), Triple("晚餐費", "dinner", false)),
            Pair(listOf("全聯", "家樂福", "好市多", "Costco", "寶雅", "屈臣氏", "康是美"), Triple("日用品", "cart", false)),
            Pair(listOf("手續費", "帳管費", "年費", "牌照稅", "燃料稅", "所得稅", "房屋稅", "地價稅", "綜所稅", "營業稅", "繳稅", "稅款"), Triple("手續費／稅金", "fee", false))
        )
        for ((keywords, result) in rules) {
            if (keywords.any { cleaned.contains(it, ignoreCase = true) }) return result
        }
        return Triple("其他項目", "other", false)
    }
}
