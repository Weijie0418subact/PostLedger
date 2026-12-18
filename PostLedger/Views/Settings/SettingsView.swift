import SwiftData
import SwiftUI
import UIKit

struct SettingsView: View {
    @Environment(ReminderManager.self) private var reminderManager
    @Environment(ThemeManager.self) private var themeManager
    @Environment(\.modelContext) private var modelContext

    @Query(sort: \WalletAccount.createdAt)
    private var wallets: [WalletAccount]

    @Query(sort: \TransitCard.sortOrder)
    private var transitCards: [TransitCard]

    @Query(sort: \SubscriptionRule.billingDay)
    private var subscriptions: [SubscriptionRule]

    @AppStorage("postledger.developerModeEnabled")
    private var developerModeEnabled: Bool = false

    @State private var currentAppIcon: AlternateAppIconOption = .from(
        alternateIconName: UIApplication.shared.alternateIconName
    )

    private var activeBankCount: Int {
        wallets.filter { $0.walletType == .bank && $0.showsOnDashboard }.count
    }

    private var activeCashCount: Int {
        wallets.filter { $0.walletType == .cash && $0.showsOnDashboard }.count
    }

    private var activeSubscriptionCount: Int {
        subscriptions.filter(\.isEnabled).count
    }

    var body: some View {
        @Bindable var reminder = reminderManager

        NavigationStack {
            Form {
                Section("資產與卡片管理") {
                    NavigationLink {
                        BankAccountManagerView()
                    } label: {
                        HStack {
                            Label("銀行帳戶管理", systemImage: "building.columns.fill")
                            Spacer()
                            Text(activeBankCount == 0 ? "無" : "\(activeBankCount) 個")
                                .foregroundStyle(.secondary)
                        }
                    }

                    NavigationLink {
                        CashWalletManagerView()
                    } label: {
                        HStack {
                            Label("現金袋管理", systemImage: "banknote.fill")
                            Spacer()
                            Text(activeCashCount == 0 ? "無" : "\(activeCashCount) 個")
                                .foregroundStyle(.secondary)
                        }
                    }

                    NavigationLink {
                        TransitCardManagerView()
                    } label: {
                        HStack {
                            Label("電子票證（悠遊卡）管理", systemImage: "creditcard.and.123")
                            Spacer()
                            Text(transitCards.isEmpty ? "無" : "\(transitCards.count) 張")
                                .foregroundStyle(.secondary)
                        }
                    }

                    NavigationLink {
                        SubscriptionManagerView()
                    } label: {
                        HStack {
                            Label("訂閱費自動帶入", systemImage: "repeat.circle.fill")
                            Spacer()
                            Text(activeSubscriptionCount == 0 ? "無" : "\(activeSubscriptionCount) 項")
                                .foregroundStyle(.secondary)
                        }
                    }
                }

                Section("外觀與分類") {
                    NavigationLink {
                        AppIconPickerView()
                    } label: {
                        HStack(spacing: 10) {
                            Label("App 圖示（替代圖標）", systemImage: "app.badge.fill")
                            Spacer()
                            Text(currentAppIcon.title)
                                .font(.caption)
                                .foregroundStyle(.secondary)
                            Image(currentAppIcon.previewAssetName)
                                .resizable()
                                .scaledToFill()
                                .frame(width: 24, height: 24)
                                .clipShape(RoundedRectangle(cornerRadius: 6, style: .continuous))
                        }
                    }

                    NavigationLink {
                        ThemeSettingsView()
                    } label: {
                        HStack {
                            Label("主題色與元件配色", systemImage: "paintpalette.fill")
                            Spacer()
                            Circle()
                                .fill(themeManager.primaryColor)
                                .frame(width: 16, height: 16)
                        }
                    }

                    NavigationLink {
                        CategoryManagerView()
                    } label: {
                        Label("消費與收入項目管理", systemImage: "square.grid.2x2.fill")
                    }

                    if developerModeEnabled {
                        NavigationLink {
                            ShortcutGuideAndTesterView()
                        } label: {
                            Label("銀行通知捷徑教學與測試（郵局／中信／永豐）", systemImage: "bolt.badge.checkmark.fill")
                        }
                    }
                }

                Section {
                    Toggle("開啟每日晚間記帳提醒", isOn: $reminder.isEnabled)
                        .tint(themeManager.buttonColor)
                        .onChange(of: reminder.isEnabled) { _, _ in
                            Task { await reminderManager.requestAndSyncSchedule() }
                        }

                    if reminder.isEnabled {
                        DatePicker(
                            "提醒時間",
                            selection: $reminder.reminderDate,
                            displayedComponents: [.hourAndMinute]
                        )
                        .onChange(of: reminder.reminderDate) { _, _ in
                            Task { await reminderManager.scheduleDailyReminder() }
                        }

                        Button("重設為預設 21:00（晚上 9 點）") {
                            Task { await reminderManager.resetToDefault9PM() }
                        }
                        .tint(themeManager.buttonColor)
                    }

                    if developerModeEnabled {
                        Button("立即發送 5 秒後測試通知") {
                            Task { await reminderManager.sendTestNotification() }
                        }
                        .tint(themeManager.buttonColor)
                    }

                    if let status = reminderManager.lastStatusMessage {
                        Text(status)
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }
                } header: {
                    Text("每日消費提醒（預設 21:00）")
                } footer: {
                    Text("每天晚上 9:00 推播提醒您輸入當日現金與銀行消費，並檢查尚未處理的載具發票。")
                }

                Section("進階與測試") {
                    NavigationLink {
                        DeveloperModeSettingsView()
                    } label: {
                        HStack {
                            Label("開發者模式", systemImage: "hammer.fill")
                            Spacer()
                            Text(developerModeEnabled ? "已開啟" : "已關閉")
                                .foregroundStyle(.secondary)
                        }
                    }
                }

                Section("關於郵袋記帳") {
                    LabeledContent("App 版本") {
                        AppVersionBadgeView(badgeTint: themeManager.primaryColor)
                    }
                }
            }
            .navigationTitle("設定")
            .onAppear {
                currentAppIcon = .from(alternateIconName: UIApplication.shared.alternateIconName)
            }
        }
    }
}

