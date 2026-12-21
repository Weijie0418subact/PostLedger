import SwiftData
import SwiftUI

/// Add or edit any Bank/Cash transaction (including manually correcting auto-imported 行動郵局 records).
struct TransactionEditorView: View {
    @Environment(\.dismiss) private var dismiss
    @Environment(\.modelContext) private var modelContext
    @Environment(ThemeManager.self) private var themeManager

    @Query(sort: \CategoryItem.sortOrder)
    private var categories: [CategoryItem]

    @Query(sort: \WalletAccount.createdAt)
    private var wallets: [WalletAccount]

    let existingTransaction: TransactionRecord?
    private let initialWalletType: WalletType
    private let initialAccountID: UUID?

    @State private var selectedWalletAccountID: UUID?
    @State private var fallbackWalletType: WalletType
    @State private var kind: TransactionKind
    @State private var amountText: String
    @State private var date: Date
    @State private var selectedCategoryName: String
    @State private var merchant: String
    @State private var note: String
    @State private var markReviewed: Bool
    @State private var includeInIncomeExpense: Bool
    @State private var userManuallyPickedCategory: Bool
    @State private var customOtherCategoryName: String = ""
    @FocusState private var isCustomOtherFieldFocused: Bool

    private var isOtherCategorySelected: Bool {
        WalletBalanceService.isOtherCategoryName(selectedCategoryName)
    }

    init(initialWallet: WalletType = .cash, existingTransaction: TransactionRecord? = nil) {
        self.existingTransaction = existingTransaction
        if let tx = existingTransaction {
            self.initialWalletType = tx.walletType
            self.initialAccountID = tx.walletAccountID
            _selectedWalletAccountID = State(initialValue: tx.walletAccountID)
            _fallbackWalletType = State(initialValue: tx.walletType)
            _kind = State(initialValue: tx.kind)
            _amountText = State(
                initialValue: CurrencyFormatter.editableString(
                    (tx.kind == .reconciliation || tx.kind == .transfer) ? tx.amount : abs(tx.amount)
                )
            )
            _date = State(initialValue: tx.date)
            _selectedCategoryName = State(initialValue: tx.categoryName)
            _merchant = State(initialValue: tx.merchant)
            _note = State(initialValue: tx.note)
            _markReviewed = State(initialValue: !tx.needsReview)
            _includeInIncomeExpense = State(initialValue: !tx.isExcludedFromIncomeExpense)
            _userManuallyPickedCategory = State(initialValue: true)
        } else {
            let now = Date.now
            self.initialWalletType = initialWallet
            self.initialAccountID = nil
            _selectedWalletAccountID = State(initialValue: nil)
            _fallbackWalletType = State(initialValue: initialWallet)
            _kind = State(initialValue: .expense)
            _amountText = State(initialValue: "")
            _date = State(initialValue: now)
            _selectedCategoryName = State(initialValue: WalletBalanceService.suggestedMealCategory(for: now))
            _merchant = State(initialValue: "")
            _note = State(initialValue: "")
            _markReviewed = State(initialValue: true)
            _includeInIncomeExpense = State(initialValue: true)
            _userManuallyPickedCategory = State(initialValue: false)
        }
    }

    init(initialWalletAccount: WalletAccount) {
        let now = Date.now
        self.existingTransaction = nil
        self.initialWalletType = initialWalletAccount.walletType
        self.initialAccountID = initialWalletAccount.id
        _selectedWalletAccountID = State(initialValue: initialWalletAccount.id)
        _fallbackWalletType = State(initialValue: initialWalletAccount.walletType)
        _kind = State(initialValue: .expense)
        _amountText = State(initialValue: "")
        _date = State(initialValue: now)
        _selectedCategoryName = State(initialValue: WalletBalanceService.suggestedMealCategory(for: now))
        _merchant = State(initialValue: "")
        _note = State(initialValue: "")
        _markReviewed = State(initialValue: true)
        _includeInIncomeExpense = State(initialValue: true)
        _userManuallyPickedCategory = State(initialValue: false)
    }

