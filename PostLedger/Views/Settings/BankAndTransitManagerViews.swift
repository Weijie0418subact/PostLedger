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

    private var activeBanks: [WalletAccount] {
        wallets
            .filter { $0.walletType == .bank && $0.showsOnDashboard }
            .sorted { ($0.orderIndex, $0.createdAt) < ($1.orderIndex, $1.createdAt) }
    }

    var body: some View {
        List {
            if activeBanks.isEmpty {
                Section {
                    ContentUnavailableView(
                        "目前尚未新增銀行帳戶",
                        systemImage: "building.columns",
                        description: Text("點擊右上角「＋」新增郵局或常用銀行帳戶後，才會顯示在總覽主畫面。")
                    )
                }
            } else {
                Section("已啟用的銀行帳戶（顯示於總覽主畫面）") {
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
                                Label("刪除", systemImage: "trash")
                            }
                            .tint(.red)
                        }
                    }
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
                otherBanks: activeBanks
            )
        }
        .sheet(item: $editingBank) { bank in
            BankEditorSheet(
                existingBank: bank,
                otherBanks: activeBanks.filter { $0.id != bank.id }
            )
        }
        .alert("移除銀行帳戶", isPresented: Binding(
            get: { deletingBank != nil },
            set: { if !$0 { deletingBank = nil } }
        )) {
            Button("取消", role: .cancel) { deletingBank = nil }
            Button("僅從主畫面隱藏（保留歷史明細）") {
                if let bank = deletingBank {
                    bank.isVisibleOnDashboard = false
                    bank.isShortcutTarget = false
                    try? modelContext.save()
                }
                deletingBank = nil
            }
            Button("永久刪除帳戶與其明細", role: .destructive) {
                if let bank = deletingBank {
                    permanentlyDeleteBank(bank)
                }
                deletingBank = nil
            }
            .tint(.red)
        } message: {
            Text("您可以選擇僅隱藏「\(deletingBank?.name ?? "")」以保留歷史明細，或永久刪除該帳戶與關聯交易。")
        }
    }

    private func permanentlyDeleteBank(_ bank: WalletAccount) {
        for tx in transactions where WalletBalanceService.matches(transaction: tx, wallet: bank, allWallets: wallets) {
            modelContext.delete(tx)
        }
        modelContext.delete(bank)
        try? modelContext.save()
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

    private let suggestions = ["中華郵政", "中國信託", "永豐銀行", "國泰世華", "台新銀行", "玉山銀行", "台灣銀行"]

    init(existingBank: WalletAccount?, otherBanks: [WalletAccount]) {
        self.existingBank = existingBank
        self.otherBanks = otherBanks
        _name = State(initialValue: existingBank?.name ?? "")
        _initialBalanceText = State(initialValue: existingBank.map { String(format: "%.0f", $0.initialBalance) } ?? "0")
        _isShortcutTarget = State(initialValue: existingBank?.receivesPostShortcut ?? otherBanks.isEmpty)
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

                Section("初始餘額與捷徑設定") {
                    HStack {
                        Text("初始餘額 (NT$)")
                        TextField("0", text: $initialBalanceText)
                            .keyboardType(.decimalPad)
                            .multilineTextAlignment(.trailing)
                    }

                    Toggle("設為捷徑預設匯入帳戶（未辨識銀行時使用）", isOn: $isShortcutTarget)
                        .tint(themeManager.buttonColor)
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
        let initialBalance = Double(initialBalanceText.replacingOccurrences(of: ",", with: "")) ?? 0

        if isShortcutTarget {
            for other in otherBanks {
                other.isShortcutTarget = false
            }
        }

        if let existingBank {
            existingBank.name = trimmed
            existingBank.initialBalance = initialBalance
            existingBank.isVisibleOnDashboard = true
            existingBank.isShortcutTarget = isShortcutTarget
        } else {
            let nextOrder = (otherBanks.map(\.orderIndex).max() ?? -1) + 1
            let created = WalletAccount(
                walletType: .bank,
                name: trimmed,
                initialBalance: initialBalance,
                isVisibleOnDashboard: true,
                isShortcutTarget: isShortcutTarget,
                sortOrder: nextOrder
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
        _balanceText = State(initialValue: existingCard.map { String(format: "%.0f", $0.balance) } ?? "0")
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
                            Text(CurrencyFormatter.format(Double(balanceText) ?? 0))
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
        let balance = Double(balanceText.replacingOccurrences(of: ",", with: "")) ?? 0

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