struct DeveloperModeSettingsView: View {
    @Environment(ThemeManager.self) private var themeManager

    @AppStorage("postledger.developerModeEnabled")
    private var developerModeEnabled: Bool = false

    @AppStorage("postledger.developerMode.ideaNotes")
    private var developerNotes: String = ""

    @AppStorage("postledger.einvoice.apiSyncEnabled")
    private var apiSyncEnabled: Bool = false

    @AppStorage("postledger.einvoice.apiEndpoint")
    private var apiEndpoint: String = ""

    @State private var verifyCodeInput: String = KeychainHelper.load(forKey: "einvoice.verifyCode") ?? ""
    @State private var keySavedMessage: String?
    @State private var copiedNotesBanner: Bool = false
    @State private var showClearNotesConfirm: Bool = false

    var body: some View {
        Form {
            Section {
                Toggle("開啟開發者模式（顯示測試按鈕與捷徑教學）", isOn: $developerModeEnabled)
                    .tint(themeManager.buttonColor)

                if developerModeEnabled {
                    NavigationLink {
                        ShortcutGuideAndTesterView()
                    } label: {
                        Label("銀行通知捷徑教學與測試（郵局／中信／永豐）", systemImage: "bolt.badge.checkmark.fill")
                    }

                    Button {
                        themeManager.isShowingReplaySplash = true
                    } label: {
                        Label("重播開機 Logo 載入動畫", systemImage: "play.circle.fill")
                    }
                    .tint(themeManager.buttonColor)
                }
            } header: {
                Text("測試工具與教學")
            } footer: {
                Text("關閉開發者模式會隱藏載具範例發票、5 秒測試通知與捷徑解析測試工具，讓日常介面更乾淨。")
            }

            Section {
                ZStack(alignment: .topLeading) {
                    if developerNotes.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                        Text("想到什麼新功能、UI 想法或待修項目，都可以先記在這裡（會自動儲存在本機）…")
                            .font(.subheadline)
                            .foregroundStyle(.tertiary)
                            .padding(.top, 8)
                            .padding(.leading, 4)
                            .allowsHitTesting(false)
                    }
                    TextEditor(text: $developerNotes)
                        .font(.subheadline)
                        .frame(minHeight: 160)
                }

                HStack(spacing: 12) {
                    Button {
                        let comps = Calendar.current.dateComponents([.month, .day], from: .now)
                        let stamp = String(format: "%02d/%02d", comps.month ?? 1, comps.day ?? 1)
                        if developerNotes.isEmpty {
                            developerNotes = "[\(stamp)] "
                        } else if developerNotes.hasSuffix("\n") {
                            developerNotes += "[\(stamp)] "
                        } else {
                            developerNotes += "\n[\(stamp)] "
                        }
                    } label: {
                        Label("插入日期", systemImage: "calendar.badge.plus")
                            .font(.caption.weight(.semibold))
                    }
                    .buttonStyle(.bordered)
                    .tint(themeManager.buttonColor)

                    Button {
                        UIPasteboard.general.string = developerNotes
                        copiedNotesBanner = true
                        Task { @MainActor in
                            try? await Task.sleep(for: .seconds(1.8))
                            copiedNotesBanner = false
                        }
                    } label: {
                        Label(copiedNotesBanner ? "已複製" : "複製", systemImage: copiedNotesBanner ? "checkmark" : "doc.on.doc")
                            .font(.caption.weight(.semibold))
                    }
                    .buttonStyle(.bordered)
                    .tint(copiedNotesBanner ? .green : themeManager.buttonColor)
                    .disabled(developerNotes.isEmpty)

                    Spacer()

                    Button(role: .destructive) {
                        showClearNotesConfirm = true
                    } label: {
                        Label("清空", systemImage: "trash")
                            .font(.caption.weight(.semibold))
                    }
                    .buttonStyle(.bordered)
                    .tint(.red)
                    .disabled(developerNotes.isEmpty)
                }
            } header: {
                HStack {
                    Text("開發靈感 Note（新功能備忘錄）")
                    Spacer()
                    Text("\(developerNotes.count) 字")
                        .font(.caption2.monospacedDigit())
                        .foregroundStyle(.secondary)
                }
            } footer: {
                Text("輸入內容會即時自動儲存，不會隨重新啟動或覆蓋更新遺失。")
            }

            Section {
                Toggle("啟用電子發票 API 同步功能", isOn: $apiSyncEnabled)
                    .tint(themeManager.buttonColor)

                if apiSyncEnabled {
                    TextField("自訂載具 API 網址（https://...）", text: $apiEndpoint)
                        .keyboardType(.URL)
                        .textInputAutocapitalization(.never)
                        .autocorrectionDisabled()

                    SecureField("載具驗證碼（安全存於 Keychain）", text: $verifyCodeInput)
                        .textInputAutocapitalization(.never)
                        .autocorrectionDisabled()

                    Button("儲存載具驗證碼") {
                        KeychainHelper.save(verifyCodeInput, forKey: "einvoice.verifyCode")
                        keySavedMessage = "已安全儲存至 iOS Keychain。"
                    }
                    .tint(themeManager.buttonColor)

                    if let keySavedMessage {
                        Text(keySavedMessage)
                            .font(.caption)
                            .foregroundStyle(.green)
                    }
                }
            } header: {
                Text("電子發票 API 同步（實驗功能）")
            } footer: {
                Text("財政部官方電子發票 API 僅核發給具備營業登記與 ISO 27001 認證之單位，一般個人使用「載具」分頁的 QR Code 掃描或 CSV 匯入即可。")
            }
        }
        .navigationTitle("開發者模式")
        .navigationBarTitleDisplayMode(.inline)
        .alert("確定要清空所有開發 Note？", isPresented: $showClearNotesConfirm) {
            Button("取消", role: .cancel) {}
            Button("清空", role: .destructive) {
                developerNotes = ""
            }
        } message: {
            Text("清空後將無法復原，建議可先點擊「複製」備份。")
        }
    }
}

