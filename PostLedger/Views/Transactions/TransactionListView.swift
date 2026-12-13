import SwiftData
import SwiftUI

struct TransactionListView: View {
    @Environment(\.modelContext) private var modelContext
    @Environment(ThemeManager.self) private var themeManager

    @Query(sort: \TransactionRecord.date, order: .reverse)
    private var transactions: [TransactionRecord]

    @Query(sort: \WalletAccount.createdAt)
    private var wallets: [WalletAccount]

    @Query
    private var invoices: [InvoiceRecord]

    @State private var selectedMonthDate: Date = Self.startOfMonth(for: .now)
    @State private var selectedWalletAccountID: UUID? = nil
    @State private var selectedWalletTypeFallback: WalletType? = nil
    @State private var selectedKind: TransactionKind? = nil
    @State private var onlyPendingReview = false
    @State private var searchText = ""
    @State private var showAddSheet = false
    @State private var showMonthPicker = false
    @State private var editingRecord: TransactionRecord?

    private var activeWallets: [WalletAccount] {
        let banks = wallets
            .filter { $0.walletType == .bank && $0.showsOnDashboard }
            .sorted { ($0.orderIndex, $0.createdAt) < ($1.orderIndex, $1.createdAt) }
        let cash = wallets.filter { $0.walletType == .cash }
        return banks + cash
    }

    private var monthFilteredTransactions: [TransactionRecord] {
        let calendar = Calendar.current
        let targetComps = calendar.dateComponents([.year, .month], from: selectedMonthDate)

        return transactions.filter { record in
            let comps = calendar.dateComponents([.year, .month], from: record.date)
            guard comps.year == targetComps.year && comps.month == targetComps.month else {
                return false
            }

            if let selectedWalletAccountID,
               let targetWallet = wallets.first(where: { $0.id == selectedWalletAccountID }) {
                guard WalletBalanceService.matches(transaction: record, wallet: targetWallet, allWallets: wallets) else {
                    return false
                }
            } else if let selectedWalletTypeFallback {
                guard record.walletType == selectedWalletTypeFallback else { return false }
            }

            if let selectedKind, record.kind != selectedKind { return false }
            if onlyPendingReview && !record.needsReview { return false }

            let query = searchText.trimmingCharacters(in: .whitespacesAndNewlines)
            if !query.isEmpty {
                let haystack = "\(record.categoryName) \(record.merchant) \(record.note) \(record.displayWalletBadge) \(record.rawNotificationText ?? "") \(record.linkedInvoiceNumber ?? "")"
                if !haystack.localizedCaseInsensitiveContains(query) {
                    return false
                }
            }
            return true
        }
    }

    private var monthlyTotalExpense: Double {
        monthFilteredTransactions
            .filter { $0.kind == .expense }
            .reduce(0.0) { $0 + abs($1.amount) }
    }

    private var monthlyTotalIncome: Double {
        monthFilteredTransactions
            .filter { $0.kind == .income }
            .reduce(0.0) { $0 + abs($1.amount) }
    }

    private var selectedWalletLabel: String {
        if let id = selectedWalletAccountID,
           let w = wallets.first(where: { $0.id == id }) {
            return w.name
        }
        if let type = selectedWalletTypeFallback {
            return type.shortName
        }
        return "全部錢包"
    }

    private var groupedDays: [(day: Date, items: [TransactionRecord])] {
        let calendar = Calendar.current
        let grouped = Dictionary(grouping: monthFilteredTransactions) { calendar.startOfDay(for: $0.date) }
        return grouped
            .map { (day: $0.key, items: $0.value.sorted { $0.date > $1.date }) }
            .sorted { $0.day > $1.day }
    }

