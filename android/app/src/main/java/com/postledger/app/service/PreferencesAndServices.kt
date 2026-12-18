package com.postledger.app.service

import android.app.AlarmManager
import android.app.NotificationChannel
import android.app.NotificationManager
import android.app.PendingIntent
import android.content.BroadcastReceiver
import android.content.ComponentName
import android.content.Context
import android.content.Intent
import android.content.pm.PackageManager
import android.provider.Settings
import android.service.notification.NotificationListenerService
import android.service.notification.StatusBarNotification
import androidx.core.app.NotificationCompat
import com.postledger.app.MainActivity
import com.postledger.app.R
import com.postledger.app.data.AlternateAppIconOption
import com.postledger.app.data.PostLedgerDatabase
import com.postledger.app.data.SupportedShortcutBank
import kotlinx.coroutines.CoroutineScope
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.SupervisorJob
import kotlinx.coroutines.flow.MutableStateFlow
import kotlinx.coroutines.flow.StateFlow
import kotlinx.coroutines.flow.asStateFlow
import kotlinx.coroutines.launch
import java.util.Calendar

data class ThemePreset(
    val name: String,
    val hex: String,
    val subtitle: String
)

data class AppPrefsState(
    val primaryHex: String = "#157F63",
    val useCustomButtonColor: Boolean = false,
    val buttonHex: String = "#157F63",
    val useCustomBankColor: Boolean = false,
    val bankHex: String = "#157F63",
    val useCustomCashColor: Boolean = false,
    val cashHex: String = "#D97706",
    val useCustomChartColor: Boolean = false,
    val chartHex: String = "#157F63",
    val hideBankBalance: Boolean = false,
    val featuredBankId: String = "",
    val featuredCashId: String = "",
    val carrierBarcode: String = "/AB12345",
    val developerModeEnabled: Boolean = false,
    val developerNotes: String = "",
    val reminderEnabled: Boolean = true,
    val reminderHour: Int = 21,
    val reminderMinute: Int = 0,
    val activeIconKey: String = AlternateAppIconOption.CLASSIC_GREEN.key
) {
    val effectiveButtonHex: String get() = if (useCustomButtonColor) buttonHex else primaryHex
    val effectiveBankHex: String get() = if (useCustomBankColor) bankHex else primaryHex
    val effectiveCashHex: String get() = if (useCustomCashColor) cashHex else "#D97706"
    val effectiveChartHex: String get() = if (useCustomChartColor) chartHex else primaryHex
}

class AppPreferences(context: Context) {
    private val prefs = context.applicationContext.getSharedPreferences("postledger_prefs", Context.MODE_PRIVATE)
    private val _state = MutableStateFlow(load())
    val state: StateFlow<AppPrefsState> = _state.asStateFlow()

    private fun load(): AppPrefsState {
        val primary = prefs.getString("primaryHex", "#157F63") ?: "#157F63"
        return AppPrefsState(
            primaryHex = primary,
            useCustomButtonColor = prefs.getBoolean("useCustomButton", false),
            buttonHex = prefs.getString("buttonHex", primary) ?: primary,
            useCustomBankColor = prefs.getBoolean("useCustomBank", false),
            bankHex = prefs.getString("bankHex", primary) ?: primary,
            useCustomCashColor = prefs.getBoolean("useCustomCash", false),
            cashHex = prefs.getString("cashHex", "#D97706") ?: "#D97706",
            useCustomChartColor = prefs.getBoolean("useCustomChart", false),
            chartHex = prefs.getString("chartHex", primary) ?: primary,
            hideBankBalance = prefs.getBoolean("hideBankBalance", false),
            featuredBankId = prefs.getString("featuredBankId", "") ?: "",
            featuredCashId = prefs.getString("featuredCashId", "") ?: "",
            carrierBarcode = prefs.getString("carrierBarcode", "/AB12345") ?: "/AB12345",
            developerModeEnabled = prefs.getBoolean("developerModeEnabled", false),
            developerNotes = prefs.getString("developerNotes", "") ?: "",
            reminderEnabled = prefs.getBoolean("reminderEnabled", true),
            reminderHour = prefs.getInt("reminderHour", 21),
            reminderMinute = prefs.getInt("reminderMinute", 0),
            activeIconKey = prefs.getString("activeIconKey", AlternateAppIconOption.CLASSIC_GREEN.key)
                ?: AlternateAppIconOption.CLASSIC_GREEN.key
        )
    }

