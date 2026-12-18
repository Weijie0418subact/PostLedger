import Foundation
import Observation
import SwiftData
import SwiftUI
import UIKit
import UniformTypeIdentifiers

// MARK: - Codable Lossless Backup Archive Schema (v3.0)

struct PostLedgerBackupArchive: Codable, Sendable, Equatable {
    struct Metadata: Codable, Sendable, Equatable {
        let schemaVersion: Int
        let appVersion: String
        let buildNumber: String
        let exportedAt: Date
        let deviceName: String
        let isAutomatic: Bool
    }

    struct WalletDTO: Codable, Sendable, Equatable {
        let id: UUID
        let walletTypeRaw: String
        let name: String
        let initialBalance: Double
        let createdAt: Date
        let lastReconciledAt: Date?
        let isVisibleOnDashboard: Bool?
        let isShortcutTarget: Bool?
        let sortOrder: Int?
    }

    struct CategoryDTO: Codable, Sendable, Equatable {
        let id: UUID
        let name: String
        let icon: String
        let colorHex: String
        let isIncome: Bool
        let isTransport: Bool
        let sortOrder: Int
        let isSystemDefault: Bool
        let isArchived: Bool?
    }

    struct TransactionDTO: Codable, Sendable, Equatable {
        let id: UUID
        let walletTypeRaw: String
        let kindRaw: String
        let amount: Double
        let date: Date
        let categoryName: String
        let categoryIcon: String
        let isTransport: Bool
        let note: String
        let merchant: String
        let sourceRaw: String
        let rawNotificationText: String?
        let needsReview: Bool
        let linkedInvoiceNumber: String?
        let actualBalanceSnapshot: Double?
        let bookBalanceSnapshot: Double?
        let walletAccountID: UUID?
        let walletNameSnapshot: String?
        let transferGroupID: UUID?
        let excludeFromIncomeExpense: Bool?
        let createdAt: Date?
    }

    struct InvoiceDTO: Codable, Sendable, Equatable {
        let id: UUID
        let invoiceNumber: String
        let date: Date
        let sellerName: String
        let amount: Double
        let itemsSummary: String
        let statusRaw: String
        let ignoreReason: String
        let importedWalletRaw: String?
        let linkedTransactionID: UUID?
        let createdAt: Date
        let importedWalletAccountID: UUID?
        let importedWalletName: String?
    }

    struct TransitCardDTO: Codable, Sendable, Equatable {
        let id: UUID
        let name: String
        let balance: Double
        let cardNote: String
        let customCardImageBase64: String?
        let sortOrder: Int
        let createdAt: Date
        let updatedAt: Date
        let presetStyleRaw: String?
        let cardNickname: String?
    }

    struct SubscriptionDTO: Codable, Sendable, Equatable {
        let id: UUID
        let name: String
        let amount: Double
        let billingDay: Int
        let categoryName: String
        let note: String
        let isEnabled: Bool
        let createdAt: Date
    }

    struct PreferencesDTO: Codable, Sendable, Equatable {
        let mobileCarrierBarcode: String?
        let hideBankBalance: Bool?
        let featuredBankID: String?
        let featuredCashID: String?
        let developerModeEnabled: Bool?
        let developerNotes: String?
        let apiSyncEnabled: Bool?
        let apiEndpoint: String?
        let primaryHex: String?
        let useCustomButtonColor: Bool?
        let buttonHex: String?
        let useCustomArrowColor: Bool?
        let arrowHex: String?
        let useCustomBankColor: Bool?
        let bankCardHex: String?
        let useCustomCashColor: Bool?
        let cashCardHex: String?
        let useCustomChartColor: Bool?
        let chartHex: String?
        let reminderEnabled: Bool?
        let reminderHour: Int?
        let reminderMinute: Int?
    }

    let metadata: Metadata
    let wallets: [WalletDTO]
    let categories: [CategoryDTO]
    let transactions: [TransactionDTO]
    let invoices: [InvoiceDTO]
    let transitCards: [TransitCardDTO]
    let subscriptions: [SubscriptionDTO]
    let preferences: PreferencesDTO?
}

enum BackupRestoreMode: String, CaseIterable, Identifiable, Sendable {
    case merge
    case overwrite

    var id: String { rawValue }

    var title: String {
        switch self {
        case .merge: "智慧合併匯入（保留現有帳目）"
        case .overwrite: "完整覆蓋還原（還原至備份狀態）"
        }
    }

    var description: String {
        switch self {
        case .merge:
            "僅補入本機缺少的錢包、收支紀錄、發票、電子票證、自訂分類與訂閱規則，不會刪除或覆蓋既有資料。"
        case .overwrite:
            "清空本機目前所有帳目與帳戶，並 100% 還原為此備份檔的完整資料與外觀提醒設定。"
        }
    }
}

struct BackupRestoreReport: Sendable, Equatable {
    let mode: BackupRestoreMode
    let walletsAdded: Int
    let transactionsAdded: Int
    let invoicesAdded: Int
    let transitCardsAdded: Int
    let categoriesAdded: Int
    let subscriptionsAdded: Int