struct ShortcutGuideAndTesterView: View {
    @Environment(\.modelContext) private var modelContext
    @Environment(ThemeManager.self) private var themeManager

    @Query(sort: \SubscriptionRule.billingDay)
    private var subscriptions: [SubscriptionRule]

    @State private var selectedBank: SupportedShortcutBank = .auto
    @State private var sampleTitle = "行動郵局通知"
    @State private var sampleBody = "您有一筆帳號***1234轉出消費扣款新臺幣150元（台灣中油加油站），時間2026/12/11 18:30。"
    @State private var parseResultText: String?
    @State private var importSuccessMessage: String?

    var body: some View {
        Form {
            Section("支援銀行與自動分流") {
                VStack(alignment: .leading, spacing: 6) {
                    Label("中華郵政（行動郵局）→ 自動入帳至「中華郵政／郵局」帳戶", systemImage: "building.columns.fill")
                    Label("中國信託（Home Bank / 中信卡）→ 自動入帳至「中國信託」帳戶", systemImage: "building.columns.fill")
                    Label("永豐銀行（行動銀行 / DAWHO 大戶）→ 自動入帳至「永豐銀行」帳戶", systemImage: "building.columns.fill")
                }
                .font(.caption)
                .foregroundStyle(.secondary)
                .padding(.vertical, 4)
            }

            Section("iOS 27 捷徑自動化設定步驟") {
                VStack(alignment: .leading, spacing: 8) {
                    stepRow(1, "在「行動郵局」、「中國信託 Home Bank」或「永豐行動銀行／DAWHO」App 中開啟帳務異動／刷卡消費推播通知。")
                    stepRow(2, "打開 iPhone 內建「捷徑」App → 切換至「自動化」分頁 → 點右上角「＋」。")
                    stepRow(3, "觸發條件選擇「收到通知時」→ App 選擇對應銀行（行動郵局／中信 Home Bank／永豐銀行／DAWHO）→ 勾選「立即執行（不須詢問）」。")
                    stepRow(4, "加入動作搜尋「郵袋記帳」，選擇「匯入銀行推播通知（郵局／中信／永豐）」。")
                    stepRow(5, "「來源銀行」可維持「自動偵測」或手動指定銀行，將觸發條件提供的「通知標題」與「通知內容」對應填入即可自動分流入帳。")
                    stepRow(6, "若尚未建立該銀行帳戶，首次自動匯入時會自動建立「中華郵政」、「中國信託」或「永豐銀行」錢包。")
                }
                .padding(.vertical, 4)
            }

            Section("URL Scheme 備援方式") {
                Text("支援自動偵測或指定 bank（post / ctbc / sinopac）：\npostledger://import-bank?bank=ctbc&title=中國信託&body=通知文字\npostledger://import-post?title=行動郵局&body=通知文字")
                    .font(.caption.monospaced())
                    .textSelection(.enabled)
            }

            Section("通知解析測試器") {
                Picker("來源銀行", selection: $selectedBank) {
                    ForEach(SupportedShortcutBank.allCases) { bank in
                        Text(bank.shortName).tag(bank)
                    }
                }
                .pickerStyle(.menu)
                .tint(themeManager.buttonColor)

                TextField("通知標題", text: $sampleTitle)
                TextEditor(text: $sampleBody)
                    .frame(minHeight: 88)
                    .font(.subheadline)

                HStack {
                    Button("測試解析結果") {
                        runParsePreview()
                    }
                    .buttonStyle(.bordered)
                    .tint(themeManager.buttonColor)

                    Spacer()

                    Button("直接匯入銀行錢包") {
                        importSampleToBank()
                    }
                    .buttonStyle(.borderedProminent)
                    .tint(themeManager.buttonColor)
                }

                if let parseResultText {
                    Text(parseResultText)
                        .font(.caption)
                        .foregroundStyle(.primary)
                }

                if let importSuccessMessage {
                    Text(importSuccessMessage)
                        .font(.caption.bold())
                        .foregroundStyle(.green)
                }
            }

            Section("常見通知測試範本") {
                Button("郵局：刷卡／台灣Pay 加油支出") {
                    selectedBank = .auto
                    sampleTitle = "行動郵局帳務異動"
                    sampleBody = "您的郵局帳戶***5678於2026/12/11 14:20台灣Pay消費扣款NT$135元，特約商店：台灣中油。"
                    runParsePreview()
                }
                Button("郵局：薪資／轉入入帳") {
                    selectedBank = .auto
                    sampleTitle = "行動郵局入帳通知"
                    sampleBody = "您有一筆金額為新臺幣 32,500 元之轉入款項（摘要：薪資發放），帳戶末碼 5678。"
                    runParsePreview()
                }
                Button("中信銀：活儲轉出（含帳戶餘額過濾）") {
                    selectedBank = .auto
                    sampleTitle = "中國信託 Home Bank"
                    sampleBody = "您尾數1234之臺幣活儲帳戶於2026/12/15 14:20轉出TWD 1,500元，帳戶餘額TWD 25,000元。"
                    runParsePreview()
                }
                Button("中信銀：刷卡消費通知（高鐵）") {
                    selectedBank = .auto
                    sampleTitle = "中國信託消費通知"
                    sampleBody = "您尾號8899的中國信託卡於12/15 18:45在台灣高鐵刷卡消費NT$900元。"
                    runParsePreview()
                }
                Button("永豐銀：帳戶轉出（含手續費0元與餘額）") {
                    selectedBank = .auto
                    sampleTitle = "永豐銀行"
                    sampleBody = "【永豐銀行】您帳號***5678於2026/12/15 15:30轉出TWD 2,000元，手續費0元，帳戶餘額TWD 30,000元。"
                    runParsePreview()
                }
                Button("永豐銀／DAWHO：入帳通知") {
                    selectedBank = .auto
                    sampleTitle = "DAWHO 通知"
                    sampleBody = "【DAWHO】您的臺幣帳戶末四碼9012於12/15 11:20入帳NT$15,000元。"
                    runParsePreview()
                }
                Button("永豐銀：刷卡消費（全聯）") {
                    selectedBank = .auto
                    sampleTitle = "永豐信用卡"
                    sampleBody = "卡號末四碼4321於2026/12/15 19:05在全聯福利中心刷卡消費TWD 486元。"
                    runParsePreview()
                }
                Button("訂閱扣款測試（12/16 扣款 260 元）") {
                    selectedBank = .auto
                    sampleTitle = "中國信託消費通知"
                    sampleBody = "您尾號8899的中國信託卡於2026/12/16 09:15刷卡消費扣款NT$260元。"
                    runParsePreview()
                }
            }
        }
        .navigationTitle("銀行通知捷徑設定")
        .navigationBarTitleDisplayMode(.inline)
    }

