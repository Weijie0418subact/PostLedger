package com.postledger.app

import android.Manifest
import android.content.Intent
import android.os.Build
import android.os.Bundle
import androidx.activity.ComponentActivity
import androidx.activity.compose.setContent
import androidx.activity.result.contract.ActivityResultContracts
import androidx.activity.viewModels
import androidx.compose.animation.AnimatedVisibility
import androidx.compose.animation.fadeOut
import androidx.compose.foundation.Image
import androidx.compose.foundation.background
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.filled.AccountBalanceWallet
import androidx.compose.material.icons.filled.BarChart
import androidx.compose.material.icons.filled.QrCode2
import androidx.compose.material.icons.filled.ReceiptLong
import androidx.compose.material.icons.filled.Settings
import androidx.compose.material3.Badge
import androidx.compose.material3.BadgedBox
import androidx.compose.material3.ExperimentalMaterial3Api
import androidx.compose.material3.Icon
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.NavigationBar
import androidx.compose.material3.NavigationBarItem
import androidx.compose.material3.Scaffold
import androidx.compose.material3.SnackbarHost
import androidx.compose.material3.SnackbarHostState
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.collectAsState
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableIntStateOf
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.saveable.rememberSaveable
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.layout.ContentScale
import androidx.compose.ui.res.painterResource
import androidx.compose.ui.text.font.FontFamily
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import com.postledger.app.data.AlternateAppIconOption
import com.postledger.app.data.InvoiceStatus
import com.postledger.app.ui.components.AppVersionBadgeRow
import com.postledger.app.ui.screens.AnalyticsScreen
import com.postledger.app.ui.screens.DashboardScreen
import com.postledger.app.ui.screens.InvoicesScreen
import com.postledger.app.ui.screens.SettingsScreen
import com.postledger.app.ui.screens.TransactionsScreen
import com.postledger.app.ui.theme.PostLedgerTheme
import com.postledger.app.viewmodel.PostLedgerViewModel
import kotlinx.coroutines.delay

class MainActivity : ComponentActivity() {
    private val viewModel: PostLedgerViewModel by viewModels()

    private val notifPermLauncher = registerForActivityResult(
        ActivityResultContracts.RequestPermission()
    ) { /* optional runtime permission on Android 13+ */ }

    override fun onCreate(savedInstanceState: Bundle?) {
        super.onCreate(savedInstanceState)

        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.TIRAMISU) {
            notifPermLauncher.launch(Manifest.permission.POST_NOTIFICATIONS)
        }

        intent?.data?.let { viewModel.handleDeepLink(it) }

        setContent {
            val prefs by viewModel.prefsState.collectAsState()
            PostLedgerTheme(prefs = prefs) {
                PostLedgerRoot(viewModel = viewModel)
            }
        }
    }

    override fun onNewIntent(intent: Intent) {
        super.onNewIntent(intent)
        intent.data?.let { viewModel.handleDeepLink(it) }
    }
}

@OptIn(ExperimentalMaterial3Api::class)
@Composable
private fun PostLedgerRoot(viewModel: PostLedgerViewModel) {
    val transactions by viewModel.transactions.collectAsState()
    val invoices by viewModel.invoices.collectAsState()
    val prefs by viewModel.prefsState.collectAsState()
    val toastMessage by viewModel.toastMessage.collectAsState()

    val snackbarHostState = remember { SnackbarHostState() }
    var selectedTab by rememberSaveable { mutableIntStateOf(0) }
    var showSplash by rememberSaveable { mutableStateOf(true) }

    val pendingTxCount = remember(transactions) { transactions.count { it.needsReview } }
    val pendingInvoiceCount = remember(invoices) { invoices.count { it.status == InvoiceStatus.PENDING } }

    LaunchedEffect(Unit) {
        delay(850)
        showSplash = false
    }

    LaunchedEffect(toastMessage) {
        val msg = toastMessage ?: return@LaunchedEffect
        snackbarHostState.showSnackbar(msg)
        viewModel.clearToast()
    }

    Box(modifier = Modifier.fillMaxSize()) {
        Scaffold(
            snackbarHost = { SnackbarHost(snackbarHostState) },
            bottomBar = {
                NavigationBar {
                    NavigationBarItem(
                        selected = selectedTab == 0,
                        onClick = { selectedTab = 0 },
                        icon = { Icon(Icons.Default.AccountBalanceWallet, contentDescription = "總覽") },
                        label = { Text("總覽") }
                    )
                    NavigationBarItem(
                        selected = selectedTab == 1,
                        onClick = { selectedTab = 1 },
                        icon = {
                            BadgedBox(badge = { if (pendingTxCount > 0) Badge { Text("$pendingTxCount") } }) {
                                Icon(Icons.Default.ReceiptLong, contentDescription = "明細")
                            }
                        },
                        label = { Text("明細") }
                    )
                    NavigationBarItem(
                        selected = selectedTab == 2,
                        onClick = { selectedTab = 2 },
                        icon = { Icon(Icons.Default.BarChart, contentDescription = "統計") },
                        label = { Text("統計") }
                    )
                    NavigationBarItem(
                        selected = selectedTab == 3,
                        onClick = { selectedTab = 3 },
                        icon = {
                            BadgedBox(badge = { if (pendingInvoiceCount > 0) Badge { Text("$pendingInvoiceCount") } }) {
                                Icon(Icons.Default.QrCode2, contentDescription = "載具")
                            }
                        },
                        label = { Text("載具") }
                    )
                    NavigationBarItem(
                        selected = selectedTab == 4,
                        onClick = { selectedTab = 4 },
                        icon = { Icon(Icons.Default.Settings, contentDescription = "設定") },
                        label = { Text("設定") }
                    )
                }
            }
        ) { innerPadding ->
            Box(modifier = Modifier.padding(innerPadding)) {
                when (selectedTab) {
                    0 -> DashboardScreen(viewModel)
                    1 -> TransactionsScreen(viewModel)
                    2 -> AnalyticsScreen(viewModel)
                    3 -> InvoicesScreen(viewModel)
                    else -> SettingsScreen(viewModel)
                }
            }
        }

        AnimatedVisibility(visible = showSplash, exit = fadeOut()) {
            val activeIcon = AlternateAppIconOption.fromKey(prefs.activeIconKey)
            Box(
                modifier = Modifier
                    .fillMaxSize()
                    .background(MaterialTheme.colorScheme.background),
                contentAlignment = Alignment.Center
            ) {
                Column(
                    horizontalAlignment = Alignment.CenterHorizontally,
                    verticalArrangement = Arrangement.Center
                ) {
                    Image(
                        painter = painterResource(activeIcon.previewDrawableRes),
                        contentDescription = "郵袋記帳",
                        contentScale = ContentScale.Crop,
                        modifier = Modifier
                            .size(120.dp)
                            .clip(RoundedCornerShape(28.dp))
                    )
                    Spacer(Modifier.height(18.dp))
                    Text("郵袋記帳", fontSize = 24.sp, fontWeight = FontWeight.Bold)
                    Text("PostLedger", fontSize = 12.sp, color = MaterialTheme.colorScheme.onSurfaceVariant)
                    Spacer(Modifier.height(48.dp))
                    AppVersionBadgeRow(
                        tint = MaterialTheme.colorScheme.onSurfaceVariant,
                        versionFontSize = 12.sp,
                        badgeFontSize = 10.sp,
                        monospace = true
                    )
                }
            }
        }
    }
}
