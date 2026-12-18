import PhotosUI
import SwiftData
import SwiftUI
import UIKit

// MARK: - Bank Account Manager (Requirement 1)

struct BankAccountManagerView: View {
    @Environment(\.modelContext) private var modelContext
    @Environment(ThemeManager.self) private var themeManager

    @Query(sort: \WalletAccount.createdAt)
    private var wallets: [WalletAccount]

    @Query
    private var transactions: [TransactionRecord]

    @State private var showAddSheet = false
    @State private var editingBank: WalletAccount?
    @State private var deletingBank: WalletAccount?
    @State private var permanentDeleteHiddenBank: WalletAccount?

    private var activeBanks: [WalletAccount] {
        wallets
            .filter { $0.walletType == .bank && $0.showsOnDashboard }
            .sorted { ($0.orderIndex, $0.createdAt) < ($1.orderIndex, $1.createdAt) }
    }

    private var hiddenBanks: [WalletAccount] {
        wallets
            .filter { $0.walletType == .bank && !$0.showsOnDashboard }
            .sorted { ($0.orderIndex, $0.createdAt) < ($1.orderIndex, $1.createdAt) }
    }

    var body: some View {
        List {
            if activeBanks.isEmpty && hiddenBanks.isEmpty {
                Section {
                    ContentUnavailableView(
                        "目前尚未新增銀行帳戶",
                        systemImage: "building.columns",
                        description: Text("點擊右上角「＋」新增郵局或常用銀行帳戶後，才會顯示在總覽主畫面。")
                    )
                }
            } else if !activeBanks.isEmpty {
                Section("顯示於總覽的銀行帳戶") {
                    ForEach(activeBanks) { bank in
                        let balance = WalletBalanceService.balance(
                            for: bank,
                            transactions: transactions,
                            allWallets: wallets
                        )
                        Button {
                            editingBank = bank
                        } label: {
                            HStack {
                                Image(systemName: "building.columns.fill")
                                    .foregroundStyle(themeManager.bankCardColor)
                                    .frame(width: 28)
                                VStack(alignment: .leading, spacing: 3) {
                                    HStack(spacing: 6) {
                                        Text(bank.name)
                                            .font(.subheadline.weight(.semibold))
                                        if bank.receivesPostShortcut {
                                            Text("捷徑預設")
                                                .font(.caption2.bold())
                                                .padding(.horizontal, 6)
                                                .padding(.vertical, 2)
                                                .background(themeManager.bankCardColor.opacity(0.15))
                                                .foregroundStyle(themeManager.bankCardColor)
                                                .clipShape(Capsule())
                                        }
                                    }
                                    Text("目前餘額：\(CurrencyFormatter.format(balance))")
                                        .font(.caption)
                                        .foregroundStyle(.secondary)
                                }
                                Spacer()
                                Image(systemName: "chevron.right")
                                    .font(.caption)
                                    .foregroundStyle(.tertiary)
                            }
                        }
                        .buttonStyle(.plain)
                        .swipeActions(edge: .trailing, allowsFullSwipe: false) {
                            Button(role: .destructive) {
                                deletingBank = bank
                            } label: {
                                Label("移除", systemImage: "trash")
                            }
                            .tint(.red)
                        }
                    }
                }
            }

            if !hiddenBanks.isEmpty {
                Section {
                    ForEach(hiddenBanks) { bank in
                        let balance = WalletBalanceService.balance(
                            for: bank,
                            transactions: transactions,
                            allWallets: wallets
                        )
                        HStack(spacing: 10) {
                            Button {
                                editingBank = bank
                            } label: {
                                HStack {
                                    Image(systemName: "eye.slash.circle.fill")
                                        .foregroundStyle(.secondary)
                                        .frame(width: 28)
                                    VStack(alignment: .leading, spacing: 3) {
                                        Text(bank.name)
                                            .font(.subheadline.weight(.semibold))
                                            .foregroundStyle(.secondary)
                                        Text("帳面餘額：\(CurrencyFormatter.format(balance))")
                                            .font(.caption)
                                            .foregroundStyle(.tertiary)
                                    }
                                    Spacer()
                                }
                            }
                            .buttonStyle(.plain)

                            Button("恢復顯示") {
                                bank.isVisibleOnDashboard = true
                                if activeBanks.isEmpty {
                                    bank.isShortcutTarget = true
                                }
                                try? modelContext.save()
                            }
                            .font(.caption.weight(.semibold))
                            .buttonStyle(.bordered)
                            .tint(themeManager.buttonColor)
                        }
                        .swipeActions(edge: .trailing, allowsFullSwipe: false) {
                            Button(role: .destructive) {
                                permanentDeleteHiddenBank = bank
                            } label: {
                                Label("永久刪除", systemImage: "trash")
                            }
                            .tint(.red)
                        }
                    }
                } header: {
                    Text("已從總覽隱藏（保留歷史帳目，不計入總資產）")
                }
            }
            Section("捷徑自動收錄（郵局／中信／永豐）") {
                NavigationLink {
                    ShortcutGuideAndTesterView()
                } label: {
                    Label("銀行通知捷徑設定與測試", systemImage: "bolt.badge.checkmark.fill")
                }
            }
        }
        .navigationTitle("銀行帳戶管理")
        .toolbar {
            ToolbarItem(placement: .primaryAction) {
                Button {
                    showAddSheet = true
                } label: {
                    Image(systemName: "plus")
                }
                .tint(themeManager.buttonColor)
            }
        }
        .sheet(isPresented: $showAddSheet) {
            BankEditorSheet(
                existingBank: nil,
                otherBanks: wallets.filter { $0.walletType == .bank }
            )
        }
        .sheet(item: $editingBank) { bank in
            BankEditorSheet(
                existingBank: bank,
                otherBanks: wallets.filter { $0.walletType == .bank && $0.id != bank.id }
            )
        }
        .alert("移除銀行帳戶", isPresented: Binding(
            get: { deletingBank != nil },
            set: { if !$0 { deletingBank = nil } }
        )) {
            Button("取消", role: .cancel) { deletingBank = nil }
            Button("從總覽隱藏（保留歷史帳目，可隨時恢復）") {
                if let bank = deletingBank {
                    bank.isVisibleOnDashboard = false
                    bank.isShortcutTarget = false
                    try? modelContext.save()
                }
                deletingBank = nil
            }
            Button("永久刪除帳戶與其明細", role: .destructive) {
                if let bank = deletingBank {
                    WalletBalanceService.permanentlyDeleteWallet(
                        bank,
                        allWallets: wallets,
                        allTransactions: transactions,
                        in: modelContext
                    )
                }
                deletingBank = nil
            }
            .tint(.red)
        } message: {
            Text("您可以選擇隱藏「\(deletingBank?.name ?? "")」以保留歷史帳目（日後可於本頁下方隨時恢復顯示），或永久刪除該帳戶與關聯交易。")
        }
        .alert("永久刪除已隱藏銀行帳戶？", isPresented: Binding(
            get: { permanentDeleteHiddenBank != nil },
            set: { if !$0 { permanentDeleteHiddenBank = nil } }
        )) {
            Button("取消", role: .cancel) { permanentDeleteHiddenBank = nil }
            Button("永久刪除帳戶與明細", role: .destructive) {
                if let bank = permanentDeleteHiddenBank {
                    WalletBalanceService.permanentlyDeleteWallet(
                        bank,
                        allWallets: wallets,
                        allTransactions: transactions,
                        in: modelContext
                    )
                }
                permanentDeleteHiddenBank = nil
            }
        } message: {
            Text("將永久刪除「\(permanentDeleteHiddenBank?.name ?? "")」及其所有歷史交易紀錄，此操作無法復原。")
        }
    }
}

