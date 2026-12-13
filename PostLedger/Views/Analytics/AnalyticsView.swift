import Charts
import SwiftData
import SwiftUI

struct AnalyticsView: View {
    @Environment(ThemeManager.self) private var themeManager

    @Query(sort: \TransactionRecord.date, order: .reverse)
    private var transactions: [TransactionRecord]

    @Query(sort: \WalletAccount.createdAt)
    private var wallets: [WalletAccount]

    @State private var selectedYear: Int = Calendar.current.component(.year, from: .now)
    @State private var selectedMonth: Int = Calendar.current.component(.month, from: .now)
    @State private var walletAccountIDFilter: UUID? = nil
    @State private var categoryScopeIsMonth = true
    @State private var inspectedQuarter: TransportQuarter? = nil

    private var activeWallets: [WalletAccount] {
        let banks = wallets
            .filter { $0.walletType == .bank && $0.showsOnDashboard }
            .sorted { ($0.orderIndex, $0.createdAt) < ($1.orderIndex, $1.createdAt) }
        let cash = wallets.filter { $0.walletType == .cash }
        return banks + cash
    }

    private var selectedWalletLabel: String {
        if let id = walletAccountIDFilter,
           let w = wallets.first(where: { $0.id == id }) {
            return w.name
        }
        return "全部錢包"
    }

    private var quarterStats: [TransportQuarterStat] {
        WalletBalanceService.transportQuarterlyStats(
            transactions: transactions,
            year: selectedYear,
            walletAccountIDFilter: walletAccountIDFilter,
            allWallets: wallets
        )
    }

    private var monthlyTransportStats: [TransportMonthStat] {
        WalletBalanceService.transportMonthlyStats(
            transactions: transactions,
            year: selectedYear,
            walletAccountIDFilter: walletAccountIDFilter,
            allWallets: wallets
        )
    }

    private var annualTransportTotal: Double {
        quarterStats.reduce(0.0) { $0 + $1.total }
    }