    var body: some View {
        NavigationStack {
            VStack(spacing: 0) {
                monthAndFilterHeader

                if monthFilteredTransactions.isEmpty {
                    ContentUnavailableView(
                        "\(monthTitle(selectedMonthDate)) 無符合明細",
                        systemImage: "tray",
                        description: Text("點擊右上角「＋」新增記帳，或切換月份／調整篩選條件。")
                    )
                } else {
                    List {
                        ForEach(groupedDays, id: \.day) { section in
                            Section {
                                ForEach(section.items) { record in
                                    Button {
                                        editingRecord = record
                                    } label: {
                                        TransactionRowView(record: record)
                                    }
                                    .buttonStyle(.plain)
                                    .swipeActions(edge: .trailing, allowsFullSwipe: true) {
                                        Button(role: .destructive) {
                                            deleteTransaction(record)
                                        } label: {
                                            Label("刪除", systemImage: "trash")
                                        }
                                        .tint(.red)
                                    }
                                    .swipeActions(edge: .leading, allowsFullSwipe: true) {
                                        if record.needsReview {
                                            Button {
                                                record.needsReview = false
                                                try? modelContext.save()
                                            } label: {
                                                Label("確認無誤", systemImage: "checkmark.circle")
                                            }
                                            .tint(.green)
                                        }
                                    }
                                }
                            } header: {
                                daySectionHeader(date: section.day, items: section.items)
                            }
                        }
                    }
                    .listStyle(.insetGrouped)
                }
            }
            .navigationTitle("收支明細")
            .searchable(text: $searchText, prompt: "搜尋分類、商家、錢包或備註")
            .toolbar {
                ToolbarItem(placement: .primaryAction) {
                    Button {
                        showAddSheet = true
                    } label: {
                        Image(systemName: "plus.circle.fill")
                            .font(.title3)
                            .foregroundStyle(themeManager.buttonColor)
                    }
                }
            }
            .sheet(isPresented: $showAddSheet) {
                if let id = selectedWalletAccountID,
                   let wallet = wallets.first(where: { $0.id == id }) {
                    TransactionEditorView(initialWalletAccount: wallet)
                } else {
                    TransactionEditorView(initialWallet: selectedWalletTypeFallback ?? .cash)
                }
            }
            .sheet(item: $editingRecord) { record in
                TransactionEditorView(existingTransaction: record)
            }
            .sheet(isPresented: $showMonthPicker) {
                MonthYearPickerSheet(selectedMonthDate: $selectedMonthDate)
            }
        }
    }

