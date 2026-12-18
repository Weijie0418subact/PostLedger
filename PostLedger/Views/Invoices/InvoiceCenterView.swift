import SwiftData
import SwiftUI
import UniformTypeIdentifiers

struct InvoiceCenterView: View {
    @Environment(\.modelContext) private var modelContext
    @Environment(ThemeManager.self) private var themeManager

    @Query(sort: \InvoiceRecord.date, order: .reverse)
    private var invoices: [InvoiceRecord]

    @Query(sort: \CategoryItem.sortOrder)
    private var categories: [CategoryItem]

    @Query(sort: \WalletAccount.createdAt)
    private var wallets: [WalletAccount]

    @Query
    private var transactions: [TransactionRecord]

    @AppStorage("postledger.mobileCarrierBarcode")
    private var carrierBarcode: String = "/AB12345"

    @AppStorage("postledger.einvoice.apiEndpoint")
    private var apiEndpoint: String = ""

    @AppStorage("postledger.developerModeEnabled")
    private var developerModeEnabled: Bool = false

    @AppStorage("postledger.einvoice.apiSyncEnabled")
    private var apiSyncEnabled: Bool = false

    @State private var selectedStatus: InvoiceStatus = .pending
    @State private var showBarcodeEditor = false
    @State private var carrierDraft = ""
    @State private var showQRScanner = false
    @State private var showCSVImporter = false
    @State private var showManualInvoiceSheet = false
    @State private var importingInvoiceTarget: InvoiceImportDraft?
    @State private var ignoringInvoiceTarget: InvoiceRecord?
    @State private var statusBanner: String?

    private var activeBanks: [WalletAccount] {
        wallets
            .filter { $0.walletType == .bank && $0.showsOnDashboard }
            .sorted { ($0.orderIndex, $0.createdAt) < ($1.orderIndex, $1.createdAt) }
    }

    private var activeCashWallets: [WalletAccount] {
        wallets
            .filter { $0.walletType == .cash && $0.showsOnDashboard }
            .sorted { ($0.orderIndex, $0.createdAt) < ($1.orderIndex, $1.createdAt) }
    }

    private var activeWallets: [WalletAccount] {
        activeBanks + activeCashWallets
    }

    private var filteredInvoices: [InvoiceRecord] {
        invoices.filter { $0.status == selectedStatus }
    }