    var summaryMessage: String {
        switch mode {
        case .merge:
            return "合併完成：新增 \(walletsAdded) 個錢包、\(transactionsAdded) 筆收支、\(invoicesAdded) 張發票、\(transitCardsAdded) 張電子票證、\(categoriesAdded) 項分類、\(subscriptionsAdded) 條訂閱規則。"
        case .overwrite:
            return "完整還原完成：已恢復 \(walletsAdded) 個錢包、\(transactionsAdded) 筆收支、\(invoicesAdded) 張發票、\(transitCardsAdded) 張電子票證與偏好設定。"
        }
    }
}

struct ICloudBackupFileItem: Identifiable, Sendable, Equatable {
    var id: String { fileURL.path }
    let fileURL: URL
    let fileName: String
    let modifiedAt: Date
    let fileSizeBytes: Int64
    let isAutomatic: Bool
    let isCloudPlaceholder: Bool
}

enum BackupError: LocalizedError {
    case iCloudFolderNotLinked
    case folderAccessDenied
    case invalidBackupFormat
    case cloudFileDownloading
    case writeFailed(String)

    var errorDescription: String? {
        switch self {
        case .iCloudFolderNotLinked:
            "尚未連結 iCloud 雲碟備份資料夾。請先點擊「選擇 iCloud 雲碟備份資料夾」，於「檔案 → iCloud 雲碟」選擇或新增一個資料夾。"
        case .folderAccessDenied:
            "無法存取已連結的 iCloud 資料夾，請重新選擇備份資料夾以更新授權。"
        case .invalidBackupFormat:
            "備份檔案格式不正確或已損毀，請確認選擇的是郵袋記帳匯出的 .json 備份檔。"
        case .cloudFileDownloading:
            "此備份檔正在從 iCloud 雲端下載至本機，請稍候數秒再點選還原。"
        case .writeFailed(let detail):
            "備份寫入失敗：\(detail)"
        }
    }
}

// MARK: - SwiftUI FileDocument Wrappers (Swift 6 Sendable)

struct BackupJSONDocument: FileDocument, Sendable {
    static var readableContentTypes: [UTType] { [.json] }

    let data: Data

    init(data: Data) {
        self.data = data
    }

    init(configuration: ReadConfiguration) throws {
        self.data = configuration.file.regularFileContents ?? Data()
    }

    func fileWrapper(configuration: WriteConfiguration) throws -> FileWrapper {
        FileWrapper(regularFileWithContents: data)
    }
}

struct LedgerCSVDocument: FileDocument, Sendable {
    static var readableContentTypes: [UTType] { [.commaSeparatedText, .plainText] }

    let data: Data

    init(csvText: String) {
        // Prepend UTF-8 BOM so Microsoft Excel / Numbers render Traditional Chinese without mojibake.
        let withBOM = "\u{FEFF}" + csvText
        self.data = Data(withBOM.utf8)
    }

    init(configuration: ReadConfiguration) throws {
        self.data = configuration.file.regularFileContents ?? Data()
    }

    func fileWrapper(configuration: WriteConfiguration) throws -> FileWrapper {
        FileWrapper(regularFileWithContents: data)
    }
}

// MARK: - Backup, iCloud Drive Sync & Export/Import Service

@MainActor
@Observable
final class BackupService {
    static let shared = BackupService()

    private enum Keys {
        static let folderBookmark = "postledger.backup.icloudFolderBookmark"
        static let folderDisplayName = "postledger.backup.icloudFolderName"
        static let autoDailyBackup = "postledger.backup.autoDailyICloud"
        static let lastBackupTimestamp = "postledger.backup.lastICloudTimestamp"
    }

    private static let filePrefix = "PostLedger-Backup-"
    private static let maxAutoBackupsRetained = 15

    var autoDailyICloudBackup: Bool {
        didSet {
            UserDefaults.standard.set(autoDailyICloudBackup, forKey: Keys.autoDailyBackup)
        }
    }

    var linkedFolderName: String?
    var lastICloudBackupDate: Date?
    var isUsingNativeUbiquityContainer: Bool = false

    private init() {
        let d = UserDefaults.standard
        self.autoDailyICloudBackup = d.bool(forKey: Keys.autoDailyBackup)
        self.linkedFolderName = d.string(forKey: Keys.folderDisplayName)
        let ts = d.double(forKey: Keys.lastBackupTimestamp)
        if ts > 0 {
            self.lastICloudBackupDate = Date(timeIntervalSince1970: ts)
        }
        refreshNativeContainerAvailability()
    }

    var hasConfiguredICloudDestination: Bool {
        isUsingNativeUbiquityContainer || UserDefaults.standard.data(forKey: Keys.folderBookmark) != nil
    }

