import SwiftData
import SwiftUI
import UniformTypeIdentifiers

private enum BackupPageSection: String, CaseIterable, Identifiable {
    case iCloud = "iCloud 備份"
    case exportImport = "資料匯出／匯入"

    var id: String { rawValue }
}

private enum ActiveFilePickerKind: Int, Equatable {
    case linkICloudFolder = 1
    case importBackupJSON = 2
}

private struct PendingArchivePreview: Identifiable {
    let id = UUID()
    let sourceLabel: String
    let archive: PostLedgerBackupArchive
}

/// Dedicated Settings page divided into:
/// 1. iCloud 備份 (iCloud Drive linked folder / ubiquity container, manual + daily auto-backup, cloud snapshot list & restore)
/// 2. 資料匯出／匯入 (Lossless JSON full backup export, Excel-compatible UTF-8 BOM CSV export, and previewed Merge / Overwrite import)
struct BackupAndRestoreView: View {
    @Environment(\.modelContext) private var modelContext
    @Environment(ThemeManager.self) private var themeManager

    @Query private var wallets: [WalletAccount]
    @Query private var transactions: [TransactionRecord]
    @Query private var invoices: [InvoiceRecord]
    @Query private var transitCards: [TransitCard]
    @Query private var categories: [CategoryItem]
    @Query private var subscriptions: [SubscriptionRule]

    @State private var backupService = BackupService.shared
    @State private var selectedSection: BackupPageSection = .iCloud
    @State private var cloudBackups: [ICloudBackupFileItem] = []
    @State private var isWorking = false

    // File Importers & Exporters
    @State private var pendingImporterKind: ActiveFilePickerKind = .importBackupJSON
    @State private var showFileImporter = false
    @State private var exportingJSONDocument: BackupJSONDocument?
    @State private var showJSONExporter = false
    @State private var exportingCSVDocument: LedgerCSVDocument?
    @State private var showCSVExporter = false

    // Restore Preview & Feedback
    @State private var pendingRestorePreview: PendingArchivePreview?
    @State private var feedbackTitle = "備份通知"
    @State private var feedbackMessage: String?

    var body: some View {
        VStack(spacing: 0) {
            Picker("備份模式", selection: $selectedSection) {
                ForEach(BackupPageSection.allCases) { tab in
                    Text(tab.rawValue).tag(tab)
                }
            }
            .pickerStyle(.segmented)
            .padding(.horizontal)
            .padding(.vertical, 10)
            .background(Color(.systemGroupedBackground))

            Form {
                switch selectedSection {
                case .iCloud:
                    iCloudBackupContent
                case .exportImport:
                    exportAndImportContent
                }
            }
        }
        .navigationTitle("備份與還原")
        .navigationBarTitleDisplayMode(.inline)
        .onAppear {
            backupService.refreshNativeContainerAvailability()
            reloadICloudBackupList(silent: true)
        }
        .fileImporter(
            isPresented: $showFileImporter,
            allowedContentTypes: pendingImporterKind == .linkICloudFolder ? [.folder] : [.json, .data],
            allowsMultipleSelection: false
        ) { result in
            handleFileImporterResult(result, kind: pendingImporterKind)
        }
        .fileExporter(
            isPresented: $showJSONExporter,
            document: exportingJSONDocument,
            contentType: .json,
            defaultFilename: BackupService.makeBackupFileName()
        ) { result in
            switch result {
            case .success:
                presentFeedback(title: "匯出成功", message: "完整備份檔（.json）已成功儲存。")
            case .failure(let error):
                presentFeedback(title: "匯出失敗", message: error.localizedDescription)
            }
        }
        .fileExporter(
            isPresented: $showCSVExporter,
            document: exportingCSVDocument,
            contentType: .commaSeparatedText,
            defaultFilename: BackupService.makeCSVExportFileName()
        ) { result in
            switch result {
            case .success:
                presentFeedback(title: "報表匯出成功", message: "收支明細 CSV 報表已儲存，可直接以 Excel 或 Numbers 開啟。")
            case .failure(let error):
                presentFeedback(title: "匯出失敗", message: error.localizedDescription)
            }
        }
        .sheet(item: $pendingRestorePreview) { preview in
            BackupRestorePreviewSheet(
                sourceLabel: preview.sourceLabel,
                archive: preview.archive
            ) { mode in
                await executeRestore(archive: preview.archive, mode: mode)
            }
        }
        .alert(feedbackTitle, isPresented: Binding(
            get: { feedbackMessage != nil },
            set: { if !$0 { feedbackMessage = nil } }
        )) {
            Button("確定", role: .cancel) { feedbackMessage = nil }
        } message: {
            Text(feedbackMessage ?? "")
        }
    }