    private func stepRow(_ num: Int, _ text: String) -> some View {
        HStack(alignment: .top, spacing: 8) {
            Text("\(num).")
                .font(.caption.bold())
                .foregroundStyle(themeManager.primaryColor)
                .frame(width: 18, alignment: .leading)
            Text(text)
                .font(.caption)
                .foregroundStyle(.primary)
        }
    }

    private func runParsePreview() {
        importSuccessMessage = nil
        if let parsed = PostNotificationParser.parse(
            title: sampleTitle,
            body: sampleBody,
            receivedAt: .now,
            preferredBank: selectedBank
        ) {
            let matchedSub = PostNotificationParser.matchSubscription(for: parsed, rules: subscriptions)
            let subLine: String
            if let matchedSub {
                subLine = "\n訂閱比對：已符合「\(matchedSub.name) 訂閱費」（每月 \(matchedSub.billingDay) 日・\(matchedSub.categoryName)）"
            } else {
                subLine = ""
            }
            parseResultText = """
            辨識銀行：\(parsed.detectedBank.displayName)
            辨識結果：\(parsed.kind.displayName)
            金額：\(CurrencyFormatter.format(parsed.amount))
            推測分類：\(matchedSub?.categoryName ?? parsed.suggestedCategory)\(parsed.isTransport && matchedSub == nil ? "（計入交通費）" : "")
            商家／摘要：\(matchedSub.map { "\($0.name) 訂閱費" } ?? parsed.merchant)
            帳號末碼：\(parsed.accountTail ?? "未偵測")\(subLine)
            """
        } else {
            parseResultText = "無法從文字解析出金額，請確認內文包含數字金額。"
        }
    }