    var destinationSummaryLabel: String {
        if let linkedFolderName, !linkedFolderName.isEmpty {
            return "iCloud 雲碟／\(linkedFolderName)"
        }
        if isUsingNativeUbiquityContainer {
            return "iCloud 容器（自動同步）"
        }
        return "尚未連結資料夾"
    }

    func refreshNativeContainerAvailability() {
        // Only check ubiquity container when no explicit user-chosen iCloud Drive folder bookmark is set.
        if UserDefaults.standard.data(forKey: Keys.folderBookmark) != nil {
            isUsingNativeUbiquityContainer = false
            return
        }
        if let containerURL = FileManager.default.url(forUbiquityContainerIdentifier: nil) {
            let backupDir = containerURL.appendingPathComponent("Documents/Backups", isDirectory: true)
            try? FileManager.default.createDirectory(at: backupDir, withIntermediateDirectories: true)
            isUsingNativeUbiquityContainer = true
        } else {
            isUsingNativeUbiquityContainer = false
        }
    }

    // MARK: - Linking iCloud Drive Folder (Works on Signed & Sideloaded Builds)

    func saveLinkedICloudFolder(_ folderURL: URL) throws {
        let accessed = folderURL.startAccessingSecurityScopedResource()
        defer { if accessed { folderURL.stopAccessingSecurityScopedResource() } }

        let bookmark = try folderURL.bookmarkData(
            options: .minimalBookmark,
            includingResourceValuesForKeys: nil,
            relativeTo: nil
        )
        let name = folderURL.lastPathComponent.isEmpty ? "iCloud 雲碟" : folderURL.lastPathComponent
        UserDefaults.standard.set(bookmark, forKey: Keys.folderBookmark)
        UserDefaults.standard.set(name, forKey: Keys.folderDisplayName)
        self.linkedFolderName = name
        self.isUsingNativeUbiquityContainer = false
    }

    func unlinkICloudFolder() {
        UserDefaults.standard.removeObject(forKey: Keys.folderBookmark)
        UserDefaults.standard.removeObject(forKey: Keys.folderDisplayName)
        self.linkedFolderName = nil
        refreshNativeContainerAvailability()
    }

    private func withResolvedICloudDirectory<T>(_ operation: (URL) throws -> T) throws -> T {
        if let bookmarkData = UserDefaults.standard.data(forKey: Keys.folderBookmark) {
            var isStale = false
            guard let url = try? URL(
                resolvingBookmarkData: bookmarkData,
                options: [],
                relativeTo: nil,
                bookmarkDataIsStale: &isStale
            ) else {
                throw BackupError.folderAccessDenied
            }
            let accessed = url.startAccessingSecurityScopedResource()
            defer { if accessed { url.stopAccessingSecurityScopedResource() } }

            if isStale, let refreshed = try? url.bookmarkData(
                options: .minimalBookmark,
                includingResourceValuesForKeys: nil,
                relativeTo: nil
            ) {
                UserDefaults.standard.set(refreshed, forKey: Keys.folderBookmark)
            }
            return try operation(url)
        }

        if let containerURL = FileManager.default.url(forUbiquityContainerIdentifier: nil) {
            let backupDir = containerURL.appendingPathComponent("Documents/Backups", isDirectory: true)
            try FileManager.default.createDirectory(at: backupDir, withIntermediateDirectories: true)
            return try operation(backupDir)
        }

        throw BackupError.iCloudFolderNotLinked
    }

    // MARK: - iCloud Backup Creation, Listing, Restore & Auto-Backup

    @discardableResult
    func createICloudBackup(context: ModelContext, isAutomatic: Bool = false) throws -> URL {
        let data = try exportArchiveData(context: context, isAutomatic: isAutomatic)
        let fileName = Self.makeBackupFileName(date: .now, isAutomatic: isAutomatic)

        let savedURL = try withResolvedICloudDirectory { folderURL in
            let targetURL = folderURL.appendingPathComponent(fileName, isDirectory: false)
            var coordinatorError: NSError?
            var writeError: Error?
            let coordinator = NSFileCoordinator()
            coordinator.coordinate(writingItemAt: targetURL, options: .forReplacing, error: &coordinatorError) { coordinatedURL in
                do {
                    try data.write(to: coordinatedURL, options: .atomic)
                } catch {
                    writeError = error
                }
            }
            if let coordinatorError {
                throw BackupError.writeFailed(coordinatorError.localizedDescription)
            }
            if let writeError {
                throw BackupError.writeFailed(writeError.localizedDescription)
            }

            if isAutomatic {
                pruneOldAutomaticBackups(in: folderURL)
            }
            return targetURL
        }

        let now = Date.now
        lastICloudBackupDate = now
        UserDefaults.standard.set(now.timeIntervalSince1970, forKey: Keys.lastBackupTimestamp)
        return savedURL
    }

    func performAutoICloudBackupIfNeeded(context: ModelContext) {
        guard autoDailyICloudBackup, hasConfiguredICloudDestination else { return }
        if let last = lastICloudBackupDate, Date.now.timeIntervalSince(last) < 86400 {
            return
        }
        _ = try? createICloudBackup(context: context, isAutomatic: true)
    }