private struct BankEditorSheet: View {
    @Environment(\.dismiss) private var dismiss
    @Environment(\.modelContext) private var modelContext
    @Environment(ThemeManager.self) private var themeManager

    let existingBank: WalletAccount?
    let otherBanks: [WalletAccount]

    @State private var name: String
    @State private var initialBalanceText: String
    @State private var isShortcutTarget: Bool
    @State private var isVisibleOnDashboard: Bool

    private let suggestions = ["中華郵政", "中國信託", "永豐銀行", "國泰世華", "台新銀行", "玉山銀行", "台灣銀行"]

    init(existingBank: WalletAccount?, otherBanks: [WalletAccount]) {
        self.existingBank = existingBank
        self.otherBanks = otherBanks
        _name = State(initialValue: existingBank?.name ?? "")
        _initialBalanceText = State(initialValue: existingBank.map { CurrencyFormatter.editableString($0.initialBalance) } ?? "0")
        _isShortcutTarget = State(initialValue: existingBank?.receivesPostShortcut ?? otherBanks.filter(\.showsOnDashboard).isEmpty)
        _isVisibleOnDashboard = State(initialValue: existingBank?.showsOnDashboard ?? true)
    }

    var body: some View {
        NavigationStack {
            Form {
                Section("銀行名稱") {
                    TextField("例如：中華郵政、台新銀行", text: $name)
                    ScrollView(.horizontal, showsIndicators: false) {
                        HStack(spacing: 8) {
                            ForEach(suggestions, id: \.self) { item in
                                Button(item) {
                                    name = item
                                }
                                .font(.caption)
                                .buttonStyle(.bordered)
                                .tint(name == item ? themeManager.buttonColor : .secondary)
                            }
                        }
                        .padding(.vertical, 2)
                    }
                }

                Section("初始餘額與顯示設定") {
                    HStack {
                        Text("初始餘額 (NT$)")
                        TextField("0", text: $initialBalanceText)
                            .keyboardType(.numbersAndPunctuation)
                            .multilineTextAlignment(.trailing)
                    }

                    Toggle("顯示於總覽主畫面（計入總資產）", isOn: $isVisibleOnDashboard)
                        .tint(themeManager.buttonColor)

                    if isVisibleOnDashboard {
                        Toggle("設為捷徑預設匯入帳戶（未辨識銀行時使用）", isOn: $isShortcutTarget)
                            .tint(themeManager.buttonColor)
                    }
                }
            }
            .navigationTitle(existingBank == nil ? "新增銀行帳戶" : "編輯銀行帳戶")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("取消") { dismiss() }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("儲存") {
                        saveBank()
                    }
                    .tint(themeManager.buttonColor)
                    .disabled(name.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                }
            }
        }
    }

    private func saveBank() {
        let trimmed = name.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return }
        let initialBalance = CurrencyFormatter.parseAmount(initialBalanceText) ?? 0
        let effectiveShortcut = isVisibleOnDashboard && isShortcutTarget

        if effectiveShortcut {
            for other in otherBanks {
                other.isShortcutTarget = false
            }
        }

        if let existingBank {
            WalletBalanceService.renameWallet(existingBank, to: trimmed, in: modelContext)
            existingBank.initialBalance = initialBalance
            existingBank.isVisibleOnDashboard = isVisibleOnDashboard
            existingBank.isShortcutTarget = effectiveShortcut
        } else {
            let nextOrder = (otherBanks.map(\.orderIndex).max() ?? -1) + 1
            let created = WalletAccount(
                walletType: .bank,
                name: trimmed,
                initialBalance: initialBalance,
                isVisibleOnDashboard: isVisibleOnDashboard,
                isShortcutTarget: effectiveShortcut,
                sortOrder: nextOrder
            )
            modelContext.insert(created)
        }

        try? modelContext.save()
        dismiss()
    }
}