    private var categoryStats: [CategoryStat] {
        WalletBalanceService.categorySpendingStats(
            transactions: transactions,
            year: selectedYear,
            month: categoryScopeIsMonth ? selectedMonth : nil,
            walletAccountIDFilter: walletAccountIDFilter,
            allWallets: wallets
        )
    }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(spacing: 18) {
                    controlsCard
                    transportQuarterSection
                    transportMonthlySection
                    allCategoriesSection
                }
                .padding()
            }
            .background(Color(.systemGroupedBackground))
            .navigationTitle("統計分析")
            .sheet(item: $inspectedQuarter) { quarter in
                QuarterDetailSheet(
                    quarter: quarter,
                    year: selectedYear,
                    walletAccountIDFilter: walletAccountIDFilter,
                    wallets: wallets,
                    transactions: transactions
                )
            }
        }
    }

    private var controlsCard: some View {
        VStack(spacing: 12) {
            HStack {
                Button {
                    selectedYear -= 1
                } label: {
                    Image(systemName: "chevron.left.circle.fill")
                        .font(.title3)
                        .foregroundStyle(themeManager.arrowColor)
                }

                Spacer()
                Text("\(String(selectedYear)) 年")
                    .font(.headline)
                Spacer()

                Button {
                    selectedYear += 1
                } label: {
                    Image(systemName: "chevron.right.circle.fill")
                        .font(.title3)
                        .foregroundStyle(themeManager.arrowColor)
                }
            }

            HStack {
                Text("統計錢包範圍")
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
                Spacer()
                Menu {
                    Button("全部錢包") { walletAccountIDFilter = nil }
                    Divider()
                    ForEach(activeWallets) { wallet in
                        Button(wallet.name) { walletAccountIDFilter = wallet.id }
                    }
                } label: {
                    Label(selectedWalletLabel, systemImage: "chevron.up.chevron.down")
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(themeManager.buttonColor)
                }
            }
        }
        .padding()
        .background(Color(.secondarySystemGroupedBackground))
        .clipShape(RoundedRectangle(cornerRadius: 16))
    }

    private var transportQuarterSection: some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack {
                Label("交通費季度總支出", systemImage: "car.2.fill")
                    .font(.headline)
                Spacer()
                Text("年度合計 \(CurrencyFormatter.format(annualTransportTotal))")
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(.secondary)
            }

            Text("季度劃分：假1（1–2月）、上（3–6月）、假2（7–8月）、下（9–12月），涵蓋油費、三鐵、輕軌、公車及舊版車票／交通。")
                .font(.caption)
                .foregroundStyle(.secondary)

            Chart(quarterStats) { item in
                BarMark(
                    x: .value("季度", item.quarter.fullLabel),
                    y: .value("金額", item.total)
                )
                .foregroundStyle(themeManager.chartColor.gradient)
                .cornerRadius(6)
                .annotation(position: .top) {
                    if item.total > 0 {
                        Text(CurrencyFormatter.format(item.total))
                            .font(.caption2.monospacedDigit())
                            .foregroundStyle(.secondary)
                    }
                }
            }
            .frame(height: 170)

            LazyVGrid(columns: [GridItem(.flexible(), spacing: 12), GridItem(.flexible(), spacing: 12)], spacing: 12) {
                ForEach(quarterStats) { stat in
                    Button {
                        inspectedQuarter = stat.quarter
                    } label: {
                        VStack(alignment: .leading, spacing: 6) {
                            HStack {
                                Text(stat.quarter.title)
                                    .font(.headline)
                                    .foregroundStyle(themeManager.chartColor)
                                Text(stat.quarter.subtitle)
                                    .font(.caption)
                                    .foregroundStyle(.secondary)
                                Spacer()
                                Image(systemName: "chevron.right")
                                    .font(.caption2)
                                    .foregroundStyle(themeManager.arrowColor)
                            }

                            Text(CurrencyFormatter.format(stat.total))
                                .font(.title3.bold().monospacedDigit())
                                .foregroundStyle(.primary)

                            VStack(alignment: .leading, spacing: 2) {
                                Text("油費：\(CurrencyFormatter.format(stat.fuelTotal))")
                                Text("三鐵／輕軌／票：\(CurrencyFormatter.format(stat.ticketTotal))")
                                if stat.otherTransportTotal > 0 {
                                    Text("其他交通：\(CurrencyFormatter.format(stat.otherTransportTotal))")
                                }
                                ForEach(stat.breakdown.prefix(3)) { sub in
                                    Text("・\(sub.categoryName)：\(CurrencyFormatter.format(sub.total))")
                                        .foregroundStyle(.tertiary)
                                }
                            }
                            .font(.caption2)
                            .foregroundStyle(.secondary)
                        }
                        .padding(12)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .background(Color(.tertiarySystemGroupedBackground))
                        .clipShape(RoundedRectangle(cornerRadius: 12))
                    }
                    .buttonStyle(.plain)
                }
            }
        }
        .padding()
        .background(Color(.secondarySystemGroupedBackground))
        .clipShape(RoundedRectangle(cornerRadius: 16))
    }

    private var transportMonthlySection: some View {
        VStack(alignment: .leading, spacing: 12) {
            Label("交通費每月總支出", systemImage: "calendar")
                .font(.headline)

            Chart(monthlyTransportStats) { item in
                BarMark(
                    x: .value("月份", item.label),
                    y: .value("金額", item.total)
                )
                .foregroundStyle(themeManager.cashCardColor.gradient)
                .cornerRadius(4)
            }
            .frame(height: 160)

            VStack(spacing: 6) {
                ForEach(monthlyTransportStats.filter { $0.total > 0 }) { item in
                    HStack {
                        Text(item.label)
                            .font(.subheadline.weight(.medium))
                            .frame(width: 44, alignment: .leading)
                        Text("油 \(CurrencyFormatter.format(item.fuelTotal))・票 \(CurrencyFormatter.format(item.ticketTotal))")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                        Spacer()
                        Text(CurrencyFormatter.format(item.total))
                            .font(.subheadline.bold().monospacedDigit())
                    }
                    .padding(.vertical, 3)
                }

                if monthlyTransportStats.allSatisfy({ $0.total == 0 }) {
                    Text("\(String(selectedYear)) 年尚無交通費紀錄")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                        .padding(.vertical, 8)
                }
            }
        }
        .padding()
        .background(Color(.secondarySystemGroupedBackground))
        .clipShape(RoundedRectangle(cornerRadius: 16))
    }

    private var allCategoriesSection: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack {
                Label("全部分類支出統計", systemImage: "chart.pie.fill")
                    .font(.headline)
                Spacer()
                Picker("統計範圍", selection: $categoryScopeIsMonth) {
                    Text("單月").tag(true)
                    Text("全年").tag(false)
                }
                .pickerStyle(.segmented)
                .frame(width: 130)
            }

            if categoryScopeIsMonth {
                Picker("選擇月份", selection: $selectedMonth) {
                    ForEach(1...12, id: \.self) { m in
                        Text("\(m) 月").tag(m)
                    }
                }
                .pickerStyle(.menu)
                .tint(themeManager.buttonColor)
            }

            if categoryStats.isEmpty {
                Text("此區間尚無支出資料")
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 20)
            } else {
                let totalExpense = categoryStats.reduce(0.0) { $0 + $1.total }

                Chart(categoryStats.prefix(8)) { item in
                    SectorMark(
                        angle: .value("金額", item.total),
                        innerRadius: .ratio(0.56),
                        angularInset: 1.5
                    )
                    .foregroundStyle(by: .value("分類", item.categoryName))
                }
                .frame(height: 210)

                Text("總支出：\(CurrencyFormatter.format(totalExpense))")
                    .font(.subheadline.bold())

                ForEach(categoryStats) { item in
                    HStack(spacing: 10) {
                        Image(systemName: item.icon)
                            .frame(width: 28, height: 28)
                            .background(themeManager.chartColor.opacity(0.12))
                            .foregroundStyle(themeManager.chartColor)
                            .clipShape(RoundedRectangle(cornerRadius: 7))

                        VStack(alignment: .leading, spacing: 2) {
                            HStack(spacing: 6) {
                                Text(item.categoryName)
                                    .font(.subheadline.weight(.medium))
                                if item.isTransport {
                                    Text("交通")
                                        .font(.caption2)
                                        .padding(.horizontal, 5)
                                        .padding(.vertical, 1)
                                        .background(Color.orange.opacity(0.15))
                                        .foregroundStyle(.orange)
                                        .clipShape(Capsule())
                                }
                            }
                            Text("\(item.count) 筆・\(String(format: "%.1f%%", item.percentage))")
                                .font(.caption2)
                                .foregroundStyle(.secondary)
                        }

                        Spacer()
                        Text(CurrencyFormatter.format(item.total))
                            .font(.subheadline.bold().monospacedDigit())
                    }
                    .padding(.vertical, 4)
                }
            }
        }
        .padding()
        .background(Color(.secondarySystemGroupedBackground))
        .clipShape(RoundedRectangle(cornerRadius: 16))
    }
}