    private var activeWallets: [WalletAccount] {
        let banks = wallets
            .filter { $0.walletType == .bank && $0.showsOnDashboard }
            .sorted { ($0.orderIndex, $0.createdAt) < ($1.orderIndex, $1.createdAt) }
        let cash = wallets
            .filter { $0.walletType == .cash && $0.showsOnDashboard }
            .sorted { ($0.orderIndex, $0.createdAt) < ($1.orderIndex, $1.createdAt) }
        return banks + cash
    }

    private var selectableWallets: [WalletAccount] {
        var list = activeWallets
        if let currentID = selectedWalletAccountID ?? initialAccountID,
           !list.contains(where: { $0.id == currentID }),
           let hiddenMatch = wallets.first(where: { $0.id == currentID }) {
            list.append(hiddenMatch)
        }
        return list
    }

    private var selectedWalletAccount: WalletAccount? {
        if let id = selectedWalletAccountID {
            return wallets.first(where: { $0.id == id })
        }
        return selectableWallets.first(where: { $0.walletType == fallbackWalletType }) ?? selectableWallets.first
    }

    private var availableCategories: [CategoryItem] {
        let wantIncome = (kind == .income)
        return categories.filter { category in
            guard category.isIncome == wantIncome else { return false }
            // Hide archived legacy "車票" unless editing an existing record that already uses it.
            if category.archived && existingTransaction?.categoryName != category.name {
                return false
            }
            return true
        }
    }

    private var parsedAmount: Double? {
        CurrencyFormatter.parseAmount(amountText)
    }