// MARK: - Cash Wallet Manager (v2.0.1 Multi-Cash Pouches: 鈔票袋 / 零錢袋)

struct CashWalletManagerView: View {
    @Environment(\.modelContext) private var modelContext
    @Environment(ThemeManager.self) private var themeManager

    @Query(sort: \WalletAccount.createdAt)
    private var wallets: [WalletAccount]

    @Query
    private var transactions: [TransactionRecord]

    @State private var showAddSheet = false
    @State private var editingCash: WalletAccount?
    @State private var deletingCash: WalletAccount?
    @State private var permanentDeleteHiddenCash: WalletAccount?

    private var activeCashWallets: [WalletAccount] {
        wallets
            .filter { $0.walletType == .cash && $0.showsOnDashboard }
            .sorted { ($0.orderIndex, $0.createdAt) < ($1.orderIndex, $1.createdAt) }
    }

    private var hiddenCashWallets: [WalletAccount] {
        wallets
            .filter { $0.walletType == .cash && !$0.showsOnDashboard }
            .sorted { ($0.orderIndex, $0.createdAt) < ($1.orderIndex, $1.createdAt) }
    }

    var body: some View {
        List {
            Section {
                ForEach(activeCashWallets) { cash in
                    let balance = WalletBalanceService.balance(
                        for: cash,
                        transactions: transactions,
                        allWallets: wallets
                    )
                    Button {
                        editingCash = cash
                    } label: {
                        HStack {
                            Image(systemName: "banknote.fill")
                                .foregroundStyle(themeManager.cashCardColor)
                                .frame(width: 28)
                            VStack(alignment: .leading, spacing: 3) {
                                Text(cash.name)
                                    .font(.subheadline.weight(.semibold))
                                Text("目前餘額：\(CurrencyFormatter.format(balance))")
                                    .font(.caption)
                                    .foregroundStyle(.secondary)
                            }
                            Spacer()
                            Image(systemName: "chevron.right")
                                .font(.caption)
                                .foregroundStyle(.tertiary)
                        }
                    }
                    .buttonStyle(.plain)
                    .swipeActions(edge: .trailing, allowsFullSwipe: false) {
                        if activeCashWallets.count > 1 {
                            Button(role: .destructive) {
                                deletingCash = cash
                            } label: {
                                Label("移除", systemImage: "trash")
                            }
                            .tint(.red)
                        }
                    }
                }
            } header: {
                Text("顯示於總覽的現金袋（左右滑動快速切換）")
            } footer: {
                Text("可自由新增多個現金袋（例如「鈔票袋」、「零錢袋」、「備用金」），原有「現金」帳戶與歷史紀錄會完整保留且自動相容。")
            }

            if !hiddenCashWallets.isEmpty {
                Section {
                    ForEach(hiddenCashWallets) { cash in
                        let balance = WalletBalanceService.balance(
                            for: cash,
                            transactions: transactions,
                            allWallets: wallets
                        )
                        HStack(spacing: 10) {
                            Button {
                                editingCash = cash
                            } label: {
                                HStack {
                                    Image(systemName: "eye.slash.circle.fill")
                                        .foregroundStyle(.secondary)
                                        .frame(width: 28)
                                    VStack(alignment: .leading, spacing: 3) {
                                        Text(cash.name)
                                            .font(.subheadline.weight(.semibold))
                                            .foregroundStyle(.secondary)
                                        Text("帳面餘額：\(CurrencyFormatter.format(balance))")
                                            .font(.caption)
                                            .foregroundStyle(.tertiary)
                                    }
                                    Spacer()
                                }
                            }
                            .buttonStyle(.plain)

                            Button("恢復顯示") {
                                cash.isVisibleOnDashboard = true
                                try? modelContext.save()
                            }
                            .font(.caption.weight(.semibold))
                            .buttonStyle(.bordered)
                            .tint(themeManager.buttonColor)
                        }
                        .swipeActions(edge: .trailing, allowsFullSwipe: false) {
                            if (activeCashWallets.count + hiddenCashWallets.count) > 1 {
                                Button(role: .destructive) {
                                    permanentDeleteHiddenCash = cash
                                } label: {
                                    Label("永久刪除", systemImage: "trash")
                                }
                                .tint(.red)
                            }
                        }
                    }
                } header: {
                    Text("已從總覽隱藏（保留歷史帳目，不計入總資產）")
                }
            }
        }
        .navigationTitle("現金袋管理")
        .toolbar {
            ToolbarItem(placement: .primaryAction) {
                Button {
                    showAddSheet = true
                } label: {
                    Image(systemName: "plus")
                }
                .tint(themeManager.buttonColor)
            }
        }
        .sheet(isPresented: $showAddSheet) {
            CashWalletEditorSheet(
                existingCash: nil,
                allCashWallets: wallets.filter { $0.walletType == .cash }
            )
        }
        .sheet(item: $editingCash) { cash in
            CashWalletEditorSheet(
                existingCash: cash,
                allCashWallets: wallets.filter { $0.walletType == .cash }
            )
        }
        .alert("移除現金袋", isPresented: Binding(
            get: { deletingCash != nil },
            set: { if !$0 { deletingCash = nil } }
        )) {
            Button("取消", role: .cancel) { deletingCash = nil }
            Button("從總覽隱藏（保留歷史帳目，可隨時恢復）") {
                if let cash = deletingCash {
                    cash.isVisibleOnDashboard = false
                    try? modelContext.save()
                }
                deletingCash = nil
            }
            Button("永久刪除現金袋與其明細", role: .destructive) {
                if let cash = deletingCash {
                    WalletBalanceService.permanentlyDeleteWallet(
                        cash,
                        allWallets: wallets,
                        allTransactions: transactions,
                        in: modelContext
                    )
                }
                deletingCash = nil
            }
            .tint(.red)
        } message: {
            Text("您可以選擇隱藏「\(deletingCash?.name ?? "")」以保留歷史帳目（日後可於本頁下方隨時恢復顯示），或永久刪除該現金袋與關聯紀錄。")
        }
        .alert("永久刪除已隱藏現金袋？", isPresented: Binding(
            get: { permanentDeleteHiddenCash != nil },
            set: { if !$0 { permanentDeleteHiddenCash = nil } }
        )) {
            Button("取消", role: .cancel) { permanentDeleteHiddenCash = nil }
            Button("永久刪除現金袋與明細", role: .destructive) {
                if let cash = permanentDeleteHiddenCash {
                    WalletBalanceService.permanentlyDeleteWallet(
                        cash,
                        allWallets: wallets,
                        allTransactions: transactions,
                        in: modelContext
                    )
                }
                permanentDeleteHiddenCash = nil
            }
        } message: {
            Text("將永久刪除「\(permanentDeleteHiddenCash?.name ?? "")」及其所有歷史交易紀錄，此操作無法復原。")
        }
    }
}

