import Charts
import SwiftData
import SwiftUI

struct AnalyticsView: View {
    @Environment(ThemeManager.self) private var themeManager

    @Query(sort: \TransactionRecord.date, order: .reverse)
    private var transactions: [TransactionRecord]

    @Query(sort: \WalletAccount.createdAt)
    private var wallets: [WalletAccount]

    @Query(sort: \CategoryItem.sortOrder)
    private var categories: [CategoryItem]

    @State private var selectedYear: Int = Calendar.current.component(.year, from: .now)
    @State private var selectedMonth: Int = Calendar.current.component(.month, from: .now)
    @State private var walletAccountIDFilter: UUID? = nil
    @State private var categoryScopeIsMonth = true
    @State private var inspectedQuarter: TransportQuarter? = nil
    @State private var showQuickTicketSheet = false
    @State private var showTicketHistorySheet = false

    private var activeWallets: [WalletAccount] {
        let banks = wallets
            .filter { $0.walletType == .bank && $0.showsOnDashboard }
            .sorted { ($0.orderIndex, $0.createdAt) < ($1.orderIndex, $1.createdAt) }
        let cash = wallets
            .filter { $0.walletType == .cash && $0.showsOnDashboard }
            .sorted { ($0.orderIndex, $0.createdAt) < ($1.orderIndex, $1.createdAt) }
        return banks + cash
    }