    private func importSampleToBank() {
        if let outcome = PostNotificationParser.importNotification(
            title: sampleTitle,
            body: sampleBody,
            receivedAt: .now,
            preferredBank: selectedBank,
            in: modelContext
        ) {
            if outcome.wasDuplicate {
                importSuccessMessage = "相同通知已在 2 分鐘內匯入過，已自動略過。"
            } else if let subName = outcome.matchedSubscriptionName {
                importSuccessMessage = "已寫入「\(outcome.record.displayWalletBadge)」並自動帶入訂閱「\(subName) 訂閱費」\(CurrencyFormatter.format(outcome.record.amount))（已標記待確認）。"
            } else {
                importSuccessMessage = "已寫入「\(outcome.record.displayWalletBadge)」：\(outcome.record.kind.displayName) \(CurrencyFormatter.format(outcome.record.amount))（\(outcome.record.categoryName)）。"
            }
        }
    }
}

struct CategoryManagerView: View {
    @Environment(\.modelContext) private var modelContext
    @Environment(ThemeManager.self) private var themeManager

    @Query(sort: \CategoryItem.sortOrder)
    private var categories: [CategoryItem]

    @State private var showAddSheet = false

    private var expenseCategories: [CategoryItem] {
        categories.filter { !$0.isIncome && !$0.archived }
    }