private struct QuarterDetailSheet: View {
    @Environment(\.dismiss) private var dismiss
    @Environment(ThemeManager.self) private var themeManager

    let quarter: TransportQuarter
    let year: Int
    let walletAccountIDFilter: UUID?
    let wallets: [WalletAccount]
    let transactions: [TransactionRecord]

    private var matchingRecords: [TransactionRecord] {
        let calendar = Calendar.current
        return transactions.filter { record in
            guard record.kind == .expense else { return false }
            guard record.isTransport || WalletBalanceService.isTransportCategoryName(record.categoryName) else { return false }
            if let walletAccountIDFilter,
               let wallet = wallets.first(where: { $0.id == walletAccountIDFilter }) {
                guard WalletBalanceService.matches(transaction: record, wallet: wallet, allWallets: wallets) else {
                    return false
                }
            }
            let comps = calendar.dateComponents([.year, .month], from: record.date)
            return comps.year == year && comps.month.map(quarter.months.contains) == true
        }
    }

    var body: some View {
        NavigationStack {
            List {
                if matchingRecords.isEmpty {
                    ContentUnavailableView("本季尚無交通支出", systemImage: "car")
                } else {
                    Section("本季總計 \(CurrencyFormatter.format(matchingRecords.reduce(0) { $0 + abs($1.amount) }))") {
                        ForEach(matchingRecords) { record in
                            TransactionRowView(record: record)
                        }
                    }
                }
            }
            .navigationTitle("\(String(year)) 年 \(quarter.fullLabel) 交通明細")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("完成") { dismiss() }
                        .tint(themeManager.buttonColor)
                }
            }
        }
    }
}