    // MARK: - Section 1: iCloud Backup

    @ViewBuilder
    private var iCloudBackupContent: some View {
        Section {
            VStack(alignment: .leading, spacing: 10) {
                HStack(spacing: 12) {
                    Image(systemName: backupService.hasConfiguredICloudDestination ? "icloud.and.arrow.up.fill" : "icloud.slash.fill")
                        .font(.title2)
                        .foregroundStyle(backupService.hasConfiguredICloudDestination ? themeManager.primaryColor : .secondary)
                        .frame(width: 42, height: 42)
                        .background(
                            (backupService.hasConfiguredICloudDestination ? themeManager.primaryColor : Color.secondary)
                                .opacity(0.14)
                        )
                        .clipShape(RoundedRectangle(cornerRadius: 11, style: .continuous))

                    VStack(alignment: .leading, spacing: 3) {
                        Text(backupService.hasConfiguredICloudDestination ? "iCloud 備份已就緒" : "尚未連結 iCloud 雲碟資料夾")
                            .font(.headline)
                        Text("儲存位置：\(backupService.destinationSummaryLabel)")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }
                    Spacer()
                }

                Divider()

                HStack {
                    Label("上次 iCloud 備份", systemImage: "clock.arrow.circlepath")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                    Spacer()
                    if let last = backupService.lastICloudBackupDate {
                        Text(last.formatted(date: .abbreviated, time: .shortened))
                            .font(.caption.weight(.semibold))
                    } else {
                        Text("尚無紀錄")
                            .font(.caption)
                            .foregroundStyle(.tertiary)
                    }
                }
            }
            .padding(.vertical, 4)
        } header: {
            Text("iCloud 雲端備份狀態")
        } footer: {
            Text("支援官方簽章與 SideStore／AltStore／LiveContainer 側載環境：連結「iCloud 雲碟」內的任一資料夾後，即可一鍵或每日自動將完整帳目同步至您的 Apple iCloud。")
        }

        Section("iCloud 備份操作") {
            Button {
                performImmediateICloudBackup()
            } label: {
                HStack {
                    Label("立即備份至 iCloud", systemImage: "icloud.and.arrow.up")
                        .fontWeight(.semibold)
                    Spacer()
                    if isWorking {
                        ProgressView()
                    }
                }
            }
            .tint(themeManager.buttonColor)
            .disabled(isWorking)

            Button {
                pendingImporterKind = .linkICloudFolder
                showFileImporter = true
            } label: {
                Label(
                    backupService.linkedFolderName == nil ? "選擇 iCloud 雲碟備份資料夾" : "更換 iCloud 雲碟備份資料夾",
                    systemImage: "folder.badge.gearshape"
                )
            }
            .tint(themeManager.buttonColor)

            Toggle(
                "每日自動備份至 iCloud",
                isOn: Binding(
                    get: { backupService.autoDailyICloudBackup },
                    set: { backupService.autoDailyICloudBackup = $0 }
                )
            )
            .tint(themeManager.buttonColor)

            if backupService.linkedFolderName != nil {
                Button(role: .destructive) {
                    backupService.unlinkICloudFolder()
                    cloudBackups = []
                } label: {
                    Label("解除連結目前資料夾（不刪除雲端檔案）", systemImage: "link.badge.plus")
                        .foregroundStyle(.red)
                }
                .tint(.red)
            }
        }

        Section {
            if !backupService.hasConfiguredICloudDestination {
                ContentUnavailableView(
                    "請先選擇 iCloud 雲碟資料夾",
                    systemImage: "icloud",
                    description: Text("點擊上方「選擇 iCloud 雲碟備份資料夾」，於 iCloud 雲碟新增或選取資料夾後，這裡會自動列出所有雲端備份快照。")
                )
            } else if cloudBackups.isEmpty {
                ContentUnavailableView(
                    "資料夾內尚無備份快照",
                    systemImage: "externaldrive.badge.icloud",
                    description: Text("點擊「立即備份至 iCloud」即可建立第一份加密傳輸雲端備份。")
                )
            } else {
                ForEach(cloudBackups) { item in
                    Button {
                        inspectICloudBackupItem(item)
                    } label: {
                        HStack(spacing: 10) {
                            Image(systemName: item.isCloudPlaceholder ? "icloud.and.arrow.down" : "checkmark.icloud.fill")
                                .foregroundStyle(item.isCloudPlaceholder ? .orange : themeManager.primaryColor)
                                .frame(width: 26)

                            VStack(alignment: .leading, spacing: 3) {
                                HStack(spacing: 6) {
                                    Text(item.modifiedAt.formatted(date: .numeric, time: .shortened))
                                        .font(.subheadline.weight(.semibold))
                                        .foregroundStyle(.primary)

                                    Text(item.isAutomatic ? "自動" : "手動")
                                        .font(.caption2.weight(.semibold))
                                        .padding(.horizontal, 6)
                                        .padding(.vertical, 1.5)
                                        .background((item.isAutomatic ? Color.blue : themeManager.primaryColor).opacity(0.14))
                                        .foregroundStyle(item.isAutomatic ? .blue : themeManager.primaryColor)
                                        .clipShape(Capsule())
                                }

                                Text(
                                    item.isCloudPlaceholder
                                    ? "\(item.fileName)・雲端檔案（點選觸發下載）"
                                    : "\(item.fileName)・\(ByteCountFormatter.string(fromByteCount: item.fileSizeBytes, countStyle: .file))"
                                )
                                .font(.caption2)
                                .foregroundStyle(.secondary)
                                .lineLimit(1)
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
                            deleteCloudSnapshot(item)
                        } label: {
                            Label("刪除", systemImage: "trash")
                        }
                        .tint(.red)
                    }
                }
            }
        } header: {
            HStack {
                Text("iCloud 備份快照清單（點選預覽並還原）")
                Spacer()
                if backupService.hasConfiguredICloudDestination {
                    Button {
                        reloadICloudBackupList(silent: false)
                    } label: {
                        Label("重新整理", systemImage: "arrow.clockwise")
                            .font(.caption2)
                    }
                    .tint(themeManager.buttonColor)
                }
            }
        } footer: {
            Text("開啟「每日自動備份」時，系統會自動保留最近 15 份自動快照，手動建立的備份則會永久保留直到您滑動刪除。")
        }
    }

    // MARK: - Section 2: Data Export / Import

    @ViewBuilder
    private var exportAndImportContent: some View {
        Section("目前本機資料總覽") {
            let bankCount = wallets.filter { $0.walletType == .bank }.count
            let cashCount = wallets.filter { $0.walletType == .cash }.count
            let customCatCount = categories.filter { !$0.isSystemDefault }.count

            LabeledContent("銀行帳戶／現金袋", value: "\(bankCount) 銀行・\(cashCount) 現金袋")
            LabeledContent("收支與互轉紀錄", value: "\(transactions.count) 筆")
            LabeledContent("載具發票紀錄", value: "\(invoices.count) 張")
            LabeledContent("電子票證（含自訂卡面）", value: "\(transitCards.count) 張")
            LabeledContent("訂閱規則／自訂分類", value: "\(subscriptions.count) 項訂閱・\(customCatCount) 項自訂分類")
        }

        Section {
            Button {
                prepareFullJSONExport()
            } label: {
                Label("匯出完整備份檔（.json 全資料無損封裝）", systemImage: "square.and.arrow.up.on.square.fill")
                    .fontWeight(.semibold)
            }
            .tint(themeManager.buttonColor)

            Button {
                prepareTransactionsCSVExport()
            } label: {
                Label("匯出收支明細報表（.csv 試算表格式）", systemImage: "tablecells.badge.ellipsis")
            }
            .tint(themeManager.buttonColor)
        } header: {
            Text("資料匯出")
        } footer: {
            Text("・JSON 完整備份檔：完整包含所有錢包、收支明細、載具發票、電子票證自訂圖片、訂閱規則與主題設定，適合換機或跨裝置還原。\n・CSV 報表檔：內建 UTF-8 BOM 編碼，於 Windows Excel、Mac Numbers 或 Google 試算表開啟繁體中文不亂碼。")
        }

        Section {
            Button {
                pendingImporterKind = .importBackupJSON
                showFileImporter = true
            } label: {
                Label("從檔案匯入備份檔（.json）…", systemImage: "square.and.arrow.down.on.square.fill")
                    .fontWeight(.semibold)
            }
            .tint(themeManager.buttonColor)
        } header: {
            Text("資料匯入與還原")
        } footer: {
            Text("選取備份檔後會先顯示「備份內容預覽」，您可自由選擇「智慧合併匯入（不覆蓋現有帳目）」或「完整覆蓋還原」。若要匯入財政部電子發票 CSV，請前往「載具」分頁使用「匯入 CSV」。")
        }
    }

    // MARK: - Actions

    private func performImmediateICloudBackup() {
        guard backupService.hasConfiguredICloudDestination else {
            pendingImporterKind = .linkICloudFolder
            showFileImporter = true
            return
        }
        isWorking = true
        defer { isWorking = false }
        do {
            let saved = try backupService.createICloudBackup(context: modelContext, isAutomatic: false)
            reloadICloudBackupList(silent: true)
            presentFeedback(title: "iCloud 備份完成", message: "已建立雲端備份「\(saved.lastPathComponent)」。")
        } catch {
            presentFeedback(title: "iCloud 備份失敗", message: error.localizedDescription)
        }
    }

    private func reloadICloudBackupList(silent: Bool) {
        guard backupService.hasConfiguredICloudDestination else {
            cloudBackups = []
            return
        }
        do {
            cloudBackups = try backupService.listICloudBackups()
        } catch {
            cloudBackups = []
            if !silent {
                presentFeedback(title: "讀取 iCloud 清單失敗", message: error.localizedDescription)
            }
        }
    }

    private func inspectICloudBackupItem(_ item: ICloudBackupFileItem) {
        do {
            let archive = try backupService.loadICloudBackupArchive(item: item)
            pendingRestorePreview = PendingArchivePreview(
                sourceLabel: "iCloud 備份（\(item.fileName)）",
                archive: archive
            )
        } catch {
            reloadICloudBackupList(silent: true)
            presentFeedback(title: "讀取雲端備份", message: error.localizedDescription)
        }
    }

    private func deleteCloudSnapshot(_ item: ICloudBackupFileItem) {
        do {
            try backupService.deleteICloudBackup(item: item)
            reloadICloudBackupList(silent: true)
        } catch {
            presentFeedback(title: "刪除失敗", message: error.localizedDescription)
        }
    }

    private func prepareFullJSONExport() {
        do {
            let data = try backupService.exportArchiveData(context: modelContext, isAutomatic: false)
            exportingJSONDocument = BackupJSONDocument(data: data)
            showJSONExporter = true
        } catch {
            presentFeedback(title: "產生備份檔失敗", message: error.localizedDescription)
        }
    }

    private func prepareTransactionsCSVExport() {
        let csv = backupService.exportTransactionsCSV(context: modelContext)
        exportingCSVDocument = LedgerCSVDocument(csvText: csv)
        showCSVExporter = true
    }

    private func handleFileImporterResult(_ result: Result<[URL], Error>, kind: ActiveFilePickerKind) {
        switch result {
        case .success(let urls):
            guard let url = urls.first else { return }
            switch kind {
            case .linkICloudFolder:
                do {
                    try backupService.saveLinkedICloudFolder(url)
                    let saved = try backupService.createICloudBackup(context: modelContext, isAutomatic: false)
                    reloadICloudBackupList(silent: true)
                    presentFeedback(
                        title: "已連結 iCloud 備份資料夾",
                        message: "已綁定「\(backupService.destinationSummaryLabel)」並完成首次備份（\(saved.lastPathComponent)）。"
                    )
                } catch {
                    presentFeedback(title: "連結資料夾失敗", message: error.localizedDescription)
                }

            case .importBackupJSON:
                let accessed = url.startAccessingSecurityScopedResource()
                defer { if accessed { url.stopAccessingSecurityScopedResource() } }
                do {
                    let data = try Data(contentsOf: url)
                    let archive = try backupService.decodeArchive(from: data)
                    Task { @MainActor in
                        try? await Task.sleep(for: .milliseconds(250))
                        pendingRestorePreview = PendingArchivePreview(
                            sourceLabel: url.lastPathComponent,
                            archive: archive
                        )
                    }
                } catch {
                    presentFeedback(title: "讀取備份檔失敗", message: error.localizedDescription)
                }
            }

        case .failure(let error):
            presentFeedback(title: "檔案選擇失敗", message: error.localizedDescription)
        }
    }

    private func executeRestore(archive: PostLedgerBackupArchive, mode: BackupRestoreMode) async {
        do {
            let report = try await backupService.restore(
                archive: archive,
                mode: mode,
                in: modelContext,
                applyPreferences: true
            )
            pendingRestorePreview = nil
            try? await Task.sleep(for: .milliseconds(300))
            presentFeedback(title: "資料還原成功", message: report.summaryMessage)
        } catch {
            pendingRestorePreview = nil
            try? await Task.sleep(for: .milliseconds(300))
            presentFeedback(title: "還原失敗", message: error.localizedDescription)
        }
    }

    private func presentFeedback(title: String, message: String) {
        Task { @MainActor in
            try? await Task.sleep(for: .milliseconds(220))
            feedbackTitle = title
            feedbackMessage = message
        }
    }
}

// MARK: - Restore Preview & Mode Confirmation Sheet

private struct BackupRestorePreviewSheet: View {
    @Environment(\.dismiss) private var dismiss
    @Environment(ThemeManager.self) private var themeManager