    var body: some View {
        NavigationStack {
            List {
                Section {
                    carrierBarcodeCard
                }

                Section {
                    importActionButtons
                } header: {
                    Text("匯入與同步載具發票")
                } footer: {
                    Text("若與家人出遊使用您的載具結帳但由家人付款，可點「非本人付款（排除）」或直接滑動刪除，避免帳面產生金錢誤差。")
                }

                Section {
                    Picker("發票狀態", selection: $selectedStatus) {
                        ForEach(InvoiceStatus.allCases) { status in
                            let count = invoices.filter { $0.status == status }.count
                            Text("\(status.displayName) (\(count))").tag(status)
                        }
                    }
                    .pickerStyle(.segmented)
                    .listRowBackground(Color.clear)
                    .listRowInsets(EdgeInsets())
                }

                Section {
                    if filteredInvoices.isEmpty {
                        ContentUnavailableView(
                            "目前沒有「\(selectedStatus.displayName)」發票",
                            systemImage: "doc.text.magnifyingglass",
                            description: Text("可使用上方掃描 QR Code、匯入 CSV 或手動新增發票。")
                        )
                    } else {
                        ForEach(filteredInvoices) { invoice in
                            invoiceRow(invoice)
                                .swipeActions(edge: .trailing, allowsFullSwipe: true) {
                                    Button(role: .destructive) {
                                        deleteInvoice(invoice)
                                    } label: {
                                        Label("刪除", systemImage: "trash")
                                    }
                                    .tint(.red)
                                }
                        }
                    }
                }
            }
            .navigationTitle("載具發票")
            .alert("編輯財政部手機條碼", isPresented: $showBarcodeEditor) {
                TextField("例如 /AB12345", text: $carrierDraft)
                    .textInputAutocapitalization(.characters)
                Button("取消", role: .cancel) {}
                Button("儲存") {
                    let normalized = carrierDraft.trimmingCharacters(in: .whitespacesAndNewlines).uppercased()
                    if Code39Encoder.isValidMobileCarrier(normalized) {
                        carrierBarcode = normalized
                    } else {
                        presentStatusBanner("條碼格式錯誤：須為 / 開頭共 8 碼（例如 /AB12345）。")
                    }
                }
            } message: {
                Text("輸入您的財政部手機條碼（格式：/ 後接 7 碼英數字或 . + -）。")
            }
            .alert("提示", isPresented: Binding(
                get: { statusBanner != nil },
                set: { if !$0 { statusBanner = nil } }
            )) {
                Button("確定", role: .cancel) { statusBanner = nil }
            } message: {
                Text(statusBanner ?? "")
            }
            .sheet(isPresented: $showQRScanner) {
                InvoiceQRScannerView { scannedString in
                    handleScannedQR(scannedString, delayed: true)
                }
            }
            .sheet(isPresented: $showManualInvoiceSheet) {
                ManualInvoiceSheet { parsed in
                    let inserted = insertParsedInvoices([parsed])
                    let msg = inserted > 0 ? "已新增發票 \(parsed.invoiceNumber)。" : "此發票號碼已存在。"
                    presentStatusBanner(msg, delayed: true)
                }
            }
            .sheet(item: $importingInvoiceTarget) { draft in
                InvoiceToWalletSheet(
                    invoice: draft.invoice,
                    initialWalletAccountID: draft.walletAccount?.id,
                    availableWallets: activeWallets,
                    categories: categories.filter { !$0.isIncome && !$0.archived }
                ) { wallet, category, resolvedCategoryName in
                    confirmImportInvoice(
                        draft.invoice,
                        into: wallet,
                        category: category,
                        resolvedCategoryName: resolvedCategoryName
                    )
                }
            }
            .confirmationDialog(
                "排除此張發票",
                isPresented: Binding(
                    get: { ignoringInvoiceTarget != nil },
                    set: { if !$0 { ignoringInvoiceTarget = nil } }
                ),
                titleVisibility: .visible
            ) {
                if let target = ignoringInvoiceTarget {
                    Button("家人付款／非本人消費") {
                        markIgnored(target, reason: "家人付款（不計入個人錢包）")
                    }
                    Button("幫朋友代刷／代掃載具") {
                        markIgnored(target, reason: "代掃載具（不計入個人錢包）")
                    }
                    Button("公司報帳") {
                        markIgnored(target, reason: "公司報帳")
                    }
                    Button("直接永久刪除（可再次匯入）", role: .destructive) {
                        deleteInvoice(target)
                    }
                    .tint(.red)
                }
                Button("取消", role: .cancel) { ignoringInvoiceTarget = nil }
            } message: {
                Text("排除後不會計入銀行或現金餘額，也不會再重複匯入。")
            }
            .fileImporter(
                isPresented: $showCSVImporter,
                allowedContentTypes: [.commaSeparatedText, .plainText],
                allowsMultipleSelection: false
            ) { result in
                handleCSVImportResult(result)
            }
        }
    }

    private var carrierBarcodeCard: some View {
        VStack(spacing: 12) {
            HStack {
                Label("財政部手機條碼", systemImage: "barcode")
                    .font(.headline)
                Spacer()
                Button("編輯") {
                    carrierDraft = carrierBarcode
                    showBarcodeEditor = true
                }
                .font(.subheadline)
                .tint(themeManager.buttonColor)
            }

            Code39BarcodeView(code: carrierBarcode)
                .frame(height: 76)

            Text(carrierBarcode)
                .font(.system(.title3, design: .monospaced).bold())
                .tracking(2)
        }
        .padding(.vertical, 6)
    }