    fun update(transform: (AppPrefsState) -> AppPrefsState) {
        val next = transform(_state.value)
        _state.value = next
        prefs.edit()
            .putString("primaryHex", next.primaryHex)
            .putBoolean("useCustomButton", next.useCustomButtonColor)
            .putString("buttonHex", next.buttonHex)
            .putBoolean("useCustomBank", next.useCustomBankColor)
            .putString("bankHex", next.bankHex)
            .putBoolean("useCustomCash", next.useCustomCashColor)
            .putString("cashHex", next.cashHex)
            .putBoolean("useCustomChart", next.useCustomChartColor)
            .putString("chartHex", next.chartHex)
            .putBoolean("hideBankBalance", next.hideBankBalance)
            .putString("featuredBankId", next.featuredBankId)
            .putString("featuredCashId", next.featuredCashId)
            .putString("carrierBarcode", next.carrierBarcode)
            .putBoolean("developerModeEnabled", next.developerModeEnabled)
            .putString("developerNotes", next.developerNotes)
            .putBoolean("reminderEnabled", next.reminderEnabled)
            .putInt("reminderHour", next.reminderHour)
            .putInt("reminderMinute", next.reminderMinute)
            .putString("activeIconKey", next.activeIconKey)
            .apply()
    }

    companion object {
        val presets = listOf(
            ThemePreset("郵政經典綠", "#157F63", "經典穩重"),
            ThemePreset("薄荷蘇打", "#06B6D4", "清爽透亮"),
            ThemePreset("電光紫羅蘭", "#8B5CF6", "潮流活力"),
            ThemePreset("蜜桃珊瑚", "#FB7185", "溫柔亮眼"),
            ThemePreset("落日暖橘", "#F97316", "元氣滿點"),
            ThemePreset("海鹽晴空藍", "#3B82F6", "俐落清新"),
            ThemePreset("青檸萊姆", "#65A30D", "鮮活自然"),
            ThemePreset("莓果氣泡粉", "#EC4899", "甜酷撞色")
        )
    }
}

object AppIconManager {
    fun applyIcon(context: Context, option: AlternateAppIconOption) {
        val pm = context.packageManager
        val pkg = context.packageName
        // Enable the selected alias first, then disable others so launcher never temporarily loses the app entry
        pm.setComponentEnabledSetting(
            ComponentName(pkg, option.aliasClassName),
            PackageManager.COMPONENT_ENABLED_STATE_ENABLED,
            PackageManager.DONT_KILL_APP
        )
        AlternateAppIconOption.entries
            .filter { it != option }
            .forEach { other ->
                pm.setComponentEnabledSetting(
                    ComponentName(pkg, other.aliasClassName),
                    PackageManager.COMPONENT_ENABLED_STATE_DISABLED,
                    PackageManager.DONT_KILL_APP
                )
            }
    }
}

object NotificationAccessHelper {
    fun isNotificationListenerEnabled(context: Context): Boolean {
        val flat = Settings.Secure.getString(context.contentResolver, "enabled_notification_listeners") ?: return false
        return flat.contains(context.packageName)
    }

    fun openNotificationListenerSettings(context: Context) {
        val intent = Intent(Settings.ACTION_NOTIFICATION_LISTENER_SETTINGS).apply {
            addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)
        }
        context.startActivity(intent)
    }
}

class BankNotificationListenerService : NotificationListenerService() {
    private val scope = CoroutineScope(SupervisorJob() + Dispatchers.IO)

    override fun onNotificationPosted(sbn: StatusBarNotification?) {
        val notification = sbn?.notification ?: return
        val pkg = sbn.packageName.orEmpty().lowercase()
        val extras = notification.extras ?: return
        val title = extras.getCharSequence("android.title")?.toString().orEmpty()
        val body = extras.getCharSequence("android.bigText")?.toString()
            ?: extras.getCharSequence("android.text")?.toString().orEmpty()
        if (body.isBlank()) return

        val detectedByPkg = when {
            pkg.contains("post") && (pkg.contains("tw") || pkg.contains("ipost")) -> SupportedShortcutBank.POST_OFFICE
            pkg.contains("ctbc") -> SupportedShortcutBank.CTBC
            pkg.contains("sinopac") || pkg.contains("dawho") -> SupportedShortcutBank.SINOPAC
            else -> SupportedShortcutBank.AUTO
        }

        val combined = "$title $body"
        val resolvedBank = BankNotificationParser.detectBank(combined, detectedByPkg)
        // Only capture recognized bank notifications (Post Office / CTBC / SinoPac)
        if (resolvedBank == SupportedShortcutBank.AUTO) return

        scope.launch {
            val db = PostLedgerDatabase.getInstance(applicationContext)
            PostLedgerDatabase.seedDefaultsIfNeeded(db.dao())
            BankNotificationParser.importNotification(
                title = title,
                body = body,
                receivedAtMillis = sbn.postTime.takeIf { it > 0 } ?: System.currentTimeMillis(),
                preferredBank = resolvedBank,
                dao = db.dao()
            )
        }
    }
}