    let sourceLabel: String
    let archive: PostLedgerBackupArchive
    let onConfirmRestore: (BackupRestoreMode) async -> Void

    @State private var selectedMode: BackupRestoreMode = .merge
    @State private var showOverwriteConfirm = false
    @State private var isRestoring = false

    var body: some View {
        NavigationStack {
            Form {
                Section("備份檔資訊") {
                    LabeledContent("檔案來源", value: sourceLabel)
                    LabeledContent("備份時間", value: archive.metadata.exportedAt.formatted(date: .abbreviated, time: .shortened))
                    LabeledContent("來源版本", value: "v\(archive.metadata.appVersion) [build\(archive.metadata.buildNumber)]")
                    LabeledContent("建立裝置", value: archive.metadata.deviceName)
                }

                Section("備份內含資料統計") {
                    let banks = archive.wallets.filter { $0.walletTypeRaw == WalletType.bank.rawValue }.count
                    let cash = archive.wallets.filter { $0.walletTypeRaw == WalletType.cash.rawValue }.count
                    LabeledContent("錢包帳戶", value: "\(banks) 銀行・\(cash) 現金袋")
                    LabeledContent("收支與互轉紀錄", value: "\(archive.transactions.count) 筆")
                    LabeledContent("載具發票紀錄", value: "\(archive.invoices.count) 張")
                    LabeledContent("電子票證", value: "\(archive.transitCards.count) 張")
                    LabeledContent("訂閱規則", value: "\(archive.subscriptions.count) 項")
                    LabeledContent("分類設定", value: "\(archive.categories.count) 項")
                }

                Section {
                    Picker("還原方式", selection: $selectedMode) {
                        ForEach(BackupRestoreMode.allCases) { mode in
                            Text(mode.title).tag(mode)
                        }
                    }
                    .pickerStyle(.inline)
                    .tint(themeManager.buttonColor)
                } header: {
                    Text("選擇匯入／還原模式")
                } footer: {
                    Text(selectedMode.description)
                }
            }
            .navigationTitle("備份預覽與還原")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("取消") { dismiss() }
                        .disabled(isRestoring)
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button(selectedMode == .overwrite ? "覆蓋還原" : "開始合併") {
                        if selectedMode == .overwrite {
                            showOverwriteConfirm = true
                        } else {
                            isRestoring = true
                            Task {
                                await onConfirmRestore(.merge)
                                isRestoring = false
                            }
                        }
                    }
                    .tint(selectedMode == .overwrite ? .red : themeManager.buttonColor)
                    .disabled(isRestoring)
                }
            }
            .alert("確定要完整覆蓋本機所有資料？", isPresented: $showOverwriteConfirm) {
                Button("取消", role: .cancel) {}
                Button("確定覆蓋還原", role: .destructive) {
                    isRestoring = true
                    Task {
                        await onConfirmRestore(.overwrite)
                        isRestoring = false
                    }
                }
            } message: {
                Text("此操作會先清空本機現有的所有錢包、收支紀錄、發票與票證，再完整還原為此備份檔的內容，無法復原。")
            }
        }
    }
}
