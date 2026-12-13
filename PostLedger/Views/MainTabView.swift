import SwiftData
import SwiftUI

struct MainTabView: View {
    @Environment(ThemeManager.self) private var themeManager

    @Query(filter: #Predicate<TransactionRecord> { $0.needsReview == true })
    private var pendingTransactions: [TransactionRecord]

    @Query(filter: #Predicate<InvoiceRecord> { $0.statusRaw == "pending" })
    private var pendingInvoices: [InvoiceRecord]

    var body: some View {
        TabView {
            DashboardView()
                .tabItem {
                    Label("總覽", systemImage: "wallet.bifold.fill")
                }

            TransactionListView()
                .tabItem {
                    Label("明細", systemImage: "list.bullet.rectangle.portrait")
                }
                .badge(pendingTransactions.count)

            AnalyticsView()
                .tabItem {
                    Label("統計", systemImage: "chart.bar.xaxis")
                }

            InvoiceCenterView()
                .tabItem {
                    Label("載具", systemImage: "qrcode.viewfinder")
                }
                .badge(pendingInvoices.count)

            SettingsView()
                .tabItem {
                    Label("設定", systemImage: "gearshape.fill")
                }
        }
        .tint(themeManager.primaryColor)
    }
}