    var body: some View {
        NavigationStack {
            Form {
                if existingTransaction?.needsReview == true || !(existingTransaction?.rawNotificationText ?? "").isEmpty {
                    Section("銀行原始通知內容") {
                        if let raw = existingTransaction?.rawNotificationText, !raw.isEmpty {
                            Text(raw)
                                .font(.caption)
                                .foregroundStyle(.secondary)
                        }
                        Toggle("已核對無誤（清除待確認標記）", isOn: $markReviewed)
                            .tint(themeManager.buttonColor)
                    }
                }

                Section("錢包與收支類型") {
                    if existingTransaction?.isExcludedFromIncomeExpense == true || !includeInIncomeExpense {
                        Toggle("加入統計支出收入", isOn: $includeInIncomeExpense)
                            .tint(themeManager.buttonColor)
                    }

                    if includeInIncomeExpense {
                        if !selectableWallets.isEmpty {
                            Picker("錢包帳戶", selection: $selectedWalletAccountID) {
                                ForEach(selectableWallets) { wallet in
                                    let displayTitle = wallet.showsOnDashboard ? wallet.name : "\(wallet.name)（已隱藏）"
                                    Label(displayTitle, systemImage: wallet.walletType.iconName)
                                        .tag(UUID?.some(wallet.id))
                                }
                            }
                        } else {
                            Picker("錢包", selection: $fallbackWalletType) {
                                ForEach(WalletType.allCases) { wallet in
                                    Text(wallet.displayName).tag(wallet)
                                }
                            }
                            .pickerStyle(.segmented)
                        }
                    }

                    if existingTransaction?.kind == .reconciliation {
                        HStack {
                            Text("類型")
                            Spacer()
                            Text("餘額校正（可調整差額）")
                                .foregroundStyle(.secondary)
                        }
                    } else {
                        Picker("類型", selection: $kind) {
                            Text("支出").tag(TransactionKind.expense)
                            Text("收入").tag(TransactionKind.income)
                        }
                        .pickerStyle(.segmented)
                    }
                }

                Section("金額與日期") {
                    HStack {
                        Text(kind == .reconciliation ? "校正差額 (NT$)" : "金額 (NT$)")
                        TextField("0", text: $amountText)
                            .keyboardType(kind == .reconciliation ? .numbersAndPunctuation : .decimalPad)
                            .multilineTextAlignment(.trailing)
                            .font(.title3.bold())
                    }
                    DatePicker("日期時間", selection: $date)
                    if existingTransaction?.needsReview == true && !Calendar.current.isDateInToday(date) {
                        Label(
                            "此筆交易日期為 \(date.formatted(date: .numeric, time: .shortened))，確認後可於「明細」對應月份查看。",
                            systemImage: "calendar.badge.exclamationmark"
                        )
                        .font(.caption)
                        .foregroundStyle(.orange)
                    }
                }

                if kind != .reconciliation {
                    Section("收支分類") {
                        LazyVGrid(columns: [GridItem(.adaptive(minimum: 84), spacing: 10)], spacing: 10) {
                            ForEach(availableCategories) { category in
                                let isSelected = (selectedCategoryName == category.name)
                                Button {
                                    withAnimation(.snappy(duration: 0.2)) {
                                        selectedCategoryName = category.name
                                        userManuallyPickedCategory = true
                                    }
                                    if WalletBalanceService.isOtherCategoryName(category.name) {
                                        isCustomOtherFieldFocused = true
                                    } else {
                                        isCustomOtherFieldFocused = false
                                    }
                                } label: {
                                    VStack(spacing: 5) {
                                        Image(systemName: category.icon)
                                            .font(.title3)
                                        Text(category.name)
                                            .font(.caption2)
                                            .lineLimit(1)
                                            .minimumScaleFactor(0.75)
                                    }
                                    .frame(maxWidth: .infinity)
                                    .padding(.vertical, 8)
                                    .background(isSelected ? themeManager.buttonColor.opacity(0.18) : Color(.tertiarySystemGroupedBackground))
                                    .foregroundStyle(isSelected ? themeManager.buttonColor : .primary)
                                    .overlay(
                                        RoundedRectangle(cornerRadius: 10)
                                            .stroke(isSelected ? themeManager.buttonColor : .clear, lineWidth: 1.5)
                                    )
                                    .clipShape(RoundedRectangle(cornerRadius: 10))
                                }
                                .buttonStyle(.plain)
                            }
                        }
                        .padding(.vertical, 4)

                        if isOtherCategorySelected {
                            VStack(alignment: .leading, spacing: 6) {
                                HStack(spacing: 8) {
                                    Image(systemName: "pencil.line")
                                        .foregroundStyle(themeManager.buttonColor)
                                    TextField(
                                        kind == .income
                                            ? "輸入自訂收入分類名稱（選填）"
                                            : "輸入自訂支出分類名稱（選填）",
                                        text: $customOtherCategoryName
                                    )
                                    .focused($isCustomOtherFieldFocused)
                                    .submitLabel(.done)

                                    if !customOtherCategoryName.isEmpty {
                                        Button {
                                            customOtherCategoryName = ""
                                        } label: {
                                            Image(systemName: "xmark.circle.fill")
                                                .foregroundStyle(.secondary)
                                        }
                                        .buttonStyle(.plain)
                                    }
                                }
                                .padding(.horizontal, 12)
                                .padding(.vertical, 10)
                                .background(themeManager.buttonColor.opacity(0.08))
                                .overlay(
                                    RoundedRectangle(cornerRadius: 10, style: .continuous)
                                        .stroke(themeManager.buttonColor.opacity(0.45), lineWidth: 1)
                                )
                                .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))

                                Text("若未輸入直接按「完成」，項目名稱將維持「其他項目」。")
                                    .font(.caption2)
                                    .foregroundStyle(.secondary)
                            }
                            .padding(.top, 2)
                            .transition(.opacity.combined(with: .move(edge: .top)))
                        }
                    }
                }

                Section("詳細資訊") {
                    TextField("商家／來源（選填）", text: $merchant)
                    TextField("備註說明（選填）", text: $note)
                }

                if let existingTransaction {
                    Section {
                        Button(role: .destructive) {
                            WalletBalanceService.deleteTransaction(existingTransaction, in: modelContext)
                            dismiss()
                        } label: {
                            Label("刪除此筆紀錄", systemImage: "trash")
                                .foregroundStyle(.red)
                                .frame(maxWidth: .infinity, alignment: .center)
                        }
                        .tint(.red)
                    }
                }
            }
            .navigationTitle(existingTransaction == nil ? "新增記帳" : "編輯紀錄")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("取消") { dismiss() }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("完成") {
                        saveRecord()
                    }
                    .tint(themeManager.buttonColor)
                    .disabled(!canSave)
                }
            }
            .onAppear {
                if selectedWalletAccountID == nil {
                    if let initialAccountID {
                        selectedWalletAccountID = initialAccountID
                    } else {
                        selectedWalletAccountID = activeWallets.first(where: { $0.walletType == initialWalletType })?.id
                            ?? activeWallets.first?.id
                    }
                }
                if let tx = existingTransaction, tx.kind != .reconciliation {
                    let otherCatName = availableCategories
                        .first(where: { WalletBalanceService.isOtherCategoryName($0.name) })?.name ?? "其他項目"
                    if WalletBalanceService.isOtherCategoryName(tx.categoryName) {
                        selectedCategoryName = otherCatName
                        customOtherCategoryName = ""
                    } else if !availableCategories.contains(where: { $0.name == tx.categoryName }) {
                        selectedCategoryName = otherCatName
                        customOtherCategoryName = tx.categoryName
                    }
                }
            }
            .onChange(of: kind) { _, newKind in
                guard newKind != .reconciliation else { return }
                let list = availableCategories
                if !list.contains(where: { $0.name == selectedCategoryName }), let first = list.first {
                    selectedCategoryName = first.name
                }
            }
            .onChange(of: date) { _, newDate in
                guard existingTransaction == nil, kind == .expense, !userManuallyPickedCategory else { return }
                let suggested = WalletBalanceService.suggestedMealCategory(for: newDate)
                if availableCategories.contains(where: { $0.name == suggested }) {
                    selectedCategoryName = suggested
                }
            }
        }
    }

    private var canSave: Bool {
        guard let val = parsedAmount else { return false }
        if kind == .reconciliation { return abs(val) >= 0.01 }
        return val > 0
    }

    private func saveRecord() {
        guard let amount = parsedAmount else { return }
        let resolvedWallet = selectedWalletAccount
        let walletType = resolvedWallet?.walletType ?? fallbackWalletType

        let wantIncome = (kind == .income)
        let finalCategoryName = (kind == .reconciliation)
            ? "餘額校正"
            : WalletBalanceService.resolveCategoryName(
                selectedCategoryName: selectedCategoryName,
                customOtherInput: customOtherCategoryName
            )
        let matched = categories.first(where: { $0.name == finalCategoryName && $0.isIncome == wantIncome })
            ?? categories.first(where: { $0.name == selectedCategoryName && $0.isIncome == wantIncome })
            ?? categories.first(where: { $0.name == finalCategoryName })
            ?? categories.first(where: { $0.name == selectedCategoryName })
        let icon = kind == .reconciliation ? "slider.horizontal.3" : (matched?.icon ?? "tag.fill")
        let isTransport = kind == .expense && (matched?.isTransport ?? WalletBalanceService.isTransportCategoryName(finalCategoryName))

        if let tx = existingTransaction {
            tx.walletType = walletType
            tx.walletAccountID = includeInIncomeExpense ? resolvedWallet?.id : nil
            tx.walletNameSnapshot = includeInIncomeExpense ? (resolvedWallet?.name ?? walletType.shortName) : "僅計交通"
            tx.excludeFromIncomeExpense = !includeInIncomeExpense
            tx.kind = kind
            tx.amount = (kind == .reconciliation || kind == .transfer) ? amount : abs(amount)
            if kind == .reconciliation, let book = tx.bookBalanceSnapshot {
                tx.actualBalanceSnapshot = book + amount
            }
            tx.date = date
            tx.categoryName = finalCategoryName
            tx.categoryIcon = icon
            tx.isTransport = isTransport
            tx.merchant = merchant.trimmingCharacters(in: .whitespacesAndNewlines)
            tx.note = note.trimmingCharacters(in: .whitespacesAndNewlines)
            tx.needsReview = !markReviewed
        } else {
            let record = TransactionRecord(
                walletType: walletType,
                kind: kind,
                amount: abs(amount),
                date: date,
                categoryName: finalCategoryName,
                categoryIcon: icon,
                isTransport: isTransport,
                note: note.trimmingCharacters(in: .whitespacesAndNewlines),
                merchant: merchant.trimmingCharacters(in: .whitespacesAndNewlines),
                source: .manual,
                walletAccountID: includeInIncomeExpense ? resolvedWallet?.id : nil,
                walletNameSnapshot: includeInIncomeExpense ? (resolvedWallet?.name ?? walletType.shortName) : "僅計交通",
                excludeFromIncomeExpense: !includeInIncomeExpense
            )
            modelContext.insert(record)
        }

        try? modelContext.save()
        dismiss()
    }
}