private struct CashWalletEditorSheet: View {
    @Environment(\.dismiss) private var dismiss
    @Environment(\.modelContext) private var modelContext
    @Environment(ThemeManager.self) private var themeManager

    let existingCash: WalletAccount?
    let allCashWallets: [WalletAccount]

    @State private var name: String
    @State private var initialBalanceText: String
    @State private var isVisibleOnDashboard: Bool

    private let suggestions = ["現金", "鈔票袋", "零錢袋", "備用金", "旅遊現金", "零用錢"]

    private var canHideFromDashboard: Bool {
        guard let existingCash else { return true }
        let otherVisibleCount = allCashWallets.filter { $0.id != existingCash.id && $0.showsOnDashboard }.count
        return otherVisibleCount >= 1
    }

    init(existingCash: WalletAccount?, allCashWallets: [WalletAccount]) {
        self.existingCash = existingCash
        self.allCashWallets = allCashWallets
        _name = State(initialValue: existingCash?.name ?? "")
        _initialBalanceText = State(initialValue: existingCash.map { CurrencyFormatter.editableString($0.initialBalance) } ?? "0")
        _isVisibleOnDashboard = State(initialValue: existingCash?.showsOnDashboard ?? true)
    }

    var body: some View {
        NavigationStack {
            Form {
                Section("現金袋名稱") {
                    TextField("例如：鈔票袋、零錢袋、備用金", text: $name)
                    ScrollView(.horizontal, showsIndicators: false) {
                        HStack(spacing: 8) {
                            ForEach(suggestions, id: \.self) { item in
                                Button(item) {
                                    name = item
                                }
                                .font(.caption)
                                .buttonStyle(.bordered)
                                .tint(name == item ? themeManager.buttonColor : .secondary)
                            }
                        }
                        .padding(.vertical, 2)
                    }
                }

                Section("初始餘額與顯示設定") {
                    HStack {
                        Text("初始餘額 (NT$)")
                        TextField("0", text: $initialBalanceText)
                            .keyboardType(.numbersAndPunctuation)
                            .multilineTextAlignment(.trailing)
                    }

                    if canHideFromDashboard {
                        Toggle("顯示於總覽主畫面（計入總資產）", isOn: $isVisibleOnDashboard)
                            .tint(themeManager.buttonColor)
                    }
                }
            }
            .navigationTitle(existingCash == nil ? "新增現金袋" : "編輯現金袋")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("取消") { dismiss() }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("儲存") {
                        saveCashWallet()
                    }
                    .tint(themeManager.buttonColor)
                    .disabled(name.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                }
            }
        }
    }

    private func saveCashWallet() {
        let trimmed = name.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return }
        let initialBalance = CurrencyFormatter.parseAmount(initialBalanceText) ?? 0
        let effectiveVisible = canHideFromDashboard ? isVisibleOnDashboard : true

        if let existingCash {
            WalletBalanceService.renameWallet(existingCash, to: trimmed, in: modelContext)
            existingCash.initialBalance = initialBalance
            existingCash.isVisibleOnDashboard = effectiveVisible
        } else {
            let nextOrder = (allCashWallets.map(\.orderIndex).max() ?? -1) + 1
            let created = WalletAccount(
                walletType: .cash,
                name: trimmed,
                initialBalance: initialBalance,
                isVisibleOnDashboard: effectiveVisible,
                sortOrder: nextOrder
            )
            modelContext.insert(created)
        }
        try? modelContext.save()
        dismiss()
    }
}