    func listICloudBackups() throws -> [ICloudBackupFileItem] {
        try withResolvedICloudDirectory { folderURL in
            let keys: [URLResourceKey] = [
                .contentModificationDateKey,
                .creationDateKey,
                .fileSizeKey,
                .isRegularFileKey,
                .ubiquitousItemDownloadingStatusKey
            ]
            let urls = (try? FileManager.default.contentsOfDirectory(
                at: folderURL,
                includingPropertiesForKeys: keys,
                options: []
            )) ?? []

            var items: [ICloudBackupFileItem] = []
            for url in urls {
                let rawName = url.lastPathComponent
                var displayName = rawName
                var isPlaceholder = false

                // Handle evicted iCloud Drive `.FileName.json.icloud` placeholder entries
                if rawName.hasPrefix(".") && rawName.hasSuffix(".icloud") {
                    displayName = String(rawName.dropFirst().dropLast(".icloud".count))
                    isPlaceholder = true
                    try? FileManager.default.startDownloadingUbiquitousItem(at: url)
                }

                guard displayName.hasPrefix(Self.filePrefix) && displayName.hasSuffix(".json") else {
                    continue
                }

                let values = try? url.resourceValues(forKeys: Set(keys))
                if let dlStatus = values?.ubiquitousItemDownloadingStatus,
                   dlStatus != .current {
                    isPlaceholder = true
                    try? FileManager.default.startDownloadingUbiquitousItem(at: url)
                }

                let modDate = values?.contentModificationDate ?? values?.creationDate ?? .now
                let size = Int64(values?.fileSize ?? 0)
                let isAuto = displayName.contains("-Auto")

                items.append(ICloudBackupFileItem(
                    fileURL: url,
                    fileName: displayName,
                    modifiedAt: modDate,
                    fileSizeBytes: size,
                    isAutomatic: isAuto,
                    isCloudPlaceholder: isPlaceholder
                ))
            }

            return items.sorted { $0.modifiedAt > $1.modifiedAt }
        }
    }

    func loadICloudBackupArchive(item: ICloudBackupFileItem) throws -> PostLedgerBackupArchive {
        if item.isCloudPlaceholder {
            try? FileManager.default.startDownloadingUbiquitousItem(at: item.fileURL)
            throw BackupError.cloudFileDownloading
        }
        return try withResolvedICloudDirectory { _ in
            var coordinatorError: NSError?
            var readData: Data?
            let coordinator = NSFileCoordinator()
            coordinator.coordinate(readingItemAt: item.fileURL, options: [], error: &coordinatorError) { coordinatedURL in
                readData = try? Data(contentsOf: coordinatedURL)
            }
            guard let data = readData else {
                throw BackupError.cloudFileDownloading
            }
            return try decodeArchive(from: data)
        }
    }

    func deleteICloudBackup(item: ICloudBackupFileItem) throws {
        try withResolvedICloudDirectory { _ in
            try FileManager.default.removeItem(at: item.fileURL)
        }
    }

    private func pruneOldAutomaticBackups(in folderURL: URL) {
        guard let urls = try? FileManager.default.contentsOfDirectory(
            at: folderURL,
            includingPropertiesForKeys: [.contentModificationDateKey],
            options: [.skipsHiddenFiles]
        ) else { return }

        let autoFiles = urls.filter {
            $0.lastPathComponent.hasPrefix(Self.filePrefix) &&
            $0.lastPathComponent.contains("-Auto") &&
            $0.lastPathComponent.hasSuffix(".json")
        }
        guard autoFiles.count > Self.maxAutoBackupsRetained else { return }

        let sorted = autoFiles.sorted { lhs, rhs in
            let lDate = (try? lhs.resourceValues(forKeys: [.contentModificationDateKey]).contentModificationDate) ?? .distantPast
            let rDate = (try? rhs.resourceValues(forKeys: [.contentModificationDateKey]).contentModificationDate) ?? .distantPast
            return lDate > rDate
        }
        for stale in sorted.dropFirst(Self.maxAutoBackupsRetained) {
            try? FileManager.default.removeItem(at: stale)
        }
    }

    // MARK: - Archive Encoding, Decoding & CSV Export

    static func makeBackupFileName(date: Date = .now, isAutomatic: Bool = false) -> String {
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.dateFormat = "yyyyMMdd-HHmmss"
        let stamp = formatter.string(from: date)
        let suffix = isAutomatic ? "-Auto" : ""
        return "\(filePrefix)\(stamp)\(suffix).json"
    }

    static func makeCSVExportFileName(date: Date = .now) -> String {
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.dateFormat = "yyyyMMdd"
        return "PostLedger-Transactions-\(formatter.string(from: date)).csv"
    }