    private var importActionButtons: some View {
        VStack(spacing: 10) {
            HStack(spacing: 10) {
                Button {
                    showQRScanner = true
                } label: {
                    HStack(spacing: 6) {
                        Image(systemName: "qrcode.viewfinder")
                        Text("掃描 QR")
                    }
                    .foregroundStyle(.white)
                    .lineLimit(1)
                    .minimumScaleFactor(0.8)
                    .frame(maxWidth: .infinity)
                }
                .buttonStyle(.borderedProminent)
                .tint(themeManager.buttonColor)

                Button {
                    showCSVImporter = true
                } label: {
                    HStack(spacing: 6) {
                        Image(systemName: "doc.badge.plus")
                        Text("匯入 CSV")
                    }
                    .lineLimit(1)
                    .minimumScaleFactor(0.8)
                    .frame(maxWidth: .infinity)
                }
                .buttonStyle(.bordered)
                .tint(themeManager.buttonColor)
            }

            HStack(spacing: 10) {
                Button {
                    showManualInvoiceSheet = true
                } label: {
                    HStack(spacing: 6) {
                        Image(systemName: "square.and.pencil")
                        Text("手動新增發票")
                    }
                    .lineLimit(1)
                    .minimumScaleFactor(0.8)
                    .frame(maxWidth: .infinity)
                }
                .buttonStyle(.bordered)
                .tint(themeManager.buttonColor)

                if apiSyncEnabled {
                    Button {
                        Task { await syncFromAPI() }
                    } label: {
                        HStack(spacing: 6) {
                            Image(systemName: "arrow.triangle.2.circlepath")
                            Text("API 同步載具")
                        }
                        .lineLimit(1)
                        .minimumScaleFactor(0.8)
                        .frame(maxWidth: .infinity)
                    }
                    .buttonStyle(.bordered)
                    .tint(themeManager.buttonColor)
                } else if developerModeEnabled {
                    Button {
                        loadSampleInvoices()
                    } label: {
                        HStack(spacing: 6) {
                            Image(systemName: "flask.fill")
                            Text("載入範例發票")
                        }
                        .lineLimit(1)
                        .minimumScaleFactor(0.8)
                        .frame(maxWidth: .infinity)
                    }
                    .buttonStyle(.bordered)
                    .tint(themeManager.buttonColor)
                }
            }

            if apiSyncEnabled && developerModeEnabled {
                Button {
                    loadSampleInvoices()
                } label: {
                    HStack(spacing: 6) {
                        Image(systemName: "flask.fill")
                        Text("載入範例發票（開發者測試）")
                    }
                    .lineLimit(1)
                    .minimumScaleFactor(0.8)
                    .frame(maxWidth: .infinity)
                }
                .buttonStyle(.bordered)
                .tint(themeManager.buttonColor)
            }
        }
        .padding(.vertical, 4)
    }

    private func invoiceRow(_ invoice: InvoiceRecord) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(alignment: .top) {
                VStack(alignment: .leading, spacing: 3) {
                    Text(invoice.sellerName)
                        .font(.subheadline.weight(.semibold))
                    Text("\(invoice.invoiceNumber) ・ \(invoice.date.formatted(date: .numeric, time: .omitted))")
                        .font(.caption.monospaced())
                        .foregroundStyle(.secondary)
                    if !invoice.itemsSummary.isEmpty {
                        Text(invoice.itemsSummary)
                            .font(.caption)
                            .foregroundStyle(.secondary)
                            .lineLimit(2)
                    }
                }
                Spacer()
                Text(CurrencyFormatter.format(invoice.amount))
                    .font(.headline.monospacedDigit())
            }