// MARK: - Subscription Auto-Import Manager (v2.0.1)

struct SubscriptionManagerView: View {
    @Environment(\.modelContext) private var modelContext
    @Environment(ThemeManager.self) private var themeManager

    @Query(sort: \SubscriptionRule.billingDay)
    private var subscriptions: [SubscriptionRule]

    @State private var showAddSheet = false
    @State private var editingRule: SubscriptionRule?

    private var monthlyActiveTotal: Double {
        subscriptions.filter(\.isEnabled).reduce(0.0) { $0 + $1.amount }
    }

    var body: some View {
        List {
            if subscriptions.isEmpty {
                Section {
                    ContentUnavailableView(
                        "尚未設定訂閱項目",
                        systemImage: "repeat.circle",
                        description: Text("點擊右上角「＋」新增每月固定扣款（例如：每月 16 日 Disney+ NT$ 260），銀行捷徑偵測到同日同金額扣款時將自動帶入並提醒確認。")
                    )
                }
            } else {
                Section {
                    HStack {
                        Label("啟用中每月訂閱合計", systemImage: "repeat.circle.fill")
                            .font(.subheadline.weight(.semibold))
                            .foregroundStyle(themeManager.primaryColor)
                        Spacer()
                        Text(CurrencyFormatter.format(monthlyActiveTotal))
                            .font(.headline.bold().monospacedDigit())
                    }
                }

                Section {
                    ForEach(subscriptions) { rule in
                        HStack(spacing: 12) {
                            Button {
                                editingRule = rule
                            } label: {
                                HStack(spacing: 10) {
                                    Image(systemName: "tv.fill")
                                        .foregroundStyle(rule.isEnabled ? themeManager.primaryColor : .secondary)
                                        .frame(width: 28)

                                    VStack(alignment: .leading, spacing: 3) {
                                        HStack(spacing: 6) {
                                            Text(rule.name)
                                                .font(.subheadline.weight(.semibold))
                                                .foregroundStyle(rule.isEnabled ? .primary : .secondary)
                                            Text("每月 \(rule.billingDay) 日")
                                                .font(.caption2.weight(.semibold))
                                                .padding(.horizontal, 6)
                                                .padding(.vertical, 2)
                                                .background(themeManager.primaryColor.opacity(0.12))
                                                .foregroundStyle(themeManager.primaryColor)
                                                .clipShape(Capsule())
                                        }
                                        Text("\(CurrencyFormatter.format(rule.amount)) ・ \(rule.categoryName)")
                                            .font(.caption)
                                            .foregroundStyle(.secondary)
                                    }
                                    Spacer()
                                }
                            }
                            .buttonStyle(.plain)

                            Toggle("", isOn: Binding(
                                get: { rule.isEnabled },
                                set: { newVal in
                                    rule.isEnabled = newVal
                                    try? modelContext.save()
                                }
                            ))
                            .labelsHidden()
                            .tint(themeManager.buttonColor)
                        }
                        .swipeActions(edge: .trailing, allowsFullSwipe: true) {
                            Button(role: .destructive) {
                                modelContext.delete(rule)
                                try? modelContext.save()
                            } label: {
                                Label("刪除", systemImage: "trash")
                            }
                            .tint(.red)
                        }
                    }
                } header: {
                    Text("訂閱清單（訂閱內容 - 訂閱費用 - 訂閱日期）")
                } footer: {
                    Text("當銀行捷徑在該日偵測到相同金額之扣款時，會自動帶入「[訂閱內容] 訂閱費」並標記為待確認，方便您核對。")
                }
            }
        }
        .navigationTitle("訂閱費自動帶入")
        .toolbar {
            ToolbarItem(placement: .primaryAction) {
                Button {
                    showAddSheet = true
                } label: {
                    Image(systemName: "plus")
                }
                .tint(themeManager.buttonColor)
            }
        }
        .sheet(isPresented: $showAddSheet) {
            SubscriptionEditorSheet(existingRule: nil)
        }
        .sheet(item: $editingRule) { rule in
            SubscriptionEditorSheet(existingRule: rule)
        }
    }
}

private struct SubscriptionEditorSheet: View {
    @Environment(\.dismiss) private var dismiss
    @Environment(\.modelContext) private var modelContext
    @Environment(ThemeManager.self) private var themeManager