    func buildArchive(context: ModelContext, isAutomatic: Bool = false) -> PostLedgerBackupArchive {
        let wallets = ((try? context.fetch(FetchDescriptor<WalletAccount>(
            sortBy: [SortDescriptor(\.createdAt)]
        ))) ?? []).map {
            PostLedgerBackupArchive.WalletDTO(
                id: $0.id,
                walletTypeRaw: $0.walletTypeRaw,
                name: $0.name,
                initialBalance: $0.initialBalance,
                createdAt: $0.createdAt,
                lastReconciledAt: $0.lastReconciledAt,
                isVisibleOnDashboard: $0.isVisibleOnDashboard,
                isShortcutTarget: $0.isShortcutTarget,
                sortOrder: $0.sortOrder
            )
        }

        let categories = ((try? context.fetch(FetchDescriptor<CategoryItem>(
            sortBy: [SortDescriptor(\.sortOrder)]
        ))) ?? []).map {
            PostLedgerBackupArchive.CategoryDTO(
                id: $0.id,
                name: $0.name,
                icon: $0.icon,
                colorHex: $0.colorHex,
                isIncome: $0.isIncome,
                isTransport: $0.isTransport,
                sortOrder: $0.sortOrder,
                isSystemDefault: $0.isSystemDefault,
                isArchived: $0.isArchived
            )
        }

        let transactions = ((try? context.fetch(FetchDescriptor<TransactionRecord>(
            sortBy: [SortDescriptor(\.date, order: .reverse)]
        ))) ?? []).map {
            PostLedgerBackupArchive.TransactionDTO(
                id: $0.id,
                walletTypeRaw: $0.walletTypeRaw,
                kindRaw: $0.kindRaw,
                amount: $0.amount,
                date: $0.date,
                categoryName: $0.categoryName,
                categoryIcon: $0.categoryIcon,
                isTransport: $0.isTransport,
                note: $0.note,
                merchant: $0.merchant,
                sourceRaw: $0.sourceRaw,
                rawNotificationText: $0.rawNotificationText,
                needsReview: $0.needsReview,
                linkedInvoiceNumber: $0.linkedInvoiceNumber,
                actualBalanceSnapshot: $0.actualBalanceSnapshot,
                bookBalanceSnapshot: $0.bookBalanceSnapshot,
                walletAccountID: $0.walletAccountID,
                walletNameSnapshot: $0.walletNameSnapshot,
                transferGroupID: $0.transferGroupID,
                excludeFromIncomeExpense: $0.excludeFromIncomeExpense,
                createdAt: $0.createdAt
            )
        }

        let invoices = ((try? context.fetch(FetchDescriptor<InvoiceRecord>(
            sortBy: [SortDescriptor(\.date, order: .reverse)]
        ))) ?? []).map {
            PostLedgerBackupArchive.InvoiceDTO(
                id: $0.id,
                invoiceNumber: $0.invoiceNumber,
                date: $0.date,
                sellerName: $0.sellerName,
                amount: $0.amount,
                itemsSummary: $0.itemsSummary,
                statusRaw: $0.statusRaw,
                ignoreReason: $0.ignoreReason,
                importedWalletRaw: $0.importedWalletRaw,
                linkedTransactionID: $0.linkedTransactionID,
                createdAt: $0.createdAt,
                importedWalletAccountID: $0.importedWalletAccountID,
                importedWalletName: $0.importedWalletName
            )
        }

        let transitCards = ((try? context.fetch(FetchDescriptor<TransitCard>(
            sortBy: [SortDescriptor(\.sortOrder)]
        ))) ?? []).map {
            PostLedgerBackupArchive.TransitCardDTO(
                id: $0.id,
                name: $0.name,
                balance: $0.balance,
                cardNote: $0.cardNote,
                customCardImageBase64: $0.customCardImageData?.base64EncodedString(),
                sortOrder: $0.sortOrder,
                createdAt: $0.createdAt,
                updatedAt: $0.updatedAt,
                presetStyleRaw: $0.presetStyleRaw,
                cardNickname: $0.cardNickname
            )
        }

        let subscriptions = ((try? context.fetch(FetchDescriptor<SubscriptionRule>(
            sortBy: [SortDescriptor(\.billingDay)]
        ))) ?? []).map {
            PostLedgerBackupArchive.SubscriptionDTO(
                id: $0.id,
                name: $0.name,
                amount: $0.amount,
                billingDay: $0.billingDay,
                categoryName: $0.categoryName,
                note: $0.note,
                isEnabled: $0.isEnabled,
                createdAt: $0.createdAt
            )
        }

        let d = UserDefaults.standard
        let theme = ThemeManager.shared
        let reminder = ReminderManager.shared
        let prefs = PostLedgerBackupArchive.PreferencesDTO(
            mobileCarrierBarcode: d.string(forKey: "postledger.mobileCarrierBarcode"),
            hideBankBalance: d.bool(forKey: "postledger.dashboard.hideBankBalance"),
            featuredBankID: d.string(forKey: "postledger.dashboard.featuredBankID"),
            featuredCashID: d.string(forKey: "postledger.dashboard.featuredCashID"),
            developerModeEnabled: d.bool(forKey: "postledger.developerModeEnabled"),
            developerNotes: d.string(forKey: "postledger.developerMode.ideaNotes"),
            apiSyncEnabled: d.bool(forKey: "postledger.einvoice.apiSyncEnabled"),
            apiEndpoint: d.string(forKey: "postledger.einvoice.apiEndpoint"),
            primaryHex: theme.primaryHex,
            useCustomButtonColor: theme.useCustomButtonColor,
            buttonHex: theme.buttonHex,
            useCustomArrowColor: theme.useCustomArrowColor,
            arrowHex: theme.arrowHex,
            useCustomBankColor: theme.useCustomBankColor,
            bankCardHex: theme.bankCardHex,
            useCustomCashColor: theme.useCustomCashColor,
            cashCardHex: theme.cashCardHex,
            useCustomChartColor: theme.useCustomChartColor,
            chartHex: theme.chartHex,
            reminderEnabled: reminder.isEnabled,
            reminderHour: reminder.hour,
            reminderMinute: reminder.minute
        )

        return PostLedgerBackupArchive(
            metadata: PostLedgerBackupArchive.Metadata(
                schemaVersion: 3,
                appVersion: AppVersionInfo.shortVersion,
                buildNumber: AppVersionInfo.buildNumber,
                exportedAt: .now,
                deviceName: UIDevice.current.name,
                isAutomatic: isAutomatic
            ),
            wallets: wallets,
            categories: categories,
            transactions: transactions,
            invoices: invoices,
            transitCards: transitCards,
            subscriptions: subscriptions,
            preferences: prefs
        )
    }