    private var monthAndFilterHeader: some View {
        VStack(spacing: 10) {
            // Interactive Month Switcher <-  <月份>  -> + Monthly Total Expense
            VStack(spacing: 10) {
                HStack {
                    Button {
                        shiftMonth(by: -1)
                    } label: {
                        Image(systemName: "chevron.left.circle.fill")
                            .font(.title2)
                            .foregroundStyle(themeManager.arrowColor)
                    }
                    .accessibilityLabel("上個月")

                    Spacer()

                    Button {
                        showMonthPicker = true
                    } label: {
                        HStack(spacing: 5) {
                            Text(monthTitle(selectedMonthDate))
                                .font(.headline.weight(.bold))
                            Image(systemName: "chevron.down.circle")
                                .font(.caption)
                                .foregroundStyle(themeManager.arrowColor)
                        }
                    }
                    .buttonStyle(.plain)

                    Spacer()

                    Button {
                        shiftMonth(by: 1)
                    } label: {
                        Image(systemName: "chevron.right.circle.fill")
                            .font(.title2)
                            .foregroundStyle(themeManager.arrowColor)
                    }
                    .accessibilityLabel("下個月")
                }

                HStack(alignment: .lastTextBaseline) {
                    VStack(alignment: .leading, spacing: 2) {
                        Text("本月總消費")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                        Text(CurrencyFormatter.format(monthlyTotalExpense))
                            .font(.title3.bold().monospacedDigit())
                            .foregroundStyle(.red)
                    }

                    Spacer()

                    VStack(alignment: .trailing, spacing: 2) {
                        Text("本月總收入")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                        Text(CurrencyFormatter.format(monthlyTotalIncome))
                            .font(.subheadline.weight(.semibold).monospacedDigit())
                            .foregroundStyle(.green)
                    }
                }
            }
            .padding(12)
            .background(Color(.secondarySystemGroupedBackground))
            .clipShape(RoundedRectangle(cornerRadius: 14))

            HStack(spacing: 8) {
                Menu {
                    Button("全部錢包") {
                        selectedWalletAccountID = nil
                        selectedWalletTypeFallback = nil
                    }
                    Divider()
                    ForEach(activeWallets) { wallet in
                        Button(wallet.name) {
                            selectedWalletAccountID = wallet.id
                            selectedWalletTypeFallback = nil
                        }
                    }
                } label: {
                    Label(selectedWalletLabel, systemImage: "wallet.pass")
                        .font(.caption.weight(.medium))
                        .padding(.horizontal, 10)
                        .padding(.vertical, 6)
                        .background(Color(.secondarySystemGroupedBackground))
                        .foregroundStyle(themeManager.buttonColor)
                        .clipShape(Capsule())
                }

                Menu {
                    Button("全部類型") { selectedKind = nil }
                    ForEach(TransactionKind.allCases) { kind in
                        Button(kind.displayName) { selectedKind = kind }
                    }
                } label: {
                    Label(selectedKind?.displayName ?? "全部類型", systemImage: "line.3.horizontal.decrease.circle")
                        .font(.caption.weight(.medium))
                        .padding(.horizontal, 10)
                        .padding(.vertical, 6)
                        .background(Color(.secondarySystemGroupedBackground))
                        .foregroundStyle(themeManager.buttonColor)
                        .clipShape(Capsule())
                }

                Toggle("待確認", isOn: $onlyPendingReview)
                    .toggleStyle(.button)
                    .font(.caption.weight(.medium))
                    .tint(.orange)

                Spacer()

                Text("\(monthFilteredTransactions.count) 筆")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
        }
        .padding(.horizontal)
        .padding(.vertical, 10)
        .background(Color(.systemGroupedBackground))
    }

    private func daySectionHeader(date: Date, items: [TransactionRecord]) -> some View {
        let dayExpense = items.filter { $0.kind == .expense }.reduce(0.0) { $0 + abs($1.amount) }
        let dayIncome = items.filter { $0.kind == .income }.reduce(0.0) { $0 + abs($1.amount) }

        return HStack {
            Text(date.formatted(.dateTime.year().month().day().weekday()))
            Spacer()
            if dayExpense > 0 {
                Text("支 \(CurrencyFormatter.format(dayExpense))")
                    .font(.caption2)
                    .foregroundStyle(.red)
            }
            if dayIncome > 0 {
                Text("收 \(CurrencyFormatter.format(dayIncome))")
                    .font(.caption2)
                    .foregroundStyle(.green)
            }
        }
    }

    private func shiftMonth(by offset: Int) {
        if let updated = Calendar.current.date(byAdding: .month, value: offset, to: selectedMonthDate) {
            selectedMonthDate = Self.startOfMonth(for: updated)
        }
    }

    private func monthTitle(_ date: Date) -> String {
        let comps = Calendar.current.dateComponents([.year, .month], from: date)
        return "\(comps.year ?? 2026) 年 \(comps.month ?? 1) 月"
    }

    private static func startOfMonth(for date: Date) -> Date {
        let comps = Calendar.current.dateComponents([.year, .month], from: date)
        return Calendar.current.date(from: comps) ?? date
    }

    private func deleteTransaction(_ record: TransactionRecord) {
        if let linkedInvNo = record.linkedInvoiceNumber,
           let invoice = invoices.first(where: { $0.invoiceNumber == linkedInvNo }) {
            invoice.status = .pending
            invoice.importedWallet = nil
            invoice.importedWalletAccountID = nil
            invoice.importedWalletName = nil
            invoice.linkedTransactionID = nil
        }
        modelContext.delete(record)
        try? modelContext.save()
    }
}

private struct MonthYearPickerSheet: View {
    @Environment(\.dismiss) private var dismiss
    @Environment(ThemeManager.self) private var themeManager