            if invoice.status == .pending {
                HStack(spacing: 8) {
                    if !activeBanks.isEmpty {
                        Button {
                            let targetBank = activeBanks.first(where: { $0.receivesPostShortcut }) ?? activeBanks.first
                            importingInvoiceTarget = InvoiceImportDraft(invoice: invoice, walletAccount: targetBank)
                        } label: {
                            Text("入銀行")
                                .font(.caption.weight(.semibold))
                        }
                        .buttonStyle(.borderedProminent)
                        .tint(themeManager.bankCardColor)
                    }

                    if !activeCashWallets.isEmpty {
                        Button {
                            importingInvoiceTarget = InvoiceImportDraft(invoice: invoice, walletAccount: activeCashWallets.first)
                        } label: {
                            Text("入現金")
                                .font(.caption.weight(.semibold))
                        }
                        .buttonStyle(.borderedProminent)
                        .tint(themeManager.cashCardColor)
                    } else if activeBanks.isEmpty {
                        Button {
                            let fallbackWallet = WalletBalanceService.resolveOrCreateTargetWallet(for: .cash, in: modelContext)
                            importingInvoiceTarget = InvoiceImportDraft(invoice: invoice, walletAccount: fallbackWallet)
                        } label: {
                            Text("發票入帳")
                                .font(.caption.weight(.semibold))
                        }
                        .buttonStyle(.borderedProminent)
                        .tint(themeManager.cashCardColor)
                    }

                    Spacer()

                    Button {
                        ignoringInvoiceTarget = invoice
                    } label: {
                        Text("排除發票")
                            .font(.caption)
                    }
                    .buttonStyle(.bordered)

                    Button(role: .destructive) {
                        deleteInvoice(invoice)
                    } label: {
                        Image(systemName: "trash")
                            .font(.caption)
                            .foregroundStyle(.red)
                    }
                    .buttonStyle(.bordered)
                    .tint(.red)
                }
            } else if invoice.status == .imported {
                HStack {
                    let targetName = invoice.importedWalletName ?? invoice.importedWallet?.displayName ?? "錢包"
                    Label("已入帳至\(targetName)", systemImage: "checkmark.circle.fill")
                        .font(.caption)
                        .foregroundStyle(.green)
                    Spacer()
                    Button(role: .destructive) {
                        deleteInvoice(invoice)
                    } label: {
                        Label("刪除發票與記帳", systemImage: "trash")
                            .font(.caption)
                            .foregroundStyle(.red)
                    }
                    .buttonStyle(.bordered)
                    .tint(.red)
                }
            } else {
                HStack {
                    Label(invoice.ignoreReason.isEmpty ? "已排除" : invoice.ignoreReason, systemImage: "eye.slash")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                    Spacer()
                    Button("移回待確認") {
                        invoice.status = .pending
                        invoice.ignoreReason = ""
                        try? modelContext.save()
                    }
                    .font(.caption)
                    .buttonStyle(.bordered)
                    .tint(themeManager.buttonColor)
                }
            }
        }
        .padding(.vertical, 4)
    }

    private func presentStatusBanner(_ message: String, delayed: Bool = false) {
        if delayed {
            Task { @MainActor in
                try? await Task.sleep(for: .milliseconds(280))
                statusBanner = message
            }
        } else {
            statusBanner = message
        }
    }

    private func handleScannedQR(_ payload: String, delayed: Bool = false) {
        if let parsed = EInvoiceParser.parseQRCode(payload) {
            let count = insertParsedInvoices([parsed])
            let msg = count > 0
                ? "已掃描匯入發票 \(parsed.invoiceNumber)（\(CurrencyFormatter.format(parsed.amount))）。"
                : "發票 \(parsed.invoiceNumber) 已存在清單中。"
            presentStatusBanner(msg, delayed: delayed)
        } else {
            presentStatusBanner("無法解析 QR Code，請掃描電子發票證明聯左側主 QR Code。", delayed: delayed)
        }
    }

    private func handleCSVImportResult(_ result: Result<[URL], Error>) {
        switch result {
        case .success(let urls):
            guard let url = urls.first else { return }
            let access = url.startAccessingSecurityScopedResource()
            defer { if access { url.stopAccessingSecurityScopedResource() } }
            guard let rawData = try? Data(contentsOf: url),
                  let content = EInvoiceParser.decodeCSVData(rawData) else {
                presentStatusBanner("讀取 CSV 檔案失敗，請確認檔案為 UTF-8 或 Big5 編碼。", delayed: true)
                return
            }
            let parsed = EInvoiceParser.parseCSV(content)
            let inserted = insertParsedInvoices(parsed)
            let msg = parsed.isEmpty
                ? "CSV 中找不到符合格式的發票資料。"
                : "成功從 CSV 匯入 \(inserted) 筆新發票（共解析 \(parsed.count) 筆）。"
            presentStatusBanner(msg, delayed: true)
        case .failure(let error):
            presentStatusBanner("匯入失敗：\(error.localizedDescription)", delayed: true)
        }
    }

    private func loadSampleInvoices() {
        let samples = [
            ParsedInvoice(invoiceNumber: "XY88421035", date: .now, sellerName: "台灣中油直營站", amount: 145, itemsSummary: "95無鉛汽油"),
            ParsedInvoice(invoiceNumber: "XY88421099", date: .now.addingTimeInterval(-3600 * 3), sellerName: "全家便利商店", amount: 95, itemsSummary: "大冰拿鐵、飯糰"),
            ParsedInvoice(invoiceNumber: "XY88421120", date: .now.addingTimeInterval(-3600 * 6), sellerName: "饗食天堂（家人聚餐）", amount: 2680, itemsSummary: "聚餐帳單（可測試排除或刪除）")
        ]
        let count = insertParsedInvoices(samples)
        statusBanner = count > 0 ? "已載入 \(count) 張測試發票至待確認清單。" : "範例發票已存在清單中。"
    }

    private func syncFromAPI() async {
        do {
            let verifyCode = KeychainHelper.load(forKey: "einvoice.verifyCode") ?? ""
            let fetched = try await EInvoiceAPIService.fetchInvoices(
                endpointURLString: apiEndpoint,
                cardNumber: carrierBarcode,
                verifyCode: verifyCode
            )
            let count = insertParsedInvoices(fetched)
            statusBanner = "同步完成，新增 \(count) 筆載具發票。"
        } catch {
            statusBanner = error.localizedDescription
        }
    }

    @discardableResult
    private func insertParsedInvoices(_ list: [ParsedInvoice]) -> Int {
        let existingNumbers = Set(invoices.map(\.invoiceNumber))
        var added = 0
        for item in list where !existingNumbers.contains(item.invoiceNumber) {
            modelContext.insert(InvoiceRecord(
                invoiceNumber: item.invoiceNumber,
                date: item.date,
                sellerName: item.sellerName,
                amount: item.amount,
                itemsSummary: item.itemsSummary,
                status: .pending
            ))
            added += 1
        }
        if added > 0 {
            try? modelContext.save()
        }
        return added
    }

    private func confirmImportInvoice(
        _ invoice: InvoiceRecord,
        into wallet: WalletAccount,
        category: CategoryItem,
        resolvedCategoryName: String
    ) {
        let tx = TransactionRecord(
            walletType: wallet.walletType,
            kind: .expense,
            amount: invoice.amount,
            date: invoice.date,
            categoryName: resolvedCategoryName,
            categoryIcon: category.icon,
            isTransport: category.isTransport,
            note: invoice.itemsSummary.isEmpty ? "發票 \(invoice.invoiceNumber)" : "\(invoice.itemsSummary)（\(invoice.invoiceNumber)）",
            merchant: invoice.sellerName,
            source: .invoice,
            linkedInvoiceNumber: invoice.invoiceNumber,
            walletAccountID: wallet.id,
            walletNameSnapshot: wallet.name
        )
        modelContext.insert(tx)
        invoice.status = .imported
        invoice.importedWallet = wallet.walletType
        invoice.importedWalletAccountID = wallet.id
        invoice.importedWalletName = wallet.name
        invoice.linkedTransactionID = tx.id
        try? modelContext.save()
    }

    private func markIgnored(_ invoice: InvoiceRecord, reason: String) {
        removeLinkedTransaction(for: invoice)
        invoice.status = .ignored
        invoice.ignoreReason = reason
        invoice.importedWallet = nil
        invoice.importedWalletAccountID = nil
        invoice.importedWalletName = nil
        invoice.linkedTransactionID = nil
        try? modelContext.save()
    }

    private func deleteInvoice(_ invoice: InvoiceRecord) {
        removeLinkedTransaction(for: invoice)
        modelContext.delete(invoice)
        try? modelContext.save()
    }

    private func removeLinkedTransaction(for invoice: InvoiceRecord) {
        if let txID = invoice.linkedTransactionID,
           let tx = transactions.first(where: { $0.id == txID }) {
            modelContext.delete(tx)
        } else if let tx = transactions.first(where: { $0.linkedInvoiceNumber == invoice.invoiceNumber }) {
            modelContext.delete(tx)
        }
    }
}