    @Query(sort: \CategoryItem.sortOrder)
    private var categories: [CategoryItem]

    let existingRule: SubscriptionRule?

    @State private var name: String
    @State private var amountText: String
    @State private var billingDay: Int
    @State private var categoryName: String
    @State private var note: String
    @State private var isEnabled: Bool

    private let suggestions = ["Disney+", "Netflix", "Spotify", "YouTube Premium", "iCloud+", "Apple Music", "ChatGPT"]

    private var expenseCategories: [CategoryItem] {
        categories.filter { !$0.isIncome && !$0.archived }
    }

    init(existingRule: SubscriptionRule?) {
        self.existingRule = existingRule
        _name = State(initialValue: existingRule?.name ?? "")
        _amountText = State(initialValue: existingRule.map { CurrencyFormatter.editableString($0.amount) } ?? "")
        _billingDay = State(initialValue: existingRule?.billingDay ?? Calendar.current.component(.day, from: .now))
        _categoryName = State(initialValue: existingRule?.categoryName ?? "娛樂／訂閱")
        _note = State(initialValue: existingRule?.note ?? "")
        _isEnabled = State(initialValue: existingRule?.isEnabled ?? true)
    }

    private var parsedAmount: Double? {
        CurrencyFormatter.parsePositiveAmount(amountText)
    }

    var body: some View {
        NavigationStack {
            Form {
                Section("訂閱內容") {
                    TextField("例如：Disney+、Netflix、iCloud+", text: $name)
                    ScrollView(.horizontal, showsIndicators: false) {
                        HStack(spacing: 8) {
                            ForEach(suggestions, id: \.self) { item in
                                Button(item) {
                                    name = item
                                }
                                .font(.caption)
                                .buttonStyle(.bordered)
                                .tint(name == item ? themeManager.buttonColor : .secondary)
                            }
                        }
                        .padding(.vertical, 2)
                    }
                }

                Section("訂閱費用與扣款日期") {
                    HStack {
                        Text("訂閱費用 (NT$)")
                        TextField("例如 260", text: $amountText)
                            .keyboardType(.decimalPad)
                            .multilineTextAlignment(.trailing)
                            .fontWeight(.semibold)
                    }

                    Picker("訂閱日期（每月）", selection: $billingDay) {
                        ForEach(1...31, id: \.self) { day in
                            Text("每月 \(day) 號").tag(day)
                        }
                    }
                    .pickerStyle(.menu)
                    .tint(themeManager.buttonColor)
                }

                Section("歸類與狀態") {
                    Picker("自動帶入收支分類", selection: $categoryName) {
                        ForEach(expenseCategories) { cat in
                            Label(cat.name, systemImage: cat.icon).tag(cat.name)
                        }
                    }
                    .pickerStyle(.menu)
                    .tint(themeManager.buttonColor)

                    Toggle("啟用自動比對帶入", isOn: $isEnabled)
                        .tint(themeManager.buttonColor)

                    TextField("備註（選填）", text: $note)
                }

                Section {
                    Text("範例：設定「Disney+」NT$ 260、每月 16 號，當銀行捷徑在 12/16 偵測到扣款 NT$ 260 時，將自動帶入為「Disney+ 訂閱費」並標記待確認。")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }

                if let existingRule {
                    Section {
                        Button(role: .destructive) {
                            modelContext.delete(existingRule)
                            try? modelContext.save()
                            dismiss()
                        } label: {
                            Label("刪除此訂閱規則", systemImage: "trash")
                                .foregroundStyle(.red)
                                .frame(maxWidth: .infinity, alignment: .center)
                        }
                        .tint(.red)
                    }
                }
            }
            .navigationTitle(existingRule == nil ? "新增訂閱費" : "編輯訂閱費")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("取消") { dismiss() }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("儲存") {
                        saveRule()
                    }
                    .tint(themeManager.buttonColor)
                    .disabled(name.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty || parsedAmount == nil)
                }
            }
        }
    }

    private func saveRule() {
        let trimmed = name.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty, let amount = parsedAmount else { return }

        if let existingRule {
            existingRule.name = trimmed
            existingRule.amount = amount
            existingRule.billingDay = billingDay
            existingRule.categoryName = categoryName
            existingRule.note = note.trimmingCharacters(in: .whitespacesAndNewlines)
            existingRule.isEnabled = isEnabled
        } else {
            let created = SubscriptionRule(
                name: trimmed,
                amount: amount,
                billingDay: billingDay,
                categoryName: categoryName,
                note: note.trimmingCharacters(in: .whitespacesAndNewlines),
                isEnabled: isEnabled
            )
            modelContext.insert(created)
        }
        try? modelContext.save()
        dismiss()
    }
}

// MARK: - Transit Card (悠遊卡 / 電子票證) Manager (Requirement 3)

struct TransitCardManagerView: View {
    @Environment(\.modelContext) private var modelContext
    @Environment(ThemeManager.self) private var themeManager

    @Query(sort: \TransitCard.sortOrder)
    private var transitCards: [TransitCard]

    @State private var showAddSheet = false
    @State private var editingCard: TransitCard?