    func exportArchiveData(context: ModelContext, isAutomatic: Bool = false) throws -> Data {
        let archive = buildArchive(context: context, isAutomatic: isAutomatic)
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        encoder.dateEncodingStrategy = .iso8601
        return try encoder.encode(archive)
    }

    func decodeArchive(from data: Data) throws -> PostLedgerBackupArchive {
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601
        guard let archive = try? decoder.decode(PostLedgerBackupArchive.self, from: data) else {
            throw BackupError.invalidBackupFormat
        }
        return archive
    }

    /// Exports all ledger records into a clean, Excel/Numbers-compatible CSV spreadsheet.
    func exportTransactionsCSV(context: ModelContext) -> String {
        let transactions = (try? context.fetch(FetchDescriptor<TransactionRecord>(
            sortBy: [SortDescriptor(\.date, order: .reverse)]
        ))) ?? []

        let dateFormatter = DateFormatter()
        dateFormatter.locale = Locale(identifier: "en_US_POSIX")
        dateFormatter.dateFormat = "yyyy-MM-dd HH:mm:ss"

        var lines: [String] = [
            "日期時間,錢包帳戶,錢包類型,收支類型,收支分類,金額(TWD),帳面增減,計入個人收支,計入交通統計,商家或來源,備註說明,資料來源,關聯發票號碼"
        ]

        for tx in transactions {
            let cols: [String] = [
                dateFormatter.string(from: tx.date),
                tx.displayWalletBadge,
                tx.walletType.displayName,
                tx.kind.displayName,
                tx.categoryName,
                CurrencyFormatter.editableString(abs(tx.amount)),
                CurrencyFormatter.editableString(tx.signedImpact),
                tx.isExcludedFromIncomeExpense ? "否" : "是",
                tx.isTransport ? "是" : "否",
                tx.merchant,
                tx.note,
                tx.source.displayName,
                tx.linkedInvoiceNumber ?? ""
            ]
            lines.append(cols.map(Self.escapeCSVCell).joined(separator: ","))
        }

        return lines.joined(separator: "\r\n")
    }

    private static func escapeCSVCell(_ raw: String) -> String {
        if raw.contains(",") || raw.contains("\"") || raw.contains("\n") || raw.contains("\r") {
            let escaped = raw.replacingOccurrences(of: "\"", with: "\"\"")
            return "\"\(escaped)\""
        }
        return raw
    }

    // MARK: - Restore / Import Execution