    private var hiddenWallets: [WalletAccount] {
        wallets
            .filter { !$0.showsOnDashboard }
            .sorted { ($0.orderIndex, $0.createdAt) < ($1.orderIndex, $1.createdAt) }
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

    private var yearTicketRecords: [TransactionRecord] {
        WalletBalanceService.transportTicketRecords(
            transactions: transactions,
            year: selectedYear,
            walletAccountIDFilter: walletAccountIDFilter,
            allWallets: wallets
        )
    }

    private var annualTicketTotal: Double {
        yearTicketRecords.reduce(0.0) { $0 + abs($1.amount) }
    }

    private var annualNonLedgerTicketTotal: Double {
        yearTicketRecords
            .filter(\.isExcludedFromIncomeExpense)
            .reduce(0.0) { $0 + abs($1.amount) }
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
            .toolbar {
                ToolbarItem(placement: .primaryAction) {
                    Button {
                        showQuickTicketSheet = true
                    } label: {
                        Label("新增車票", systemImage: "ticket.fill")
                            .font(.subheadline.weight(.semibold))
                    }
                    .tint(themeManager.buttonColor)
                }
            }
            .sheet(item: $inspectedQuarter) { quarter in
                QuarterDetailSheet(
                    quarter: quarter,
                    year: selectedYear,
                    walletAccountIDFilter: walletAccountIDFilter,
                    wallets: wallets
                )
            }
            .sheet(isPresented: $showQuickTicketSheet) {
                QuickAddTicketSheet(
                    availableWallets: activeWallets,
                    categories: categories
                )
            }
            .sheet(isPresented: $showTicketHistorySheet) {
                TicketHistorySheet(
                    year: selectedYear,
                    walletAccountIDFilter: walletAccountIDFilter,
                    wallets: wallets,
                    onAddTicket: {
                        showTicketHistorySheet = false
                        Task { @MainActor in
                            try? await Task.sleep(for: .milliseconds(250))
                            showQuickTicketSheet = true
                        }
                    }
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
                    if !hiddenWallets.isEmpty {
                        Section("已隱藏錢包") {
                            ForEach(hiddenWallets) { wallet in
                                Button("\(wallet.name)（已隱藏）") { walletAccountIDFilter = wallet.id }
                            }
                        }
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
                Button {
                    showQuickTicketSheet = true
                } label: {
                    Label("新增車票", systemImage: "plus")
                        .font(.caption.weight(.bold))
                        .padding(.horizontal, 10)
                        .padding(.vertical, 6)
                        .foregroundStyle(.white)
                        .background(themeManager.buttonColor)
                        .clipShape(Capsule())
                }
                .buttonStyle(.plain)
            }

            // Annual Transport + Ticket Total Summary Strip
            HStack(spacing: 10) {
                VStack(alignment: .leading, spacing: 3) {
                    Text("\(String(selectedYear)) 年交通總花費")
                        .font(.caption2)
                        .foregroundStyle(.secondary)
                    Text(CurrencyFormatter.format(annualTransportTotal))
                        .font(.headline.bold().monospacedDigit())
                        .foregroundStyle(.primary)
                }
                .frame(maxWidth: .infinity, alignment: .leading)

                Divider().frame(height: 32)

                Button {
                    showTicketHistorySheet = true
                } label: {
                    VStack(alignment: .leading, spacing: 3) {
                        HStack(spacing: 4) {
                            Text("車票總計（\(yearTicketRecords.count) 張）")
                                .font(.caption2)
                                .foregroundStyle(.secondary)
                            Image(systemName: "chevron.right")
                                .font(.system(size: 9, weight: .semibold))
                                .foregroundStyle(themeManager.arrowColor)
                        }
                        Text(CurrencyFormatter.format(annualTicketTotal))
                            .font(.headline.bold().monospacedDigit())
                            .foregroundStyle(themeManager.chartColor)
                        if annualNonLedgerTicketTotal > 0 {
                            Text("含未入收支 \(CurrencyFormatter.format(annualNonLedgerTicketTotal))")
                                .font(.caption2)
                                .foregroundStyle(.indigo)
                        }
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                }
                .buttonStyle(.plain)
            }
            .padding(12)
            .background(Color(.tertiarySystemGroupedBackground))
            .clipShape(RoundedRectangle(cornerRadius: 12))

            Text("季度劃分：假1（1–2月）、上（3–6月）、假2（7–8月）、下（9–12月），涵蓋油費、三鐵、輕軌、公車及直接新增之車票（含未計入收支的代付車票）。")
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

// MARK: - Quick Add Ticket Sheet (Transport Statistics)

private struct QuickTicketPreset: Identifiable {
    let id: String
    let label: String
    let baseAmount: Double
    let isNonReserved: Bool
    let nonReservedDeduction: Double
    let categoryName: String

    var displayPrice: Double {
        isNonReserved ? max(0, baseAmount - nonReservedDeduction) : baseAmount
    }

    static let defaults: [QuickTicketPreset] = [
        QuickTicketPreset(
            id: "banqiao_yunlin",
            label: "板橋->雲林[thsr]",
            baseAmount: 900,
            isNonReserved: false,
            nonReservedDeduction: 30,
            categoryName: "高鐵"
        ),
        QuickTicketPreset(
            id: "banqiao_yunlin_free",
            label: "板橋->雲林[thsr][自由座]",
            baseAmount: 900,
            isNonReserved: true,
            nonReservedDeduction: 30,
            categoryName: "高鐵"
        ),
        QuickTicketPreset(
            id: "yunlin_banqiao",
            label: "雲林->板橋[thsr]",
            baseAmount: 900,
            isNonReserved: false,
            nonReservedDeduction: 30,
            categoryName: "高鐵"
        ),
        QuickTicketPreset(
            id: "yunlin_banqiao_free",
            label: "雲林->板橋[thsr][自由座]",
            baseAmount: 900,
            isNonReserved: true,
            nonReservedDeduction: 30,
            categoryName: "高鐵"
        )
    ]
}

private struct TicketCategoryOption: Identifiable {
    let name: String
    let icon: String
    var id: String { name }
}

private struct QuickAddTicketSheet: View {
    @Environment(\.dismiss) private var dismiss
    @Environment(\.modelContext) private var modelContext
    @Environment(ThemeManager.self) private var themeManager

    let availableWallets: [WalletAccount]
    let categories: [CategoryItem]

    @State private var baseAmountText: String = ""
    @State private var selectedPresetID: String? = nil
    @State private var includeInIncomeExpense: Bool = true
    @State private var selectedWalletID: UUID? = nil
    @State private var isNonReservedSeat: Bool = false
    @State private var nonReservedDeductionText: String = "30"
    @State private var isDiscountEnabled: Bool = false
    @State private var discountType: TicketDiscountType = .student
    @State private var discountRateText: String = "88"
    @State private var selectedCategoryName: String = "高鐵"
    @State private var date: Date = .now
    @State private var routeNote: String = ""

    private let ticketCategories: [TicketCategoryOption] = [
        TicketCategoryOption(name: "高鐵", icon: "train.side.front.car"),
        TicketCategoryOption(name: "台鐵", icon: "train.side.rear.car"),
        TicketCategoryOption(name: "捷運", icon: "tram.fill.tunnel"),
        TicketCategoryOption(name: "輕軌", icon: "tram.fill"),
        TicketCategoryOption(name: "公車／客運", icon: "bus.fill")
    ]

    private var parsedBaseAmount: Double {
        max(0, CurrencyFormatter.parseAmount(baseAmountText) ?? 0)
    }

    private var parsedNonReservedDeduction: Double {
        let cleaned = nonReservedDeductionText.replacingOccurrences(of: "-", with: "")
        return max(0, CurrencyFormatter.parseAmount(cleaned) ?? 0)
    }

    private var parsedDiscountMultiplier: Double? {
        WalletBalanceService.parseTaiwanDiscountMultiplier(discountRateText)
    }

    private var finalTicketAmount: Double {
        WalletBalanceService.computeTicketPrice(
            baseAmount: parsedBaseAmount,
            isNonReservedSeat: isNonReservedSeat,
            nonReservedDeduction: parsedNonReservedDeduction,
            isDiscountEnabled: isDiscountEnabled,
            discountText: discountRateText
        )
    }

    private var selectedWallet: WalletAccount? {
        if let id = selectedWalletID,
           let matched = availableWallets.first(where: { $0.id == id }) {
            return matched
        }
        return availableWallets.first(where: { $0.walletType == .cash }) ?? availableWallets.first
    }

    private var canSave: Bool {
        finalTicketAmount > 0 && (!isDiscountEnabled || parsedDiscountMultiplier != nil)
    }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(spacing: 16) {
                    // Top header bar matching user sketch (Title + circular X close button)
                    HStack {
                        Label("快速新增車票", systemImage: "ticket.fill")
                            .font(.title3.bold())
                            .foregroundStyle(.primary)
                        Spacer()
                        Button {
                            dismiss()
                        } label: {
                            Image(systemName: "xmark.circle.fill")
                                .font(.title2)
                                .symbolRenderingMode(.hierarchical)
                                .foregroundStyle(.secondary)
                        }
                        .buttonStyle(.plain)
                        .accessibilityLabel("關閉")
                    }
                    .padding(.top, 4)

                    // 1. 金額 + 4 個快速輸入按鈕（對應手繪圖上方區塊）
                    VStack(alignment: .leading, spacing: 12) {
                        HStack(spacing: 12) {
                            Text("金額")
                                .font(.headline)
                                .frame(width: 44, alignment: .leading)

                            HStack(spacing: 6) {
                                Text("NT$")
                                    .font(.subheadline.weight(.semibold))
                                    .foregroundStyle(.secondary)
                                TextField("輸入票價", text: $baseAmountText)
                                    .keyboardType(.decimalPad)
                                    .font(.title2.bold().monospacedDigit())
                                    .onChange(of: baseAmountText) { _, newValue in
                                        if let pid = selectedPresetID,
                                           let preset = QuickTicketPreset.defaults.first(where: { $0.id == pid }) {
                                            let currentVal = CurrencyFormatter.parseAmount(newValue) ?? -1
                                            if abs(currentVal - preset.baseAmount) > 0.001 {
                                                selectedPresetID = nil
                                            }
                                        }
                                    }
                            }
                            .padding(.horizontal, 14)
                            .padding(.vertical, 10)
                            .background(Color(.tertiarySystemGroupedBackground))
                            .overlay(
                                RoundedRectangle(cornerRadius: 12, style: .continuous)
                                    .stroke(themeManager.buttonColor.opacity(0.45), lineWidth: 1.5)
                            )
                            .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
                        }

                        if parsedBaseAmount > 0 && (isNonReservedSeat || isDiscountEnabled) {
                            HStack(spacing: 6) {
                                Image(systemName: "equal.circle.fill")
                                    .foregroundStyle(themeManager.buttonColor)
                                Text(priceBreakdownSummary)
                                    .font(.caption.weight(.semibold))
                                    .foregroundStyle(.secondary)
                                Spacer()
                                Text(CurrencyFormatter.format(finalTicketAmount))
                                    .font(.subheadline.bold().monospacedDigit())
                                    .foregroundStyle(themeManager.buttonColor)
                            }
                            .padding(.horizontal, 10)
                            .padding(.vertical, 7)
                            .background(themeManager.buttonColor.opacity(0.10))
                            .clipShape(RoundedRectangle(cornerRadius: 10))
                        }

                        // 4 Quick-input THSR presets
                        VStack(alignment: .leading, spacing: 6) {
                            Text("快速輸入")
                                .font(.caption.weight(.semibold))
                                .foregroundStyle(.secondary)

                            LazyVGrid(columns: [GridItem(.flexible(), spacing: 8), GridItem(.flexible(), spacing: 8)], spacing: 8) {
                                ForEach(QuickTicketPreset.defaults) { preset in
                                    let isSelected = (selectedPresetID == preset.id)
                                    Button {
                                        applyPreset(preset)
                                    } label: {
                                        VStack(alignment: .leading, spacing: 3) {
                                            Text(preset.label)
                                                .font(.caption.weight(.semibold))
                                                .lineLimit(1)
                                                .minimumScaleFactor(0.72)
                                            Text("NT$ \(Int(preset.displayPrice))")
                                                .font(.caption2.bold().monospacedDigit())
                                                .foregroundStyle(isSelected ? .white.opacity(0.92) : .secondary)
                                        }
                                        .frame(maxWidth: .infinity, alignment: .leading)
                                        .padding(.horizontal, 10)
                                        .padding(.vertical, 9)
                                        .background(isSelected ? themeManager.buttonColor : Color(.tertiarySystemGroupedBackground))
                                        .foregroundStyle(isSelected ? .white : .primary)
                                        .overlay(
                                            RoundedRectangle(cornerRadius: 10, style: .continuous)
                                                .stroke(isSelected ? themeManager.buttonColor : Color.secondary.opacity(0.22), lineWidth: 1)
                                        )
                                        .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
                                    }
                                    .buttonStyle(.plain)
                                }
                            }
                        }
                    }
                    .padding()
                    .background(Color(.secondarySystemGroupedBackground))
                    .clipShape(RoundedRectangle(cornerRadius: 16))

                    // 2. 加入統計支出收入 ＋ 自由座(高鐵) [-30] ＋ 折扣優惠（對應手繪圖開關區）
                    VStack(spacing: 14) {
                        // Toggle 1: 加入統計支出收入
                        VStack(alignment: .leading, spacing: 8) {
                            Toggle("加入統計支出收入", isOn: $includeInIncomeExpense)
                                .font(.subheadline.weight(.semibold))
                                .tint(themeManager.buttonColor)

                            Text(
                                includeInIncomeExpense
                                ? "會計入交通統計、收支明細並扣除所選錢包餘額。"
                                : "僅計入交通車票總花費（例如花父母的錢，不影響個人收支與錢包餘額）。"
                            )
                            .font(.caption)
                            .foregroundStyle(.secondary)

                            if includeInIncomeExpense && !availableWallets.isEmpty {
                                HStack {
                                    Text("扣款錢包")
                                        .font(.caption.weight(.medium))
                                        .foregroundStyle(.secondary)
                                    Spacer()
                                    Picker("扣款錢包", selection: $selectedWalletID) {
                                        ForEach(availableWallets) { wallet in
                                            Text(wallet.name).tag(UUID?.some(wallet.id))
                                        }
                                    }
                                    .pickerStyle(.menu)
                                    .tint(themeManager.buttonColor)
                                }
                            }
                        }

                        Divider()

                        // Toggle 2: 自由座(高鐵) [-30] [Toggle]
                        HStack(spacing: 10) {
                            Text("自由座(高鐵)")
                                .font(.subheadline.weight(.semibold))

                            HStack(spacing: 2) {
                                Text("-")
                                    .font(.subheadline.bold())
                                    .foregroundStyle(.secondary)
                                TextField("30", text: $nonReservedDeductionText)
                                    .keyboardType(.decimalPad)
                                    .multilineTextAlignment(.center)
                                    .font(.subheadline.weight(.semibold).monospacedDigit())
                                    .frame(width: 44)
                            }
                            .padding(.horizontal, 8)
                            .padding(.vertical, 5)
                            .background(Color(.tertiarySystemGroupedBackground))
                            .overlay(
                                RoundedRectangle(cornerRadius: 8)
                                    .stroke(isNonReservedSeat ? themeManager.buttonColor : Color.secondary.opacity(0.3), lineWidth: 1)
                            )
                            .clipShape(RoundedRectangle(cornerRadius: 8))

                            Spacer()

                            Toggle("自由座(高鐵)", isOn: $isNonReservedSeat)
                                .labelsHidden()
                                .tint(themeManager.buttonColor)
                                .onChange(of: isNonReservedSeat) { _, newVal in
                                    syncPresetSelectionForSeatToggle(isFreeSeat: newVal)
                                }
                        }

                        Divider()

                        // Toggle 3: 折扣優惠（學生優惠 / 早鳥優惠 + 折數預填 88 折）
                        VStack(alignment: .leading, spacing: 10) {
                            Toggle("折扣優惠", isOn: $isDiscountEnabled)
                                .font(.subheadline.weight(.semibold))
                                .tint(themeManager.buttonColor)

                            if isDiscountEnabled {
                                HStack {
                                    Text("優惠方案")
                                        .font(.subheadline)
                                        .foregroundStyle(.secondary)
                                    Spacer()
                                    Picker("優惠方案", selection: $discountType) {
                                        ForEach(TicketDiscountType.allCases) { option in
                                            Text(option.displayName).tag(option)
                                        }
                                    }
                                    .pickerStyle(.menu)
                                    .tint(themeManager.buttonColor)
                                }

                                HStack {
                                    Text("折數")
                                        .font(.subheadline)
                                        .foregroundStyle(.secondary)
                                    Spacer()
                                    HStack(spacing: 4) {
                                        TextField("88", text: $discountRateText)
                                            .keyboardType(.decimalPad)
                                            .multilineTextAlignment(.trailing)
                                            .font(.subheadline.bold().monospacedDigit())
                                            .frame(width: 56)
                                        Text("折")
                                            .font(.subheadline.weight(.semibold))
                                            .foregroundStyle(.secondary)
                                    }
                                    .padding(.horizontal, 10)
                                    .padding(.vertical, 6)
                                    .background(Color(.tertiarySystemGroupedBackground))
                                    .clipShape(RoundedRectangle(cornerRadius: 8))
                                }

                                if let mult = parsedDiscountMultiplier {
                                    Text("套用 \(discountType.displayName)（×\(String(format: "%.2f", mult))），例如輸入 88 表示 88 折，可自由修改。")
                                        .font(.caption2)
                                        .foregroundStyle(.secondary)
                                } else {
                                    Text("請輸入有效折數（例如 88、75、65 或 5）。")
                                        .font(.caption2)
                                        .foregroundStyle(.red)
                                }
                            }
                        }
                    }
                    .padding()
                    .background(Color(.secondarySystemGroupedBackground))
                    .clipShape(RoundedRectangle(cornerRadius: 16))

                    // 3. 車種、日期與路線備註（對應手繪圖下方展開欄位）
                    VStack(alignment: .leading, spacing: 12) {
                        Text("車票類別")
                            .font(.caption.weight(.semibold))
                            .foregroundStyle(.secondary)

                        ScrollView(.horizontal, showsIndicators: false) {
                            HStack(spacing: 8) {
                                ForEach(ticketCategories) { item in
                                    let isSelected = (selectedCategoryName == item.name)
                                    Button {
                                        selectedCategoryName = item.name
                                    } label: {
                                        Label(item.name, systemImage: item.icon)
                                            .font(.caption.weight(.semibold))
                                            .padding(.horizontal, 11)
                                            .padding(.vertical, 7)
                                            .background(isSelected ? themeManager.buttonColor : Color(.tertiarySystemGroupedBackground))
                                            .foregroundStyle(isSelected ? .white : .primary)
                                            .clipShape(Capsule())
                                    }
                                    .buttonStyle(.plain)
                                }
                            }
                        }

                        DatePicker("乘車日期時間", selection: $date)
                            .font(.subheadline)

                        TextField("路線／備註（例如：板橋->雲林[thsr]）", text: $routeNote)
                            .font(.subheadline)
                            .padding(.horizontal, 12)
                            .padding(.vertical, 9)
                            .background(Color(.tertiarySystemGroupedBackground))
                            .clipShape(RoundedRectangle(cornerRadius: 10))
                    }
                    .padding()
                    .background(Color(.secondarySystemGroupedBackground))
                    .clipShape(RoundedRectangle(cornerRadius: 16))

                    // Primary Save Button
                    Button {
                        saveTicket()
                    } label: {
                        HStack {
                            Image(systemName: "checkmark.circle.fill")
                            Text(
                                canSave
                                ? "新增車票・\(CurrencyFormatter.format(finalTicketAmount))"
                                : "請輸入有效車票金額"
                            )
                            .fontWeight(.bold)
                        }
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 14)
                        .foregroundStyle(.white)
                        .background(canSave ? themeManager.buttonColor : Color.gray.opacity(0.45))
                        .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
                    }
                    .buttonStyle(.plain)
                    .disabled(!canSave)
                }
                .padding()
            }
            .background(Color(.systemGroupedBackground))
            .onAppear {
                if selectedWalletID == nil {
                    selectedWalletID = availableWallets.first(where: { $0.walletType == .cash })?.id
                        ?? availableWallets.first?.id
                }
            }
        }
    }

    private var priceBreakdownSummary: String {
        var parts = ["原價 \(CurrencyFormatter.format(parsedBaseAmount))"]
        if isNonReservedSeat && parsedNonReservedDeduction > 0 {
            parts.append("自由座 -\(Int(parsedNonReservedDeduction))")
        }
        if isDiscountEnabled {
            let trimmedRate = discountRateText.trimmingCharacters(in: .whitespacesAndNewlines)
            parts.append("\(discountType.displayName) \(trimmedRate)折")
        }
        return parts.joined(separator: " → ")
    }

    private func applyPreset(_ preset: QuickTicketPreset) {
        selectedPresetID = preset.id
        baseAmountText = String(format: "%.0f", preset.baseAmount)
        nonReservedDeductionText = String(format: "%.0f", preset.nonReservedDeduction)
        isNonReservedSeat = preset.isNonReserved
        selectedCategoryName = preset.categoryName
        routeNote = preset.label
    }

    private func syncPresetSelectionForSeatToggle(isFreeSeat: Bool) {
        switch selectedPresetID {
        case "banqiao_yunlin" where isFreeSeat:
            selectedPresetID = "banqiao_yunlin_free"
            routeNote = "板橋->雲林[thsr][自由座]"
        case "banqiao_yunlin_free" where !isFreeSeat:
            selectedPresetID = "banqiao_yunlin"
            routeNote = "板橋->雲林[thsr]"
        case "yunlin_banqiao" where isFreeSeat:
            selectedPresetID = "yunlin_banqiao_free"
            routeNote = "雲林->板橋[thsr][自由座]"
        case "yunlin_banqiao_free" where !isFreeSeat:
            selectedPresetID = "yunlin_banqiao"
            routeNote = "雲林->板橋[thsr]"
        default:
            break
        }
    }

    private func saveTicket() {
        guard canSave else { return }

        let matchedCategory = categories.first(where: { !$0.isIncome && $0.name == selectedCategoryName })
            ?? categories.first(where: { $0.name == selectedCategoryName })
        let fallbackIcon = ticketCategories.first(where: { $0.name == selectedCategoryName })?.icon ?? "train.side.front.car"

        var noteParts: [String] = []
        let trimmedRoute = routeNote.trimmingCharacters(in: .whitespacesAndNewlines)
        if !trimmedRoute.isEmpty {
            noteParts.append(trimmedRoute)
        }
        if isNonReservedSeat && !trimmedRoute.contains("自由座") {
            noteParts.append("自由座(-\(Int(parsedNonReservedDeduction)))")
        }
        if isDiscountEnabled {
            let cleanRate = discountRateText.trimmingCharacters(in: .whitespacesAndNewlines)
            noteParts.append("\(discountType.displayName) \(cleanRate)折")
        }
        if !includeInIncomeExpense {
            noteParts.append("未計入收支")
        }

        let wallet = includeInIncomeExpense ? selectedWallet : nil
        let merchantName = (selectedCategoryName == "高鐵") ? "台灣高鐵" : selectedCategoryName

        let record = TransactionRecord(
            walletType: wallet?.walletType ?? .cash,
            kind: .expense,
            amount: finalTicketAmount,
            date: date,
            categoryName: matchedCategory?.name ?? selectedCategoryName,
            categoryIcon: matchedCategory?.icon ?? fallbackIcon,
            isTransport: true,
            note: noteParts.joined(separator: "・"),
            merchant: merchantName,
            source: .manual,
            walletAccountID: wallet?.id,
            walletNameSnapshot: includeInIncomeExpense ? (wallet?.name ?? "現金") : "僅計交通",
            excludeFromIncomeExpense: !includeInIncomeExpense
        )
        modelContext.insert(record)
        try? modelContext.save()
        dismiss()
    }
}

// MARK: - Ticket History Sheet & Quarter Detail Sheet

private struct TicketHistorySheet: View {
    @Environment(\.dismiss) private var dismiss
    @Environment(\.modelContext) private var modelContext
    @Environment(ThemeManager.self) private var themeManager

    @Query(sort: \TransactionRecord.date, order: .reverse)
    private var allTransactions: [TransactionRecord]

    let year: Int
    let walletAccountIDFilter: UUID?
    let wallets: [WalletAccount]
    let onAddTicket: () -> Void

    @State private var editingRecord: TransactionRecord?

    private var ticketRecords: [TransactionRecord] {
        WalletBalanceService.transportTicketRecords(
            transactions: allTransactions,
            year: year,
            walletAccountIDFilter: walletAccountIDFilter,
            allWallets: wallets
        )
    }

    private var totalTicketAmount: Double {
        ticketRecords.reduce(0.0) { $0 + abs($1.amount) }
    }

    private var selfPaidAmount: Double {
        ticketRecords.filter { !$0.isExcludedFromIncomeExpense }.reduce(0.0) { $0 + abs($1.amount) }
    }

    private var nonLedgerAmount: Double {
        ticketRecords.filter(\.isExcludedFromIncomeExpense).reduce(0.0) { $0 + abs($1.amount) }
    }

    var body: some View {
        NavigationStack {
            List {
                Section("車票花費統計") {
                    LabeledContent("總計（\(ticketRecords.count) 張）", value: CurrencyFormatter.format(totalTicketAmount))
                        .fontWeight(.bold)
                    LabeledContent("已計入收支（自付）", value: CurrencyFormatter.format(selfPaidAmount))
                    if nonLedgerAmount > 0 {
                        LabeledContent("僅計交通（未計入收支）", value: CurrencyFormatter.format(nonLedgerAmount))
                            .foregroundStyle(.indigo)
                    }
                }

                if ticketRecords.isEmpty {
                    ContentUnavailableView(
                        "\(String(year)) 年尚無車票紀錄",
                        systemImage: "ticket",
                        description: Text("點擊右上角「＋」即可快速新增高鐵、台鐵或大眾運輸車票。")
                    )
                } else {
                    Section("車票明細") {
                        ForEach(ticketRecords) { record in
                            Button {
                                editingRecord = record
                            } label: {
                                TransactionRowView(record: record)
                            }
                            .buttonStyle(.plain)
                            .swipeActions(edge: .trailing, allowsFullSwipe: true) {
                                Button(role: .destructive) {
                                    WalletBalanceService.deleteTransaction(record, in: modelContext)
                                } label: {
                                    Label("刪除", systemImage: "trash")
                                }
                                .tint(.red)
                            }
                        }
                    }
                }
            }
            .navigationTitle("\(String(year)) 年車票總計")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("完成") { dismiss() }
                }
                ToolbarItem(placement: .primaryAction) {
                    Button {
                        onAddTicket()
                    } label: {
                        Image(systemName: "plus")
                    }
                    .tint(themeManager.buttonColor)
                }
            }
            .sheet(item: $editingRecord) { record in
                TransactionEditorView(existingTransaction: record)
            }
        }
    }
}