    var body: some View {
        List {
            if transitCards.isEmpty {
                Section {
                    ContentUnavailableView(
                        "尚未新增電子票證",
                        systemImage: "creditcard.and.123",
                        description: Text("點擊右上角「＋」新增悠遊卡、一卡通等票證，新增後會顯示在總覽的現金欄位下方。")
                    )
                }
            } else {
                Section("已新增的電子票證（支援多張與自訂卡面）") {
                    ForEach(transitCards) { card in
                        Button {
                            editingCard = card
                        } label: {
                            HStack(spacing: 12) {
                                TransitCardArtworkView(
                                    customImageData: card.customCardImageData,
                                    presetStyle: card.presetStyle
                                )
                                    .frame(width: 72, height: 45)
                                    .clipShape(RoundedRectangle(cornerRadius: 7))

                                VStack(alignment: .leading, spacing: 3) {
                                    Text(card.displayTitle)
                                        .font(.subheadline.weight(.semibold))
                                    if !card.secondaryNote.isEmpty {
                                        Text(card.secondaryNote)
                                            .font(.caption2)
                                            .foregroundStyle(.secondary)
                                    }
                                    Text("餘額：\(CurrencyFormatter.format(card.balance))")
                                        .font(.caption.weight(.medium))
                                        .foregroundStyle(.secondary)
                                }

                                Spacer()
                                Image(systemName: "chevron.right")
                                    .font(.caption)
                                    .foregroundStyle(.tertiary)
                            }
                        }
                        .buttonStyle(.plain)
                        .swipeActions(edge: .trailing, allowsFullSwipe: true) {
                            Button(role: .destructive) {
                                modelContext.delete(card)
                                try? modelContext.save()
                            } label: {
                                Label("刪除", systemImage: "trash")
                            }
                            .tint(.red)
                        }
                    }
                }
            }
        }
        .navigationTitle("電子票證管理")
        .toolbar {
            ToolbarItem(placement: .primaryAction) {
                Button {
                    showAddSheet = true
                } label: {
                    Image(systemName: "plus")
                }
                .tint(themeManager.buttonColor)
            }
        }
        .sheet(isPresented: $showAddSheet) {
            TransitCardEditorSheet(existingCard: nil, nextSortOrder: (transitCards.map(\.sortOrder).max() ?? -1) + 1)
        }
        .sheet(item: $editingCard) { card in
            TransitCardEditorSheet(existingCard: card, nextSortOrder: card.sortOrder)
        }
    }
}

struct TransitCardEditorSheet: View {
    @Environment(\.dismiss) private var dismiss
    @Environment(\.modelContext) private var modelContext
    @Environment(ThemeManager.self) private var themeManager

    let existingCard: TransitCard?
    let nextSortOrder: Int

    @State private var name: String
    @State private var cardNickname: String
    @State private var balanceText: String
    @State private var cardNote: String
    @State private var customImageData: Data?
    @State private var selectedPresetStyle: TransitCardPresetStyle
    @State private var selectedPhotoItem: PhotosPickerItem?

    private let suggestions = ["悠遊卡", "一卡通", "愛金卡 icash", "TPASS 通勤月票"]

    private var previewDisplayTitle: String {
        let base = name.trimmingCharacters(in: .whitespacesAndNewlines)
        let nick = cardNickname.trimmingCharacters(in: .whitespacesAndNewlines)
        let note = cardNote.trimmingCharacters(in: .whitespacesAndNewlines)
        if !nick.isEmpty {
            return base.isEmpty ? nick : "\(base)-\(nick)"
        }
        if !note.isEmpty {
            return base.isEmpty ? note : "\(base)-\(note)"
        }
        return base.isEmpty ? "電子票證預覽" : base
    }

    init(existingCard: TransitCard?, nextSortOrder: Int) {
        self.existingCard = existingCard
        self.nextSortOrder = nextSortOrder
        _name = State(initialValue: existingCard?.name ?? "")
        _cardNickname = State(initialValue: existingCard?.cardNickname ?? "")
        _balanceText = State(initialValue: existingCard.map { CurrencyFormatter.editableString($0.balance) } ?? "0")
        _cardNote = State(initialValue: existingCard?.cardNote ?? "")
        _customImageData = State(initialValue: existingCard?.customCardImageData)
        _selectedPresetStyle = State(initialValue: existingCard?.presetStyle ?? .random())
    }