    @Binding var selectedMonthDate: Date

    @State private var year: Int = 2026
    @State private var month: Int = 12

    var body: some View {
        NavigationStack {
            Form {
                Section("選擇年月") {
                    Stepper("年份：\(String(year)) 年", value: $year, in: 2020...2035)
                    Picker("月份", selection: $month) {
                        ForEach(1...12, id: \.self) { m in
                            Text("\(m) 月").tag(m)
                        }
                    }
                    .pickerStyle(.wheel)
                    .frame(height: 140)
                }

                Section {
                    Button("跳至本月") {
                        let nowComps = Calendar.current.dateComponents([.year, .month], from: .now)
                        year = nowComps.year ?? year
                        month = nowComps.month ?? month
                    }
                    .tint(themeManager.buttonColor)
                }
            }
            .navigationTitle("切換月份")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("取消") { dismiss() }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("確定") {
                        var comps = DateComponents()
                        comps.year = year
                        comps.month = month
                        comps.day = 1
                        if let date = Calendar.current.date(from: comps) {
                            selectedMonthDate = date
                        }
                        dismiss()
                    }
                    .tint(themeManager.buttonColor)
                }
            }
            .onAppear {
                let comps = Calendar.current.dateComponents([.year, .month], from: selectedMonthDate)
                year = comps.year ?? 2026
                month = comps.month ?? 12
            }
        }
        .presentationDetents([.medium])
    }
}

struct TransactionRowView: View {
    @Environment(ThemeManager.self) private var themeManager
    let record: TransactionRecord

    private var badgeColor: Color {
        record.walletType == .bank ? themeManager.bankCardColor : themeManager.cashCardColor
    }

    private var amountColor: Color {
        switch record.kind {
        case .income: .green
        case .expense: .primary
        case .reconciliation: record.amount >= 0 ? .teal : .orange
        }
    }

    var body: some View {
        HStack(spacing: 12) {
            Image(systemName: record.categoryIcon)
                .font(.title3)
                .foregroundStyle(badgeColor)
                .frame(width: 38, height: 38)
                .background(badgeColor.opacity(0.12))
                .clipShape(RoundedRectangle(cornerRadius: 10))

            VStack(alignment: .leading, spacing: 3) {
                HStack(spacing: 6) {
                    Text(record.categoryName)
                        .font(.subheadline.weight(.semibold))
                    Text(record.displayWalletBadge)
                        .font(.caption2.weight(.semibold))
                        .padding(.horizontal, 6)
                        .padding(.vertical, 2)
                        .background(badgeColor.opacity(0.14))
                        .foregroundStyle(badgeColor)
                        .clipShape(Capsule())

                    if record.needsReview {
                        Text("待確認")
                            .font(.caption2.bold())
                            .padding(.horizontal, 6)
                            .padding(.vertical, 2)
                            .background(Color.orange)
                            .foregroundStyle(.white)
                            .clipShape(Capsule())
                    }
                }

                let subtitle = [record.merchant, record.note]
                    .map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }
                    .filter { !$0.isEmpty }
                    .joined(separator: "・")

                if !subtitle.isEmpty {
                    Text(subtitle)
                        .font(.caption)
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
                }

                HStack(spacing: 6) {
                    Text(record.date.formatted(date: .numeric, time: .shortened))
                    if record.source != .manual {
                        Label(record.source.displayName, systemImage: record.source.badgeIcon)
                    }
                }
                .font(.caption2)
                .foregroundStyle(.tertiary)
            }

            Spacer()

            Text(CurrencyFormatter.format(record.signedImpact, showSign: true))
                .font(.subheadline.weight(.bold).monospacedDigit())
                .foregroundStyle(amountColor)
        }
        .contentShape(Rectangle())
    }
}