private struct InvoiceImportDraft: Identifiable {
    var id: UUID { invoice.id }
    let invoice: InvoiceRecord
    let walletAccount: WalletAccount?
}

private struct InvoiceToWalletSheet: View {
    @Environment(\.dismiss) private var dismiss
    @Environment(ThemeManager.self) private var themeManager

    let invoice: InvoiceRecord
    let availableWallets: [WalletAccount]
    let categories: [CategoryItem]
    let onConfirm: (WalletAccount, CategoryItem, String) -> Void

    @State private var selectedWalletID: UUID?
    @State private var selectedCategoryID: UUID?
    @State private var customOtherCategoryName: String = ""

    init(
        invoice: InvoiceRecord,
        initialWalletAccountID: UUID?,
        availableWallets: [WalletAccount],
        categories: [CategoryItem],
        onConfirm: @escaping (WalletAccount, CategoryItem, String) -> Void
    ) {
        self.invoice = invoice
        self.availableWallets = availableWallets
        self.categories = categories
        self.onConfirm = onConfirm

        _selectedWalletID = State(initialValue: initialWalletAccountID ?? availableWallets.first?.id)

        let text = "\(invoice.sellerName) \(invoice.itemsSummary)"
        let suggested = PostNotificationParser.inferCategory(from: text, kind: .expense).name
        let matched = categories.first(where: { $0.name == suggested }) ?? categories.first
        _selectedCategoryID = State(initialValue: matched?.id)
    }