    @discardableResult
    func restore(
        archive: PostLedgerBackupArchive,
        mode: BackupRestoreMode,
        in context: ModelContext,
        applyPreferences: Bool = true
    ) async throws -> BackupRestoreReport {
        if mode == .overwrite {
            let existingTx = (try? context.fetch(FetchDescriptor<TransactionRecord>())) ?? []
            existingTx.forEach { context.delete($0) }

            let existingInv = (try? context.fetch(FetchDescriptor<InvoiceRecord>())) ?? []
            existingInv.forEach { context.delete($0) }

            let existingCards = (try? context.fetch(FetchDescriptor<TransitCard>())) ?? []
            existingCards.forEach { context.delete($0) }

            let existingSubs = (try? context.fetch(FetchDescriptor<SubscriptionRule>())) ?? []
            existingSubs.forEach { context.delete($0) }

            let existingWallets = (try? context.fetch(FetchDescriptor<WalletAccount>())) ?? []
            existingWallets.forEach { context.delete($0) }

            let existingCats = (try? context.fetch(FetchDescriptor<CategoryItem>())) ?? []
            existingCats.forEach { context.delete($0) }

            try context.save()
        }

        let currentWallets = (try? context.fetch(FetchDescriptor<WalletAccount>())) ?? []
        var walletIDs = Set(currentWallets.map(\.id))

        let currentCats = (try? context.fetch(FetchDescriptor<CategoryItem>())) ?? []
        var catIDs = Set(currentCats.map(\.id))
        var catKeys = Set(currentCats.map { "\($0.isIncome ? "I" : "E")::\($0.name)" })

        let currentTx = (try? context.fetch(FetchDescriptor<TransactionRecord>())) ?? []
        var txIDs = Set(currentTx.map(\.id))

        let currentInv = (try? context.fetch(FetchDescriptor<InvoiceRecord>())) ?? []
        var invIDs = Set(currentInv.map(\.id))
        var invNumbers = Set(currentInv.map { $0.invoiceNumber.uppercased() })

        let currentCards = (try? context.fetch(FetchDescriptor<TransitCard>())) ?? []
        var cardIDs = Set(currentCards.map(\.id))

        let currentSubs = (try? context.fetch(FetchDescriptor<SubscriptionRule>())) ?? []
        var subIDs = Set(currentSubs.map(\.id))

        var addedWallets = 0
        for dto in archive.wallets where !walletIDs.contains(dto.id) {
            let w = WalletAccount(
                id: dto.id,
                walletType: WalletType(rawValue: dto.walletTypeRaw) ?? .cash,
                name: dto.name,
                initialBalance: dto.initialBalance.isFinite ? dto.initialBalance : 0,
                createdAt: dto.createdAt,
                lastReconciledAt: dto.lastReconciledAt,
                isVisibleOnDashboard: dto.isVisibleOnDashboard ?? true,
                isShortcutTarget: dto.isShortcutTarget,
                sortOrder: dto.sortOrder ?? 0
            )
            context.insert(w)
            walletIDs.insert(dto.id)
            addedWallets += 1
        }

        var addedCats = 0
        for dto in archive.categories {
            let key = "\(dto.isIncome ? "I" : "E")::\(dto.name)"
            guard !catIDs.contains(dto.id), !catKeys.contains(key) else { continue }
            let c = CategoryItem(
                id: dto.id,
                name: dto.name,
                icon: dto.icon,
                colorHex: dto.colorHex,
                isIncome: dto.isIncome,
                isTransport: dto.isTransport,
                sortOrder: dto.sortOrder,
                isSystemDefault: dto.isSystemDefault,
                isArchived: dto.isArchived ?? false
            )
            context.insert(c)
            catIDs.insert(dto.id)
            catKeys.insert(key)
            addedCats += 1
        }

        var addedTx = 0
        for dto in archive.transactions where !txIDs.contains(dto.id) {
            guard dto.amount.isFinite else { continue }
            let tx = TransactionRecord(
                id: dto.id,
                walletType: WalletType(rawValue: dto.walletTypeRaw) ?? .cash,
                kind: TransactionKind(rawValue: dto.kindRaw) ?? .expense,
                amount: dto.amount,
                date: dto.date,
                categoryName: dto.categoryName,
                categoryIcon: dto.categoryIcon,
                isTransport: dto.isTransport,
                note: dto.note,
                merchant: dto.merchant,
                source: TransactionSource(rawValue: dto.sourceRaw) ?? .manual,
                rawNotificationText: dto.rawNotificationText,
                needsReview: dto.needsReview,
                linkedInvoiceNumber: dto.linkedInvoiceNumber,
                actualBalanceSnapshot: dto.actualBalanceSnapshot,
                bookBalanceSnapshot: dto.bookBalanceSnapshot,
                walletAccountID: dto.walletAccountID,
                walletNameSnapshot: dto.walletNameSnapshot,
                transferGroupID: dto.transferGroupID,
                excludeFromIncomeExpense: dto.excludeFromIncomeExpense,
                createdAt: dto.createdAt ?? dto.date
            )
            context.insert(tx)
            txIDs.insert(dto.id)
            addedTx += 1
        }

        var addedInv = 0
        for dto in archive.invoices {
            let normalizedNo = dto.invoiceNumber.uppercased()
            guard !invIDs.contains(dto.id), !invNumbers.contains(normalizedNo) else { continue }
            guard dto.amount.isFinite else { continue }
            let inv = InvoiceRecord(
                id: dto.id,
                invoiceNumber: normalizedNo,
                date: dto.date,
                sellerName: dto.sellerName,
                amount: dto.amount,
                itemsSummary: dto.itemsSummary,
                status: InvoiceStatus(rawValue: dto.statusRaw) ?? .pending,
                ignoreReason: dto.ignoreReason,
                importedWallet: dto.importedWalletRaw.flatMap(WalletType.init(rawValue:)),
                linkedTransactionID: dto.linkedTransactionID,
                createdAt: dto.createdAt,
                importedWalletAccountID: dto.importedWalletAccountID,
                importedWalletName: dto.importedWalletName
            )
            context.insert(inv)
            invIDs.insert(dto.id)
            invNumbers.insert(normalizedNo)
            addedInv += 1
        }

        var addedCards = 0
        for dto in archive.transitCards where !cardIDs.contains(dto.id) {
            let imgData = dto.customCardImageBase64.flatMap { Data(base64Encoded: $0) }
            let card = TransitCard(
                id: dto.id,
                name: dto.name,
                balance: dto.balance.isFinite ? dto.balance : 0,
                cardNote: dto.cardNote,
                cardNickname: dto.cardNickname,
                customCardImageData: imgData,
                presetStyle: dto.presetStyleRaw.flatMap(TransitCardPresetStyle.init(rawValue:)) ?? .oceanMetro,
                sortOrder: dto.sortOrder,
                createdAt: dto.createdAt,
                updatedAt: dto.updatedAt
            )
            context.insert(card)
            cardIDs.insert(dto.id)
            addedCards += 1
        }

        var addedSubs = 0
        for dto in archive.subscriptions where !subIDs.contains(dto.id) {
            guard dto.amount.isFinite, dto.amount > 0 else { continue }
            let sub = SubscriptionRule(
                id: dto.id,
                name: dto.name,
                amount: dto.amount,
                billingDay: dto.billingDay,
                categoryName: dto.categoryName,
                note: dto.note,
                isEnabled: dto.isEnabled,
                createdAt: dto.createdAt
            )
            context.insert(sub)
            subIDs.insert(dto.id)
            addedSubs += 1
        }

        // Ensure essential system defaults & at least one cash wallet always exist after overwrite/merge.
        AppContainer.seedDefaultsIfNeeded(context: context, isPersistentStore: false)
        try context.save()

        if mode == .overwrite, applyPreferences, let prefs = archive.preferences {
            await restoreUserPreferences(prefs)
        }

        return BackupRestoreReport(
            mode: mode,
            walletsAdded: addedWallets,
            transactionsAdded: addedTx,
            invoicesAdded: addedInv,
            transitCardsAdded: addedCards,
            categoriesAdded: addedCats,
            subscriptionsAdded: addedSubs
        )
    }