object DailyReminderScheduler {
    const val CHANNEL_ID = "postledger_daily_reminder"
    private const val REQUEST_CODE = 2100

    fun ensureChannel(context: Context) {
        val nm = context.getSystemService(Context.NOTIFICATION_SERVICE) as NotificationManager
        val channel = NotificationChannel(
            CHANNEL_ID,
            "每日記帳提醒",
            NotificationManager.IMPORTANCE_DEFAULT
        ).apply {
            description = "每天晚間提醒您核對本日現金與銀行消費"
        }
        nm.createNotificationChannel(channel)
    }

    fun syncSchedule(context: Context, enabled: Boolean, hour: Int, minute: Int) {
        ensureChannel(context)
        val alarmManager = context.getSystemService(Context.ALARM_SERVICE) as AlarmManager
        val intent = Intent(context, DailyReminderReceiver::class.java)
        val pi = PendingIntent.getBroadcast(
            context,
            REQUEST_CODE,
            intent,
            PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE
        )
        alarmManager.cancel(pi)
        if (!enabled) return

        val cal = Calendar.getInstance().apply {
            set(Calendar.HOUR_OF_DAY, hour)
            set(Calendar.MINUTE, minute)
            set(Calendar.SECOND, 0)
            set(Calendar.MILLISECOND, 0)
            if (timeInMillis <= System.currentTimeMillis()) {
                add(Calendar.DAY_OF_YEAR, 1)
            }
        }
        alarmManager.setInexactRepeating(
            AlarmManager.RTC_WAKEUP,
            cal.timeInMillis,
            AlarmManager.INTERVAL_DAY,
            pi
        )
    }

    fun sendImmediateTestNotification(context: Context) {
        ensureChannel(context)
        val nm = context.getSystemService(Context.NOTIFICATION_SERVICE) as NotificationManager
        val openIntent = Intent(context, MainActivity::class.java)
        val pi = PendingIntent.getActivity(
            context,
            0,
            openIntent,
            PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE
        )
        val notif = NotificationCompat.Builder(context, CHANNEL_ID)
            .setSmallIcon(R.mipmap.ic_launcher_default)
            .setContentTitle("郵袋記帳・測試提醒")
            .setContentText("記得核對今日現金消費、銀行入帳與待確認載具發票！")
            .setAutoCancel(true)
            .setContentIntent(pi)
            .build()
        nm.notify(2101, notif)
    }
}

class DailyReminderReceiver : BroadcastReceiver() {
    override fun onReceive(context: Context, intent: Intent?) {
        DailyReminderScheduler.ensureChannel(context)
        val nm = context.getSystemService(Context.NOTIFICATION_SERVICE) as NotificationManager
        val openIntent = Intent(context, MainActivity::class.java)
        val pi = PendingIntent.getActivity(
            context,
            0,
            openIntent,
            PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE
        )
        val notif = NotificationCompat.Builder(context, DailyReminderScheduler.CHANNEL_ID)
            .setSmallIcon(R.mipmap.ic_launcher_default)
            .setContentTitle("郵袋記帳・晚間記帳提醒")
            .setContentText("今天有現金消費或待確認銀行通知嗎？點此花 30 秒核對收支。")
            .setAutoCancel(true)
            .setContentIntent(pi)
            .build()
        nm.notify(2100, notif)
    }
}

class BootReminderReceiver : BroadcastReceiver() {
    override fun onReceive(context: Context, intent: Intent?) {
        if (intent?.action == Intent.ACTION_BOOT_COMPLETED) {
            val prefs = AppPreferences(context).state.value
            DailyReminderScheduler.syncSchedule(context, prefs.reminderEnabled, prefs.reminderHour, prefs.reminderMinute)
        }
    }
}