    var body: some View {
        NavigationStack {
            Form {
                Section("發票摘要") {
                    LabeledContent("商店", value: invoice.sellerName)
                    LabeledContent("發票號碼", value: invoice.invoiceNumber)
                    LabeledContent("金額", value: CurrencyFormatter.format(invoice.amount))
                    if !invoice.itemsSummary.isEmpty {
                        LabeledContent("品項", value: invoice.itemsSummary)
                    }
                }

                Section("選擇扣款錢包與分類") {
                    Picker("錢包", selection: $selectedWalletID) {
                        ForEach(availableWallets) { wallet in
                            Label(wallet.name, systemImage: wallet.walletType.iconName)
                                .tag(UUID?.some(wallet.id))
                        }
                    }

                    Picker("收支分類", selection: $selectedCategoryID) {
                        ForEach(categories) { category in
                            Label(category.name, systemImage: category.icon)
                                .tag(UUID?.some(category.id))
                        }
                    }

                    if let currentCat = categories.first(where: { $0.id == selectedCategoryID }),
                       WalletBalanceService.isOtherCategoryName(currentCat.name) {
                        TextField("自訂支出分類名稱（留空維持「其他項目」）", text: $customOtherCategoryName)
                            .submitLabel(.done)
                    }
                }
            }
            .navigationTitle("發票入帳")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("取消") { dismiss() }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("完成") {
                        if let wallet = availableWallets.first(where: { $0.id == selectedWalletID }) ?? availableWallets.first,
                           let cat = categories.first(where: { $0.id == selectedCategoryID }) ?? categories.first {
                            let resolvedName = WalletBalanceService.resolveCategoryName(
                                selectedCategoryName: cat.name,
                                customOtherInput: customOtherCategoryName
                            )
                            onConfirm(wallet, cat, resolvedName)
                        }
                        dismiss()
                    }
                    .tint(themeManager.buttonColor)
                }
            }
        }
    }
}

private struct ManualInvoiceSheet: View {
    @Environment(\.dismiss) private var dismiss
    @Environment(ThemeManager.self) private var themeManager

    let onAdd: (ParsedInvoice) -> Void

    @State private var invoiceNumber = ""
    @State private var sellerName = ""
    @State private var amountText = ""
    @State private var date = Date.now
    @State private var itemsSummary = ""

    var body: some View {
        NavigationStack {
            Form {
                Section("發票資訊") {
                    TextField("發票號碼（例如 AB12345678）", text: $invoiceNumber)
                        .textInputAutocapitalization(.characters)
                    TextField("商店名稱", text: $sellerName)
                    TextField("消費金額（元）", text: $amountText)
                        .keyboardType(.decimalPad)
                    DatePicker("消費日期", selection: $date, displayedComponents: [.date])
                    TextField("品項備註（選填）", text: $itemsSummary)
                }
            }
            .navigationTitle("手動新增發票")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("取消") { dismiss() }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("新增") {
                        let normalizedNo = invoiceNumber.trimmingCharacters(in: .whitespacesAndNewlines).uppercased()
                        guard let amount = CurrencyFormatter.parsePositiveAmount(amountText) else { return }
                        onAdd(ParsedInvoice(
                            invoiceNumber: normalizedNo,
                            date: date,
                            sellerName: sellerName.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty ? "載具商店" : sellerName.trimmingCharacters(in: .whitespacesAndNewlines),
                            amount: amount,
                            itemsSummary: itemsSummary.trimmingCharacters(in: .whitespacesAndNewlines)
                        ))
                        dismiss()
                    }
                    .tint(themeManager.buttonColor)
                    .disabled(!EInvoiceParser.isValidInvoiceNumber(invoiceNumber.trimmingCharacters(in: .whitespacesAndNewlines).uppercased()) || CurrencyFormatter.parsePositiveAmount(amountText) == nil)
                }
            }
        }
    }
}