    private var incomeCategories: [CategoryItem] {
        categories.filter { $0.isIncome && !$0.archived }
    }

    var body: some View {
        List {
            Section("支出項目（標示「交通」者會納入每月與假1/上/假2/下統計）") {
                ForEach(expenseCategories) { item in
                    categoryRow(item)
                        .swipeActions(edge: .trailing) {
                            if !item.isSystemDefault {
                                Button(role: .destructive) {
                                    modelContext.delete(item)
                                    try? modelContext.save()
                                } label: {
                                    Label("刪除", systemImage: "trash")
                                }
                                .tint(.red)
                            }
                        }
                }
            }

            Section("收入項目") {
                ForEach(incomeCategories) { item in
                    categoryRow(item)
                        .swipeActions(edge: .trailing) {
                            if !item.isSystemDefault {
                                Button(role: .destructive) {
                                    modelContext.delete(item)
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
        .navigationTitle("消費項目管理")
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
            AddCategorySheet(nextSortOrder: (categories.map(\.sortOrder).max() ?? 50) + 1)
        }
    }

    private func categoryRow(_ item: CategoryItem) -> some View {
        HStack(spacing: 12) {
            Image(systemName: item.icon)
                .foregroundStyle(themeManager.primaryColor)
                .frame(width: 26)
            Text(item.name)
            Spacer()
            if item.isTransport {
                Text("交通")
                    .font(.caption2.bold())
                    .padding(.horizontal, 7)
                    .padding(.vertical, 2)
                    .background(Color.orange.opacity(0.15))
                    .foregroundStyle(.orange)
                    .clipShape(Capsule())
            }
        }
    }
}

private struct AddCategorySheet: View {
    @Environment(\.dismiss) private var dismiss
    @Environment(\.modelContext) private var modelContext
    @Environment(ThemeManager.self) private var themeManager

    let nextSortOrder: Int

    @State private var name = ""
    @State private var isIncome = false
    @State private var isTransport = false
    @State private var selectedIcon = "tag.fill"

    private let iconOptions = [
        "tag.fill", "fuelpump.fill", "train.side.front.car", "tram.fill",
        "bus.fill", "car.fill", "cup.and.saucer.fill", "fork.knife",
        "bolt.fill", "cart.fill", "house.fill", "gift.fill",
        "cross.case.fill", "book.fill", "gamecontroller.fill", "pawprint.fill"
    ]

    var body: some View {
        NavigationStack {
            Form {
                Section("項目設定") {
                    TextField("項目名稱（例如：夜市小吃、機車保養）", text: $name)
                    Toggle("屬於收入項目", isOn: $isIncome)
                        .tint(themeManager.buttonColor)
                    if !isIncome {
                        Toggle("計入交通費每月／季度統計", isOn: $isTransport)
                            .tint(themeManager.buttonColor)
                    }
                }

                Section("選擇圖示") {
                    LazyVGrid(columns: [GridItem(.adaptive(minimum: 48))], spacing: 10) {
                        ForEach(iconOptions, id: \.self) { icon in
                            Button {
                                selectedIcon = icon
                            } label: {
                                Image(systemName: icon)
                                    .font(.title3)
                                    .frame(width: 44, height: 44)
                                    .background(selectedIcon == icon ? themeManager.buttonColor.opacity(0.2) : Color(.tertiarySystemGroupedBackground))
                                    .foregroundStyle(selectedIcon == icon ? themeManager.buttonColor : .primary)
                                    .clipShape(RoundedRectangle(cornerRadius: 10))
                            }
                            .buttonStyle(.plain)
                        }
                    }
                    .padding(.vertical, 4)
                }
            }
            .navigationTitle("新增項目")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("取消") { dismiss() }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("新增") {
                        let trimmed = name.trimmingCharacters(in: .whitespacesAndNewlines)
                        guard !trimmed.isEmpty else { return }
                        modelContext.insert(CategoryItem(
                            name: trimmed,
                            icon: selectedIcon,
                            isIncome: isIncome,
                            isTransport: !isIncome && isTransport,
                            sortOrder: nextSortOrder,
                            isSystemDefault: false
                        ))
                        try? modelContext.save()
                        dismiss()
                    }
                    .tint(themeManager.buttonColor)
                    .disabled(name.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                }
            }
        }
    }
}