    var body: some View {
        let pickerColor = themeManager.buttonColor

        NavigationStack {
            Form {
                Section("卡面預覽") {
                    ZStack(alignment: .bottomLeading) {
                        TransitCardArtworkView(
                            customImageData: customImageData,
                            presetStyle: selectedPresetStyle
                        )
                            .frame(maxWidth: .infinity)
                            .frame(height: 150)
                            .clipped()

                        LinearGradient(
                            colors: [.clear, .black.opacity(0.65)],
                            startPoint: .center,
                            endPoint: .bottom
                        )

                        VStack(alignment: .leading, spacing: 2) {
                            Text(previewDisplayTitle)
                                .font(.headline)
                                .foregroundStyle(.white)
                            Text(CurrencyFormatter.format(CurrencyFormatter.parseAmount(balanceText) ?? 0))
                                .font(.title3.bold())
                                .foregroundStyle(.white)
                        }
                        .padding(12)
                    }
                    .clipShape(RoundedRectangle(cornerRadius: 14))
                    .listRowInsets(EdgeInsets(top: 8, leading: 12, bottom: 8, trailing: 12))

                    Picker("預設封面風格", selection: $selectedPresetStyle) {
                        ForEach(TransitCardPresetStyle.allCases) { style in
                            Text(style.menuLabel).tag(style)
                        }
                    }
                    .pickerStyle(.menu)
                    .tint(pickerColor)
                    .onChange(of: selectedPresetStyle) { _, _ in
                        if customImageData != nil {
                            customImageData = nil
                            selectedPhotoItem = nil
                        }
                    }

                    Button {
                        let others = TransitCardPresetStyle.allCases.filter { $0 != selectedPresetStyle }
                        selectedPresetStyle = others.randomElement() ?? .random()
                        customImageData = nil
                        selectedPhotoItem = nil
                    } label: {
                        Label("隨機換一款預設風格", systemImage: "dice.fill")
                    }
                    .tint(pickerColor)

                    PhotosPicker(selection: $selectedPhotoItem, matching: .images) {
                        Label("從相簿選擇自訂卡面圖片", systemImage: "photo.on.rectangle.angled")
                            .foregroundStyle(pickerColor)
                    }

                    if customImageData != nil {
                        Button(role: .destructive) {
                            customImageData = nil
                            selectedPhotoItem = nil
                        } label: {
                            Label("移除自訂卡面（恢復預設圖示）", systemImage: "arrow.uturn.backward")
                                .foregroundStyle(.red)
                        }
                        .tint(.red)
                    }
                }

                Section {
                    TextField("票證類型（例如：悠遊卡、一卡通）", text: $name)
                    ScrollView(.horizontal, showsIndicators: false) {
                        HStack(spacing: 8) {
                            ForEach(suggestions, id: \.self) { item in
                                Button(item) {
                                    name = item
                                }
                                .font(.caption)
                                .buttonStyle(.bordered)
                                .tint(name == item ? themeManager.buttonColor : .secondary)
                            }
                        }
                        .padding(.vertical, 2)
                    }

                    TextField("卡片名稱（例如：TPASS、可莉、學生證）", text: $cardNickname)

                    HStack {
                        Text("目前餘額 (NT$)")
                        TextField("0", text: $balanceText)
                            .keyboardType(.numbersAndPunctuation)
                            .multilineTextAlignment(.trailing)
                    }

                    TextField("備註／卡號後碼（選填）", text: $cardNote)
                } header: {
                    Text("卡片資訊")
                } footer: {
                    Text("主頁與總覽將以「票證類型-卡片名稱」格式顯示（例如：悠遊卡-TPASS）。")
                }

                if let existingCard {
                    Section {
                        Button(role: .destructive) {
                            modelContext.delete(existingCard)
                            try? modelContext.save()
                            dismiss()
                        } label: {
                            Label("刪除此張電子票證", systemImage: "trash")
                                .foregroundStyle(.red)
                                .frame(maxWidth: .infinity, alignment: .center)
                        }
                        .tint(.red)
                    }
                }
            }
            .navigationTitle(existingCard == nil ? "新增電子票證" : "編輯電子票證")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("取消") { dismiss() }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("儲存") {
                        saveCard()
                    }
                    .tint(themeManager.buttonColor)
                    .disabled(name.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                }
            }
            .onChange(of: selectedPhotoItem) { _, newItem in
                guard let newItem else { return }
                Task {
                    if let rawData = try? await newItem.loadTransferable(type: Data.self) {
                        customImageData = compressCardImage(rawData)
                    }
                }
            }
        }
    }

    private func compressCardImage(_ data: Data) -> Data {
        guard let image = UIImage(data: data) else { return data }
        let maxDimension: CGFloat = 1024
        let scale = min(1.0, maxDimension / max(image.size.width, image.size.height))
        let targetSize = CGSize(width: image.size.width * scale, height: image.size.height * scale)
        let renderer = UIGraphicsImageRenderer(size: targetSize)
        let resized = renderer.image { _ in
            image.draw(in: CGRect(origin: .zero, size: targetSize))
        }
        return resized.jpegData(compressionQuality: 0.85) ?? data
    }

    private func saveCard() {
        let trimmed = name.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return }
        let trimmedNick = cardNickname.trimmingCharacters(in: .whitespacesAndNewlines)
        let balance = CurrencyFormatter.parseAmount(balanceText) ?? 0

        if let existingCard {
            existingCard.name = trimmed
            existingCard.cardNickname = trimmedNick.isEmpty ? nil : trimmedNick
            existingCard.balance = balance
            existingCard.cardNote = cardNote.trimmingCharacters(in: .whitespacesAndNewlines)
            existingCard.customCardImageData = customImageData
            existingCard.presetStyle = selectedPresetStyle
            existingCard.updatedAt = .now
        } else {
            let card = TransitCard(
                name: trimmed,
                balance: balance,
                cardNote: cardNote.trimmingCharacters(in: .whitespacesAndNewlines),
                cardNickname: trimmedNick.isEmpty ? nil : trimmedNick,
                customCardImageData: customImageData,
                presetStyle: selectedPresetStyle,
                sortOrder: nextSortOrder
            )
            modelContext.insert(card)
        }
        try? modelContext.save()
        dismiss()
    }
}