    private func restoreUserPreferences(_ prefs: PostLedgerBackupArchive.PreferencesDTO) async {
        let d = UserDefaults.standard
        if let barcode = prefs.mobileCarrierBarcode, Code39Encoder.isValidMobileCarrier(barcode) {
            d.set(barcode, forKey: "postledger.mobileCarrierBarcode")
        }
        if let hideBank = prefs.hideBankBalance {
            d.set(hideBank, forKey: "postledger.dashboard.hideBankBalance")
        }
        if let bankID = prefs.featuredBankID {
            d.set(bankID, forKey: "postledger.dashboard.featuredBankID")
        }
        if let cashID = prefs.featuredCashID {
            d.set(cashID, forKey: "postledger.dashboard.featuredCashID")
        }
        if let devEnabled = prefs.developerModeEnabled {
            d.set(devEnabled, forKey: "postledger.developerModeEnabled")
        }
        if let notes = prefs.developerNotes {
            d.set(notes, forKey: "postledger.developerMode.ideaNotes")
        }
        if let apiEnabled = prefs.apiSyncEnabled {
            d.set(apiEnabled, forKey: "postledger.einvoice.apiSyncEnabled")
        }
        if let endpoint = prefs.apiEndpoint {
            d.set(endpoint, forKey: "postledger.einvoice.apiEndpoint")
        }

        let theme = ThemeManager.shared
        if let v = prefs.primaryHex { theme.primaryHex = v }
        if let v = prefs.useCustomButtonColor { theme.useCustomButtonColor = v }
        if let v = prefs.buttonHex { theme.buttonHex = v }
        if let v = prefs.useCustomArrowColor { theme.useCustomArrowColor = v }
        if let v = prefs.arrowHex { theme.arrowHex = v }
        if let v = prefs.useCustomBankColor { theme.useCustomBankColor = v }
        if let v = prefs.bankCardHex { theme.bankCardHex = v }
        if let v = prefs.useCustomCashColor { theme.useCustomCashColor = v }
        if let v = prefs.cashCardHex { theme.cashCardHex = v }
        if let v = prefs.useCustomChartColor { theme.useCustomChartColor = v }
        if let v = prefs.chartHex { theme.chartHex = v }

        if let enabled = prefs.reminderEnabled,
           let hour = prefs.reminderHour,
           let minute = prefs.reminderMinute {
            await ReminderManager.shared.applyRestoredPreferences(
                isEnabled: enabled,
                hour: hour,
                minute: minute
            )
        }
    }
}
