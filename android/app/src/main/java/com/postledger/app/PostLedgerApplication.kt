package com.postledger.app

import android.app.Application
import com.postledger.app.data.PostLedgerDatabase
import com.postledger.app.service.AppPreferences
import com.postledger.app.service.DailyReminderScheduler
import kotlinx.coroutines.CoroutineScope
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.SupervisorJob
import kotlinx.coroutines.launch

class PostLedgerApplication : Application() {
    val database: PostLedgerDatabase by lazy { PostLedgerDatabase.getInstance(this) }
    val preferences: AppPreferences by lazy { AppPreferences(this) }
    private val appScope = CoroutineScope(SupervisorJob() + Dispatchers.IO)

    override fun onCreate() {
        super.onCreate()
        appScope.launch {
            PostLedgerDatabase.seedDefaultsIfNeeded(database.dao())
        }
        val p = preferences.state.value
        DailyReminderScheduler.syncSchedule(this, p.reminderEnabled, p.reminderHour, p.reminderMinute)
    }
}
