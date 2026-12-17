package com.postledger.app.service

import java.time.LocalDate
import java.time.ZoneId

data class ParsedInvoice(
    val invoiceNumber: String,
    val dateMillis: Long,
    val sellerName: String,
    val amount: Double,
    val itemsSummary: String
)

object EInvoiceParser {
    private val invoiceNoRegex = Regex("""^[A-Z]{2}\d{8}$""")

    fun isValidInvoiceNumber(raw: String): Boolean =
        invoiceNoRegex.matches(raw.trim().uppercase())

    /**
     * Parses Taiwan paper e-invoice left QR Code (77-char fixed header + optional ':' item detail).
     */
    fun parseQRCode(payload: String): ParsedInvoice? {
        val text = payload.trim()
        if (text.length < 77) return null

        val invNo = text.substring(0, 10).uppercase()
        if (!isValidInvoiceNumber(invNo)) return null

        val rocYear = text.substring(10, 13).toIntOrNull() ?: return null
        val month = text.substring(13, 15).toIntOrNull() ?: return null
        val day = text.substring(15, 17).toIntOrNull() ?: return null

        val totalHex = text.substring(29, 37)
        val amount = totalHex.toLongOrNull(16)?.toDouble() ?: return null
        if (amount <= 0.0) return null

        val sellerTaxId = text.substring(45, 53)
        val dateMillis = runCatching {
            LocalDate.of(rocYear + 1911, month, day)
                .atTime(12, 0)
                .atZone(ZoneId.systemDefault())
                .toInstant()
                .toEpochMilli()
        }.getOrElse { System.currentTimeMillis() }

        val itemsSummary = if (text.length > 77) {
            val extra = text.substring(77).split(":").filter { it.isNotBlank() }
            if (extra.size >= 5) {
                extra.drop(3).chunked(3).mapNotNull { chunk ->
                    val name = chunk.getOrNull(0)?.trim()
                    if (!name.isNullOrBlank()) name else null
                }.joinToString("、")
            } else ""
        } else ""

        return ParsedInvoice(
            invoiceNumber = invNo,
            dateMillis = dateMillis,
            sellerName = "商店 (統編 $sellerTaxId)",
            amount = amount,
            itemsSummary = itemsSummary
        )
    }

    fun parseCSV(csvText: String): List<ParsedInvoice> {
        val results = mutableListOf<ParsedInvoice>()
        val lines = csvText.lines().map { it.trim() }.filter { it.isNotEmpty() }
        for (line in lines) {
            val cols = line.split(",").map { it.trim().trim('"') }
            val invNo = cols.firstOrNull { isValidInvoiceNumber(it) }?.uppercase() ?: continue
            val amount = cols.mapNotNull {
                val cleaned = it.replace("NT$", "", ignoreCase = true).replace("$", "").replace(",", "").trim()
                cleaned.toDoubleOrNull()?.takeIf { v -> v > 0 && v < 10_000_000 }
            }.lastOrNull() ?: continue

            val dateMillis = cols.firstNotNullOfOrNull { parseDateFlexible(it) } ?: System.currentTimeMillis()
            val seller = cols.firstOrNull {
                it.isNotEmpty() && !isValidInvoiceNumber(it) && it.toDoubleOrNull() == null && parseDateFlexible(it) == null && it.length >= 2
            } ?: "載具商店"

            results += ParsedInvoice(
                invoiceNumber = invNo,
                dateMillis = dateMillis,
                sellerName = seller,
                amount = amount,
                itemsSummary = ""
            )
        }
        return results
    }

    private fun parseDateFlexible(raw: String): Long? {
        val m = Regex("""^(\d{4})[/-](\d{1,2})[/-](\d{1,2})""").find(raw.trim()) ?: return null
        val y = m.groupValues[1].toIntOrNull() ?: return null
        val mo = m.groupValues[2].toIntOrNull() ?: return null
        val d = m.groupValues[3].toIntOrNull() ?: return null
        return runCatching {
            LocalDate.of(y, mo, d).atTime(12, 0).atZone(ZoneId.systemDefault()).toInstant().toEpochMilli()
        }.getOrNull()
    }
}

object Code39Encoder {
    private val patterns: Map<Char, String> = mapOf(
        '0' to "nnnwwnwnn", '1' to "wnnwnnnnw", '2' to "nnwwnnnnw", '3' to "wnwwnnnnn",
        '4' to "nnnwwnnnw", '5' to "wnnwwnnnn", '6' to "nnwwwnnnn", '7' to "nnnwnnwnw",
        '8' to "wnnwnnwnn", '9' to "nnwwnnwnn", 'A' to "wnnnnwnnw", 'B' to "nnwnnwnnw",
        'C' to "wnwnnwnnn", 'D' to "nnnnwwnnw", 'E' to "wnnnwwnnn", 'F' to "nnwnwwnnn",
        'G' to "nnnnnwwnw", 'H' to "wnnnnwwnn", 'I' to "nnwnnwwnn", 'J' to "nnnnwwwnn",
        'K' to "wnnnnnnww", 'L' to "nnwnnnnww", 'M' to "wnwnnnnwn", 'N' to "nnnnwnnww",
        'O' to "wnnnwnnwn", 'P' to "nnwnwnnwn", 'Q' to "nnnnnnwww", 'R' to "wnnnnnwwn",
        'S' to "nnwnnnwwn", 'T' to "nnnnwnwwn", 'U' to "wwnnnnnnw", 'V' to "nwwnnnnnw",
        'W' to "wwwnnnnnn", 'X' to "nwnnwnnnw", 'Y' to "wwnnwnnnn", 'Z' to "nwwnwnnnn",
        '-' to "nwnnnnwnw", '.' to "wwnnnnwnn", ' ' to "nwwnnnwnn", '$' to "nwnwnwnnn",
        '/' to "nwnwnnnwn", '+' to "nwnnnwnwn", '%' to "nnnwnwnwn", '*' to "nwnnwnwnn"
    )

    private val carrierRegex = Regex("""^/[0-9A-Z.\-+]{7}$""")

    fun isValidMobileCarrier(raw: String): Boolean =
        carrierRegex.matches(raw.trim().uppercase())

    /** Returns list of (isBar, unitWidth) segments for drawing a crisp Code 39 barcode. */
    fun encode(raw: String): List<Pair<Boolean, Int>> {
        val text = "*${raw.trim().uppercase()}*"
        val bars = mutableListOf<Pair<Boolean, Int>>()
        text.forEachIndexed { idx, ch ->
            val pattern = patterns[ch] ?: return@forEachIndexed
            pattern.forEachIndexed { pIdx, symbol ->
                val isBar = (pIdx % 2 == 0)
                val width = if (symbol == 'w') 3 else 1
                bars += Pair(isBar, width)
            }
            if (idx < text.lastIndex) {
                bars += Pair(false, 1) // narrow inter-character gap
            }
        }
        return bars
    }
}
