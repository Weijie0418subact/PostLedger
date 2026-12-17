package com.postledger.app.ui.theme

import androidx.compose.foundation.isSystemInDarkTheme
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.darkColorScheme
import androidx.compose.material3.lightColorScheme
import androidx.compose.runtime.Composable
import androidx.compose.ui.graphics.Color
import com.postledger.app.service.AppPrefsState

fun parseHexColor(hex: String, fallback: Color = Color(0xFF157F63)): Color {
    val cleaned = hex.trim().removePrefix("#")
    return runCatching {
        when (cleaned.length) {
            6 -> Color(("FF$cleaned").toLong(16))
            8 -> Color(cleaned.toLong(16))
            else -> fallback
        }
    }.getOrDefault(fallback)
}

@Composable
fun PostLedgerTheme(
    prefs: AppPrefsState,
    darkTheme: Boolean = isSystemInDarkTheme(),
    content: @Composable () -> Unit
) {
    val primary = parseHexColor(prefs.primaryHex)
    val cash = parseHexColor(prefs.effectiveCashHex, Color(0xFFD97706))

    val colorScheme = if (darkTheme) {
        darkColorScheme(
            primary = primary,
            onPrimary = Color.White,
            secondary = cash,
            onSecondary = Color.White,
            background = Color(0xFF0E1114),
            surface = Color(0xFF171B20),
            surfaceVariant = Color(0xFF222830),
            error = Color(0xFFEF4444)
        )
    } else {
        lightColorScheme(
            primary = primary,
            onPrimary = Color.White,
            secondary = cash,
            onSecondary = Color.White,
            background = Color(0xFFF3F4F6),
            surface = Color.White,
            surfaceVariant = Color(0xFFEAECEF),
            error = Color(0xFFDC2626)
        )
    }

    MaterialTheme(
        colorScheme = colorScheme,
        content = content
    )
}