private struct QuarterDetailSheet: View {
    @Environment(\.dismiss) private var dismiss
    @Environment(\.modelContext) private var modelContext
    @Environment(ThemeManager.self) private var themeManager

    @Query(sort: \TransactionRecord.date, order: .reverse)
    private var transactions: [TransactionRecord]

    let quarter: TransportQuarter
    let year: Int
    let walletAccountIDFilter: UUID?
    let wallets: [WalletAccount]

    @State private var editingRecord: TransactionRecord?

    private var matchingRecords: [TransactionRecord] {
        let calendar = Calendar.current
        return transactions.filter { record in
            guard record.kind == .expense else { return false }
            guard record.isTransport || WalletBalanceService.isTransportCategoryName(record.categoryName) else { return false }
            if let walletAccountIDFilter,
               let wallet = wallets.first(where: { $0.id == walletAccountIDFilter }) {
                if record.isExcludedFromIncomeExpense { return false }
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
                            Button {
                                editingRecord = record
                            } label: {
                                TransactionRowView(record: record)
                            }
                            .buttonStyle(.plain)
                            .swipeActions(edge: .trailing, allowsFullSwipe: true) {
                                Button(role: .destructive) {
                                    WalletBalanceService.deleteTransaction(record, in: modelContext)
                                } label: {
                                    Label("刪除", systemImage: "trash")
                                }
                                .tint(.red)
                            }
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
            .sheet(item: $editingRecord) { record in
                TransactionEditorView(existingTransaction: record)
            }
        }
    }
}
