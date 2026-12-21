import SwiftData
import SwiftUI
import UIKit

struct DashboardView: View {
    @Environment(\.modelContext) private var modelContext
    @Environment(ThemeManager.self) private var themeManager
    @Environment(ReminderManager.self) private var reminderManager

    @Query(sort: \WalletAccount.createdAt)
    private var wallets: [WalletAccount]

    @Query(sort: \TransitCard.sortOrder)
    private var transitCards: [TransitCard]

    @Query(sort: \TransactionRecord.date, order: .reverse)
    private var transactions: [TransactionRecord]

    @Query(sort: \CategoryItem.sortOrder)
    private var categories: [CategoryItem]

    @AppStorage("postledger.dashboard.hideBankBalance")
    private var hideBankBalance: Bool = false

    @AppStorage("postledger.dashboard.featuredBankID")
    private var featuredBankIDString: String = ""

    @AppStorage("postledger.dashboard.featuredCashID")
    private var featuredCashIDString: String = ""

    @State private var selectedBankID: UUID?
    @State private var selectedCashID: UUID?
    @State private var walletSwipeHapticCount: Int = 0
    @State private var editorDraft: NewTransactionTarget?
    @State private var editingTransaction: TransactionRecord?
    @State private var reconcilingWallet: WalletAccount?
    @State private var initialBalanceWallet: WalletAccount?
    @State private var initialBalanceText: String = ""
    @State private var showTransferSheet = false
    @State private var balanceEditingTransitCard: TransitCard?
    @State private var editingTransitCardInfo: TransitCard?
    @State private var showBankManagerNav = false
    @State private var showCashManagerNav = false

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

    private var pendingReviewRecords: [TransactionRecord] {
        transactions.filter(\.needsReview)
    }

    private var todayTransactions: [TransactionRecord] {
        transactions.filter { $0.isVisibleInLedger && Calendar.current.isDateInToday($0.date) }
    }

    private var totalAssetsSummary: TotalAssetsSummary {
        WalletBalanceService.totalAssets(
            wallets: wallets,
            transitCards: transitCards,
            transactions: transactions
        )
    }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(spacing: 16) {
                    // 1. 總資產 Hero Card (最上方)
                    totalAssetsCard

                    if !pendingReviewRecords.isEmpty {
                        pendingReviewBanner
                    }

                    // 2. 銀行錢包區塊（多間銀行時可左右滑動切換）
                    if !activeBanks.isEmpty {
                        swipeableWalletSection(
                            wallets: activeBanks,
                            accent: themeManager.bankCardColor,
                            selectedID: $selectedBankID
                        )
                    }

                    // 3. 現金錢包區塊（多現金袋時可左右滑動切換，如鈔票袋／零錢袋）
                    if !activeCashWallets.isEmpty {
                        swipeableWalletSection(
                            wallets: activeCashWallets,
                            accent: themeManager.cashCardColor,
                            selectedID: $selectedCashID
                        )
                    }

                    // 4. 悠遊卡／電子票證區塊 (放在現金下方，於設定新增後才顯示)
                    if !transitCards.isEmpty {
                        transitCardsSection
                    }

                    // 5. 兩錢包互轉（至少有兩個錢包時顯示）
                    if activeWallets.count >= 2 {
                        transferCard
                    }

                    // 6. 今日消費與異動
                    todaySection
                }
                .padding()
            }
            .background(Color(.systemGroupedBackground))
            .navigationTitle("郵袋記帳")
            .toolbar {
                ToolbarItem(placement: .primaryAction) {
                    Menu {
                        ForEach(activeCashWallets) { cash in
                            Button {
                                editorDraft = NewTransactionTarget(wallet: cash)
                            } label: {
                                Label("記一筆「\(cash.name)」", systemImage: "banknote")
                            }
                        }
                        ForEach(activeBanks) { bank in
                            Button {
                                editorDraft = NewTransactionTarget(wallet: bank)
                            } label: {
                                Label("記一筆「\(bank.name)」", systemImage: "building.columns")
                            }
                        }
                        if activeWallets.count >= 2 {
                            Divider()
                            Button {
                                showTransferSheet = true
                            } label: {
                                Label("提款／錢包互轉", systemImage: "arrow.left.arrow.right")
                            }
                        }
                    } label: {
                        Image(systemName: "plus.circle.fill")
                            .font(.title3)
                            .foregroundStyle(themeManager.buttonColor)
                    }
                }
            }
            .navigationDestination(isPresented: $showBankManagerNav) {
                BankAccountManagerView()
            }
            .navigationDestination(isPresented: $showCashManagerNav) {
                CashWalletManagerView()
            }
            .onAppear {
                syncWalletCarouselSelections()
            }
            .onChange(of: activeBanks.map(\.id)) { _, _ in
                syncWalletCarouselSelections()
            }
            .onChange(of: activeCashWallets.map(\.id)) { _, _ in
                syncWalletCarouselSelections()
            }
            .onChange(of: selectedBankID) { oldID, newID in
                if let newID { featuredBankIDString = newID.uuidString }
                if let oldID, let newID, oldID != newID,
                   activeBanks.contains(where: { $0.id == oldID }) {
                    walletSwipeHapticCount += 1
                }
            }
            .onChange(of: selectedCashID) { oldID, newID in
                if let newID { featuredCashIDString = newID.uuidString }
                if let oldID, let newID, oldID != newID,
                   activeCashWallets.contains(where: { $0.id == oldID }) {
                    walletSwipeHapticCount += 1
                }
            }
            .sensoryFeedback(.selection, trigger: walletSwipeHapticCount)
            .sheet(item: $editorDraft) { target in
                TransactionEditorView(initialWalletAccount: target.wallet)
            }
            .sheet(item: $editingTransaction) { record in
                TransactionEditorView(existingTransaction: record)
            }
            .sheet(item: $reconcilingWallet) { wallet in
                ReconciliationSheet(
                    wallet: wallet,
                    currentBookBalance: WalletBalanceService.balance(
                        for: wallet,
                        transactions: transactions,
                        allWallets: wallets
                    )
                )
            }
            .sheet(isPresented: $showTransferSheet) {
                WalletTransferSheet(availableWallets: activeWallets)
            }
            .sheet(item: $balanceEditingTransitCard) { card in
                TransitCardBalanceSheet(card: card)
            }
            .sheet(item: $editingTransitCardInfo) { card in
                TransitCardEditorSheet(existingCard: card, nextSortOrder: card.sortOrder)
            }
            .alert("設定初始餘額", isPresented: Binding(
                get: { initialBalanceWallet != nil },
                set: { if !$0 { initialBalanceWallet = nil } }
            )) {
                TextField("目前起始餘額（元）", text: $initialBalanceText)
                    .keyboardType(.decimalPad)
                Button("取消", role: .cancel) { initialBalanceWallet = nil }
                Button("儲存") {
                    if let wallet = initialBalanceWallet,
                       let value = CurrencyFormatter.parseAmount(initialBalanceText) {
                        wallet.initialBalance = value
                        try? modelContext.save()
                    }
                    initialBalanceWallet = nil
                }
            } message: {
                Text("設定「\(initialBalanceWallet?.name ?? "")」開始使用本 App 時的基準餘額。")
            }
        }
    }

    private var totalAssetsCard: some View {
        let summary = totalAssetsSummary
        let displayedTotal = hideBankBalance ? (summary.cashTotal + summary.transitTotal) : summary.total

        return VStack(alignment: .leading, spacing: 14) {
            HStack {
                Label(
                    hideBankBalance ? "總資產 (不含銀行資產)" : "總資產",
                    systemImage: "chart.line.uptrend.xyaxis.circle.fill"
                )
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(.white.opacity(0.92))
                Spacer()
                Text(
                    hideBankBalance
                    ? "\(activeCashWallets.count) 現金袋・\(transitCards.count) 票證（已隱藏銀行）"
                    : "含 \(activeBanks.count) 銀行・\(activeCashWallets.count) 現金袋・\(transitCards.count) 票證"
                )
                    .font(.caption2.weight(.medium))
                    .foregroundStyle(.white.opacity(0.8))
            }

            Text(CurrencyFormatter.format(displayedTotal))
                .font(.system(size: 34, weight: .bold, design: .rounded))
                .foregroundStyle(.white)
                .contentTransition(.numericText())

            HStack(spacing: 12) {
                assetMiniColumn(
                    title: "銀行合計",
                    text: hideBankBalance ? "已隱藏" : CurrencyFormatter.format(summary.bankTotal)
                )
                Divider()
                    .background(Color.white.opacity(0.3))
                    .frame(height: 26)
                assetMiniColumn(title: "現金餘額", text: CurrencyFormatter.format(summary.cashTotal))
                Divider()
                    .background(Color.white.opacity(0.3))
                    .frame(height: 26)
                assetMiniColumn(title: "電子票證", text: CurrencyFormatter.format(summary.transitTotal))
            }
        }
        .padding()
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(
            LinearGradient(
                colors: [themeManager.primaryColor, themeManager.primaryColor.opacity(0.78)],
                startPoint: .topLeading,
                endPoint: .bottomTrailing
            )
        )
        .clipShape(RoundedRectangle(cornerRadius: 20))
        .shadow(color: themeManager.primaryColor.opacity(0.22), radius: 10, y: 4)
    }

    private func assetMiniColumn(title: String, text: String) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(title)
                .font(.caption2)
                .foregroundStyle(.white.opacity(0.8))
            Text(text)
                .font(.caption.weight(.bold).monospacedDigit())
                .foregroundStyle(.white)
                .lineLimit(1)
                .minimumScaleFactor(0.75)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private var pendingReviewBanner: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack {
                Label("有 \(pendingReviewRecords.count) 筆銀行／訂閱扣款待確認", systemImage: "bell.badge.fill")
                    .font(.subheadline.bold())
                    .foregroundStyle(.orange)
                Spacer()
            }
            if let first = pendingReviewRecords.first {
                let maskPendingBank = (hideBankBalance && first.walletType == .bank)
                Button {
                    editingTransaction = first
                } label: {
                    HStack {
                        VStack(alignment: .leading, spacing: 2) {
                            Text("\(first.merchant) ・ \(first.categoryName)")
                                .font(.subheadline.weight(.medium))
                            Text(maskPendingBank ? "已隱藏銀行通知明細，點擊進入核對" : (first.rawNotificationText ?? first.note))
                                .font(.caption)
                                .foregroundStyle(.secondary)
                                .lineLimit(1)
                            Text("\(first.displayWalletBadge) ・ \(first.date.formatted(date: .numeric, time: .shortened))")
                                .font(.caption2)
                                .foregroundStyle(.tertiary)
                        }
                        Spacer()
                        Text(maskPendingBank ? "NT$ ••••" : CurrencyFormatter.format(first.signedImpact, showSign: true))
                            .font(.subheadline.bold())
                        Image(systemName: "chevron.right")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }
                    .padding(10)
                    .background(Color(.secondarySystemGroupedBackground))
                    .clipShape(RoundedRectangle(cornerRadius: 10))
                }
                .buttonStyle(.plain)
            }
        }
        .padding()
        .background(Color.orange.opacity(0.12))
        .clipShape(RoundedRectangle(cornerRadius: 16))
    }

    private func syncWalletCarouselSelections() {
        if selectedBankID == nil || !activeBanks.contains(where: { $0.id == selectedBankID }) {
            if let saved = UUID(uuidString: featuredBankIDString),
               activeBanks.contains(where: { $0.id == saved }) {
                selectedBankID = saved
            } else {
                selectedBankID = activeBanks.min(by: { $0.createdAt < $1.createdAt })?.id
            }
        }

        if selectedCashID == nil || !activeCashWallets.contains(where: { $0.id == selectedCashID }) {
            if let saved = UUID(uuidString: featuredCashIDString),
               activeCashWallets.contains(where: { $0.id == saved }) {
                selectedCashID = saved
            } else {
                selectedCashID = activeCashWallets.first?.id
            }
        }
    }

    @ViewBuilder
    private func swipeableWalletSection(
        wallets groupWallets: [WalletAccount],
        accent: Color,
        selectedID: Binding<UUID?>
    ) -> some View {
        if groupWallets.count <= 1, let single = groupWallets.first {
            walletCard(
                for: single,
                accent: accent,
                siblingWallets: groupWallets,
                cardIndex: 1,
                onSelectSibling: { _ in }
            )
        } else {
            let currentID = selectedID.wrappedValue ?? groupWallets.first?.id
            VStack(spacing: 8) {
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 12) {
                        ForEach(Array(groupWallets.enumerated()), id: \.element.id) { idx, wallet in
                            walletCard(
                                for: wallet,
                                accent: accent,
                                siblingWallets: groupWallets,
                                cardIndex: idx + 1,
                                onSelectSibling: { target in
                                    withAnimation(.snappy(duration: 0.28)) {
                                        selectedID.wrappedValue = target.id
                                    }
                                }
                            )
                            .containerRelativeFrame(.horizontal)
                            .id(wallet.id)
                        }
                    }
                    .scrollTargetLayout()
                }
                .scrollTargetBehavior(.viewAligned)
                .scrollPosition(id: selectedID)
                .scrollClipDisabled()

                HStack(spacing: 6) {
                    ForEach(groupWallets) { wallet in
                        let isCurrent = (wallet.id == currentID)
                        Button {
                            withAnimation(.snappy(duration: 0.28)) {
                                selectedID.wrappedValue = wallet.id
                            }
                        } label: {
                            Capsule()
                                .fill(isCurrent ? accent : Color.secondary.opacity(0.32))
                                .frame(width: isCurrent ? 18 : 6, height: 6)
                        }
                        .buttonStyle(.plain)
                        .accessibilityLabel("切換至 \(wallet.name)")
                    }
                }
                .animation(.snappy(duration: 0.22), value: currentID)
            }
        }
    }

    private func walletCard(
        for wallet: WalletAccount,
        accent: Color,
        siblingWallets: [WalletAccount],
        cardIndex: Int,
        onSelectSibling: @escaping (WalletAccount) -> Void
    ) -> some View {
        let stats = WalletBalanceService.summary(
            for: wallet,
            transactions: transactions,
            allWallets: wallets
        )
        let isMasked = (wallet.walletType == .bank && hideBankBalance)

        return VStack(alignment: .leading, spacing: 14) {
            HStack {
                Label(wallet.name, systemImage: wallet.walletType.iconName)
                    .font(.headline)
                    .foregroundStyle(accent)
                Spacer()
                if siblingWallets.count > 1 {
                    Text("\(cardIndex)/\(siblingWallets.count) ・ 左右滑動")
                        .font(.caption2.weight(.semibold))
                        .padding(.horizontal, 8)
                        .padding(.vertical, 4)
                        .background(accent.opacity(0.12))
                        .foregroundStyle(accent)
                        .clipShape(Capsule())
                } else if wallet.walletType == .bank {
                    Text(wallet.receivesPostShortcut ? "捷徑預設＋手動" : "銀行帳戶")
                        .font(.caption2.weight(.semibold))
                        .padding(.horizontal, 8)
                        .padding(.vertical, 4)
                        .background(accent.opacity(0.12))
                        .foregroundStyle(accent)
                        .clipShape(Capsule())
                } else {
                    Text("獨立現金袋")
                        .font(.caption2.weight(.semibold))
                        .padding(.horizontal, 8)
                        .padding(.vertical, 4)
                        .background(accent.opacity(0.12))
                        .foregroundStyle(accent)
                        .clipShape(Capsule())
                }
            }

            VStack(alignment: .leading, spacing: 4) {
                HStack(spacing: 6) {
                    Text("目前帳面餘額")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                    if wallet.walletType == .bank {
                        Button {
                            withAnimation(.easeInOut(duration: 0.2)) {
                                hideBankBalance.toggle()
                            }
                        } label: {
                            Image(systemName: hideBankBalance ? "eye.slash.fill" : "eye.fill")
                                .font(.caption)
                                .foregroundStyle(.secondary)
                        }
                        .buttonStyle(.plain)
                        .accessibilityLabel(hideBankBalance ? "顯示銀行餘額" : "隱藏銀行餘額")
                    }
                }
                Text(isMasked ? "NT$ ••••••" : CurrencyFormatter.format(stats.currentBalance))
                    .font(.system(size: 30, weight: .bold, design: .rounded))
                    .contentTransition(.numericText())
            }

            HStack(spacing: 16) {
                VStack(alignment: .leading, spacing: 2) {
                    Text("本月收入")
                        .font(.caption2)
                        .foregroundStyle(.secondary)
                    Text(isMasked ? "••••" : CurrencyFormatter.format(stats.monthlyIncome))
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(.green)
                }
                Divider().frame(height: 26)
                VStack(alignment: .leading, spacing: 2) {
                    Text("本月支出")
                        .font(.caption2)
                        .foregroundStyle(.secondary)
                    Text(isMasked ? "••••" : CurrencyFormatter.format(stats.monthlyExpense))
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(.red)
                }
                Divider().frame(height: 26)
                VStack(alignment: .leading, spacing: 2) {
                    Text("累計校正")
                        .font(.caption2)
                        .foregroundStyle(.secondary)
                    Text(isMasked ? "••••" : CurrencyFormatter.format(stats.totalReconciliationAdjustment, showSign: true))
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(.secondary)
                }
            }

            if let lastReconciled = wallet.lastReconciledAt {
                Text("上次餘額校正：\(lastReconciled.formatted(date: .abbreviated, time: .shortened))")
                    .font(.caption2)
                    .foregroundStyle(.secondary)
            }

            HStack(spacing: 10) {
                Button {
                    editorDraft = NewTransactionTarget(wallet: wallet)
                } label: {
                    Label("記一筆", systemImage: "plus")
                        .font(.subheadline.weight(.semibold))
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 9)
                }
                .buttonStyle(.borderedProminent)
                .tint(themeManager.useCustomButtonColor ? themeManager.buttonColor : accent)

                Button {
                    reconcilingWallet = wallet
                } label: {
                    Label("餘額校正", systemImage: "slider.horizontal.3")
                        .font(.subheadline.weight(.semibold))
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 9)
                }
                .buttonStyle(.bordered)
                .tint(themeManager.useCustomButtonColor ? themeManager.buttonColor : accent)

                Menu {
                    if siblingWallets.count > 1 {
                        Section(wallet.walletType == .bank ? "快速切換銀行" : "快速切換現金袋") {
                            ForEach(siblingWallets) { sibling in
                                Button {
                                    onSelectSibling(sibling)
                                } label: {
                                    if sibling.id == wallet.id {
                                        Label(sibling.name, systemImage: "checkmark")
                                    } else {
                                        Text(sibling.name)
                                    }
                                }
                            }
                        }
                    }
                    Button {
                        initialBalanceText = CurrencyFormatter.editableString(wallet.initialBalance)
                        initialBalanceWallet = wallet
                    } label: {
                        Label("設定「\(wallet.name)」初始餘額", systemImage: "slider.horizontal.2.square")
                    }
                    Button {
                        if wallet.walletType == .bank {
                            showBankManagerNav = true
                        } else {
                            showCashManagerNav = true
                        }
                    } label: {
                        Label(
                            wallet.walletType == .bank ? "管理／新增銀行帳戶" : "管理／新增現金袋",
                            systemImage: "plus.square.on.square"
                        )
                    }
                } label: {
                    Image(systemName: "gearshape")
                        .font(.subheadline)
                        .padding(.vertical, 9)
                        .padding(.horizontal, 6)
                }
                .buttonStyle(.bordered)
                .tint(accent)
                .accessibilityLabel("錢包切換與設定")
            }
        }
        .padding()
        .background(Color(.secondarySystemGroupedBackground))
        .clipShape(RoundedRectangle(cornerRadius: 18))
        .shadow(color: .black.opacity(0.04), radius: 8, y: 2)
    }

    private var transitCardsSection: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack {
                Label("電子票證", systemImage: "creditcard.and.123")
                    .font(.headline)
                Spacer()
                NavigationLink {
                    TransitCardsOverviewView()
                } label: {
                    HStack(spacing: 3) {
                        Text("共 \(transitCards.count) 張・合計 \(CurrencyFormatter.format(totalAssetsSummary.transitTotal))")
                        Image(systemName: "chevron.right")
                    }
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(themeManager.arrowColor)
                }
                .buttonStyle(.plain)
            }

            DashboardTransitCarouselView(
                cards: transitCards,
                onTapBalanceEdit: { card in
                    balanceEditingTransitCard = card
                },
                onTapEditInfo: { card in
                    editingTransitCardInfo = card
                }
            )
        }
    }

    private var transferCard: some View {
        Button {
            showTransferSheet = true
        } label: {
            HStack(spacing: 12) {
                Image(systemName: "arrow.left.arrow.right.circle.fill")
                    .font(.title2)
                    .foregroundStyle(themeManager.buttonColor)
                VStack(alignment: .leading, spacing: 2) {
                    Text("提款／錢包互轉")
                        .font(.subheadline.weight(.semibold))
                    Text("同步調整錢包餘額，僅手續費計入收支明細（預設 NT$ 5）")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
                Spacer()
                Image(systemName: "chevron.right")
                    .font(.caption)
                    .foregroundStyle(themeManager.arrowColor)
            }
            .padding()
            .background(Color(.secondarySystemGroupedBackground))
            .clipShape(RoundedRectangle(cornerRadius: 16))
        }
        .buttonStyle(.plain)
    }

    private var todaySection: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack {
                Text("今日消費與異動")
                    .font(.headline)
                Spacer()
                Text("\(todayTransactions.count) 筆")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }

            if todayTransactions.isEmpty {
                VStack(spacing: 8) {
                    Image(systemName: "moon.zzz")
                        .font(.title2)
                        .foregroundStyle(.secondary)
                    Text("今天尚未新增任何紀錄")
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                    Text(
                        reminderManager.isEnabled
                        ? "每日 \(reminderManager.formattedTime) 會推播提醒您核對本日收支"
                        : "可於「設定」開啟每日記帳推播提醒"
                    )
                    .font(.caption)
                    .foregroundStyle(.tertiary)
                }
                .frame(maxWidth: .infinity)
                .padding(.vertical, 24)
                .background(Color(.secondarySystemGroupedBackground))
                .clipShape(RoundedRectangle(cornerRadius: 16))
            } else {
                VStack(spacing: 0) {
                    ForEach(todayTransactions) { record in
                        Button {
                            editingTransaction = record
                        } label: {
                            TransactionRowView(record: record, maskBankSensitiveDetails: hideBankBalance)
                                .padding(.horizontal)
                                .padding(.vertical, 10)
                        }
                        .buttonStyle(.plain)
                        if record.id != todayTransactions.last?.id {
                            Divider().padding(.leading, 56)
                        }
                    }
                }
                .background(Color(.secondarySystemGroupedBackground))
                .clipShape(RoundedRectangle(cornerRadius: 16))
            }
        }
    }
}

private struct NewTransactionTarget: Identifiable {
    var id: UUID { wallet.id }
    let wallet: WalletAccount
}

struct TransitCardArtworkView: View {
    let customImageData: Data?
    var presetStyle: TransitCardPresetStyle = .oceanMetro

    var body: some View {
        Group {
            if let data = customImageData, let uiImage = UIImage(data: data) {
                Image(uiImage: uiImage)
                    .resizable()
                    .scaledToFill()
            } else {
                Image(presetStyle.assetName)
                    .resizable()
                    .scaledToFill()
            }
        }
    }
}

/// iOS 27 Apple Pay–style swipeable 3D card carousel for quick real-time transit card balance preview on Dashboard.
private struct DashboardTransitCarouselView: View {
    let cards: [TransitCard]
    let onTapBalanceEdit: (TransitCard) -> Void
    let onTapEditInfo: (TransitCard) -> Void

    @State private var selectedCardID: UUID?
    @State private var cardSwipeHapticCount: Int = 0
    @State private var containerWidth: CGFloat = 0

    private var activeIndex: Int {
        if let id = selectedCardID,
           let idx = cards.firstIndex(where: { $0.id == id }) {
            return idx
        }
        return 0
    }

    private var activeCard: TransitCard? {
        guard !cards.isEmpty else { return nil }
        return cards[min(activeIndex, cards.count - 1)]
    }

    var body: some View {
        let stageWidth = containerWidth > 0 ? containerWidth : 340
        let cardWidth = min(stageWidth * 0.68, 240)
        let cardHeight = cardWidth / 1.585
        let horizontalInset = max(0, (stageWidth - cardWidth) / 2)
        let cardSpacing: CGFloat = 12

        VStack(spacing: 12) {
            // Top centered "票證類型-卡片名稱" + real-time balance (Apple Pay iOS 27 style)
            if let activeCard {
                VStack(spacing: 4) {
                    Button {
                        onTapEditInfo(activeCard)
                    } label: {
                        HStack(spacing: 5) {
                            Text(activeCard.displayTitle)
                                .font(.subheadline.weight(.semibold))
                                .foregroundStyle(.white.opacity(0.90))
                            Image(systemName: "pencil")
                                .font(.caption2.weight(.semibold))
                                .foregroundStyle(.white.opacity(0.55))
                        }
                        .lineLimit(1)
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel("編輯卡片名稱：\(activeCard.displayTitle)")

                    if !activeCard.secondaryNote.isEmpty {
                        Text(activeCard.secondaryNote)
                            .font(.caption2.monospaced())
                            .foregroundStyle(.white.opacity(0.60))
                            .lineLimit(1)
                    }

                    Text(CurrencyFormatter.format(activeCard.balance))
                        .font(.system(size: 32, weight: .bold, design: .rounded))
                        .foregroundStyle(.white)
                        .contentTransition(.numericText())
                        .animation(.snappy(duration: 0.22), value: activeCard.id)
                        .animation(.snappy(duration: 0.22), value: activeCard.balance)
                }
                .padding(.top, 16)
                .padding(.horizontal, 14)
            }

            // Center swipeable overlapping 3D card stack
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: cardSpacing) {
                    ForEach(Array(cards.enumerated()), id: \.element.id) { index, card in
                        let isSelected = (card.id == activeCard?.id)
                        let distance = abs(index - activeIndex)
                        let capturedCardW = cardWidth
                        let capturedStageW = stageWidth
                        let capturedSpacing = cardSpacing

                        TransitCarouselCardFace(
                            card: card,
                            width: cardWidth,
                            height: cardHeight,
                            isSelected: isSelected
                        )
                        .contentShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
                        .onTapGesture {
                            if isSelected {
                                onTapBalanceEdit(card)
                            } else {
                                withAnimation(.spring(response: 0.36, dampingFraction: 0.84)) {
                                    selectedCardID = card.id
                                }
                            }
                        }
                        .visualEffect { content, proxy in
                            let viewportWidth = proxy.bounds(of: .scrollView)?.width ?? capturedStageW
                            let viewportCenter = viewportWidth / 2
                            let midX = proxy.frame(in: .scrollView).midX
                            let step = max(capturedCardW + capturedSpacing, 1)
                            let rawProgress = (midX - viewportCenter) / step
                            let clamped = max(-2.0, min(2.0, rawProgress))
                            let absP = abs(clamped)

                            let scale: CGFloat = max(0.76, 1.0 - 0.17 * absP)
                            let pullX: CGFloat = -clamped * (capturedCardW * 0.40)
                            let opacity: Double = max(0.32, 1.0 - 0.42 * Double(absP))

                            return content
                                .scaleEffect(scale)
                                .opacity(opacity)
                                .rotation3DEffect(
                                    .degrees(Double(-clamped * 10.0)),
                                    axis: (x: 0, y: 1, z: 0),
                                    perspective: 0.45
                                )
                                .offset(x: pullX)
                        }
                        .zIndex(100.0 - Double(distance))
                        .id(card.id)
                    }
                }
                .scrollTargetLayout()
                .padding(.vertical, 8)
            }
            .contentMargins(.horizontal, horizontalInset, for: .scrollContent)
            .scrollTargetBehavior(.viewAligned)
            .scrollPosition(id: $selectedCardID)
            .frame(height: cardHeight + 24)

            // Bottom indicator dots + quick actions
            HStack(spacing: 10) {
                if let activeCard {
                    Button {
                        onTapBalanceEdit(activeCard)
                    } label: {
                        Label("更新餘額", systemImage: "pencil.and.outline")
                            .font(.caption.weight(.semibold))
                            .padding(.horizontal, 11)
                            .padding(.vertical, 6)
                            .background(.white.opacity(0.14))
                            .foregroundStyle(.white)
                            .clipShape(Capsule())
                    }
                    .buttonStyle(.plain)
                }

                Spacer()

                if cards.count > 1 {
                    HStack(spacing: 6) {
                        ForEach(cards, id: \.id) { card in
                            let isCurrent = (card.id == activeCard?.id)
                            Button {
                                withAnimation(.spring(response: 0.36, dampingFraction: 0.84)) {
                                    selectedCardID = card.id
                                }
                            } label: {
                                Capsule()
                                    .fill(isCurrent ? Color.white : Color.white.opacity(0.32))
                                    .frame(width: isCurrent ? 16 : 6, height: 6)
                            }
                            .buttonStyle(.plain)
                            .accessibilityLabel("切換至 \(card.displayTitle)")
                        }
                    }
                    .animation(.snappy(duration: 0.22), value: activeCard?.id)
                }

                Spacer()

                NavigationLink {
                    TransitCardsOverviewView()
                } label: {
                    HStack(spacing: 3) {
                        Text("管理全部")
                        Image(systemName: "chevron.right")
                    }
                    .font(.caption.weight(.semibold))
                    .padding(.horizontal, 11)
                    .padding(.vertical, 6)
                    .background(.white.opacity(0.14))
                    .foregroundStyle(.white)
                    .clipShape(Capsule())
                }
                .buttonStyle(.plain)
            }
            .padding(.horizontal, 14)
            .padding(.bottom, 14)
        }
        .frame(maxWidth: .infinity)
        .background(
            LinearGradient(
                colors: [
                    Color(red: 0.09, green: 0.10, blue: 0.13),
                    Color(red: 0.13, green: 0.14, blue: 0.18)
                ],
                startPoint: .top,
                endPoint: .bottom
            )
        )
        .clipShape(RoundedRectangle(cornerRadius: 22, style: .continuous))
        .shadow(color: .black.opacity(0.16), radius: 12, y: 5)
        .onGeometryChange(for: CGFloat.self) { proxy in
            proxy.size.width
        } action: { newWidth in
            if abs(newWidth - containerWidth) > 1 {
                containerWidth = newWidth
            }
        }
        .onAppear {
            syncSelectionIfNeeded()
        }
        .onChange(of: cards.map(\.id)) { _, _ in
            syncSelectionIfNeeded()
        }
        .onChange(of: selectedCardID) { oldID, newID in
            if let oldID, let newID, oldID != newID,
               cards.contains(where: { $0.id == oldID }) {
                cardSwipeHapticCount += 1
            }
        }
        .sensoryFeedback(.selection, trigger: cardSwipeHapticCount)
    }

    private func syncSelectionIfNeeded() {
        if let id = selectedCardID, cards.contains(where: { $0.id == id }) {
            return
        }
        // Default to the highest-balance card on first open (consistent with prior behavior), then keep user's swipe position.
        let topCard = cards.max { lhs, rhs in
            if lhs.balance == rhs.balance {
                return lhs.sortOrder > rhs.sortOrder
            }
            return lhs.balance < rhs.balance
        }
        selectedCardID = topCard?.id ?? cards.first?.id
    }
}

private struct TransitCarouselCardFace: View {
    let card: TransitCard
    let width: CGFloat
    let height: CGFloat
    let isSelected: Bool

    var body: some View {
        ZStack(alignment: .bottomLeading) {
            TransitCardArtworkView(
                customImageData: card.customCardImageData,
                presetStyle: card.presetStyle
            )
            .frame(width: width, height: height)
            .clipped()

            LinearGradient(
                colors: [.black.opacity(0.08), .black.opacity(0.24), .black.opacity(0.72)],
                startPoint: .top,
                endPoint: .bottom
            )

            if !isSelected {
                Color.black.opacity(0.22)
            }

            VStack(alignment: .leading, spacing: 2) {
                HStack {
                    Image(systemName: "wave.3.right")
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(.white.opacity(0.82))
                        .shadow(color: .black.opacity(0.45), radius: 2, y: 1)
                    Spacer()
                    if !card.secondaryNote.isEmpty {
                        Text(card.secondaryNote)
                            .font(.caption2.monospaced())
                            .foregroundStyle(.white.opacity(0.90))
                            .padding(.horizontal, 6)
                            .padding(.vertical, 2)
                            .background(.black.opacity(0.36))
                            .clipShape(Capsule())
                            .lineLimit(1)
                    }
                }

                Spacer()

                HStack(alignment: .center, spacing: 6) {
                    Text(card.displayTitle)
                        .font(.caption.weight(.bold))
                        .foregroundStyle(.white)
                        .padding(.horizontal, 8)
                        .padding(.vertical, 4)
                        .background(.black.opacity(0.44))
                        .clipShape(Capsule())
                        .lineLimit(1)
                    Spacer(minLength: 4)
                    Text(CurrencyFormatter.format(card.balance))
                        .font(.caption.weight(.bold).monospacedDigit())
                        .foregroundStyle(.white)
                        .padding(.horizontal, 8)
                        .padding(.vertical, 4)
                        .background(.black.opacity(0.44))
                        .clipShape(Capsule())
                        .lineLimit(1)
                }
            }
            .padding(10)
        }
        .frame(width: width, height: height)
        .clipShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: 16, style: .continuous)
                .stroke(.white.opacity(isSelected ? 0.28 : 0.10), lineWidth: 1)
        )
        .shadow(color: .black.opacity(isSelected ? 0.35 : 0.14), radius: isSelected ? 12 : 4, y: isSelected ? 6 : 2)
    }
}

/// Dedicated overview page showing all electronic transit cards when tapping the top card on Dashboard.
struct TransitCardsOverviewView: View {
    @Environment(ThemeManager.self) private var themeManager

    @Query(sort: \TransitCard.sortOrder)
    private var transitCards: [TransitCard]

    @State private var balanceEditingCard: TransitCard?
    @State private var artworkEditingCard: TransitCard?
    @State private var showAddSheet = false

    private var sortedCards: [TransitCard] {
        transitCards.sorted { lhs, rhs in
            if lhs.balance == rhs.balance {
                return lhs.sortOrder < rhs.sortOrder
            }
            return lhs.balance > rhs.balance
        }
    }

    private var totalBalance: Double {
        transitCards.reduce(0.0) { $0 + $1.balance }
    }

    var body: some View {
        ScrollView {
            VStack(spacing: 16) {
                VStack(alignment: .leading, spacing: 6) {
                    HStack {
                        Label("電子票證總餘額", systemImage: "creditcard.and.123")
                            .font(.subheadline.weight(.semibold))
                            .foregroundStyle(.white.opacity(0.9))
                        Spacer()
                        Text("共 \(transitCards.count) 張")
                            .font(.caption.weight(.semibold))
                            .foregroundStyle(.white.opacity(0.85))
                    }

                    Text(CurrencyFormatter.format(totalBalance))
                        .font(.system(size: 32, weight: .bold, design: .rounded))
                        .foregroundStyle(.white)
                        .contentTransition(.numericText())
                }
                .padding()
                .frame(maxWidth: .infinity, alignment: .leading)
                .background(
                    LinearGradient(
                        colors: [themeManager.primaryColor, themeManager.primaryColor.opacity(0.78)],
                        startPoint: .topLeading,
                        endPoint: .bottomTrailing
                    )
                )
                .clipShape(RoundedRectangle(cornerRadius: 18))

                if sortedCards.isEmpty {
                    ContentUnavailableView(
                        "尚未新增電子票證",
                        systemImage: "creditcard.and.123",
                        description: Text("點擊右上角「＋」新增悠遊卡、一卡通等票證。")
                    )
                    .padding(.top, 24)
                } else {
                    ForEach(sortedCards) { card in
                        TransitCardOverviewRow(
                            card: card,
                            onUpdateBalance: { balanceEditingCard = card },
                            onEditCard: { artworkEditingCard = card }
                        )
                    }
                }
            }
            .padding()
        }
        .background(Color(.systemGroupedBackground))
        .navigationTitle("電子票證總覽")
        .navigationBarTitleDisplayMode(.inline)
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
        .sheet(item: $balanceEditingCard) { card in
            TransitCardBalanceSheet(card: card)
        }
        .sheet(item: $artworkEditingCard) { card in
            TransitCardEditorSheet(existingCard: card, nextSortOrder: card.sortOrder)
        }
        .sheet(isPresented: $showAddSheet) {
            TransitCardEditorSheet(existingCard: nil, nextSortOrder: (transitCards.map(\.sortOrder).max() ?? -1) + 1)
        }
    }
}

private struct TransitCardOverviewRow: View {
    let card: TransitCard
    let onUpdateBalance: () -> Void
    let onEditCard: () -> Void

    var body: some View {
        ZStack(alignment: .bottomLeading) {
            TransitCardArtworkView(
                customImageData: card.customCardImageData,
                presetStyle: card.presetStyle
            )
            .frame(maxWidth: .infinity)
            .frame(height: 164)
            .clipped()

            LinearGradient(
                colors: [.clear, .black.opacity(0.38), .black.opacity(0.80)],
                startPoint: .top,
                endPoint: .bottom
            )

            HStack(alignment: .bottom) {
                VStack(alignment: .leading, spacing: 3) {
                    Text(card.displayTitle)
                        .font(.headline)
                        .foregroundStyle(.white)
                    if !card.secondaryNote.isEmpty {
                        Text(card.secondaryNote)
                            .font(.caption2)
                            .foregroundStyle(.white.opacity(0.85))
                    }
                    Text(CurrencyFormatter.format(card.balance))
                        .font(.system(size: 26, weight: .bold, design: .rounded))
                        .foregroundStyle(.white)
                        .contentTransition(.numericText())
                }

                Spacer()

                HStack(spacing: 8) {
                    Button(action: onEditCard) {
                        Image(systemName: "slider.horizontal.3")
                            .font(.caption.weight(.semibold))
                            .padding(9)
                            .background(.ultraThinMaterial)
                            .foregroundStyle(.white)
                            .clipShape(Circle())
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel("編輯卡面與資訊")

                    Button(action: onUpdateBalance) {
                        Label("更新餘額", systemImage: "pencil.and.outline")
                            .font(.caption.weight(.semibold))
                            .padding(.horizontal, 12)
                            .padding(.vertical, 8)
                            .background(.ultraThinMaterial)
                            .foregroundStyle(.white)
                            .clipShape(Capsule())
                    }
                    .buttonStyle(.plain)
                }
            }
            .padding(14)
        }
        .clipShape(RoundedRectangle(cornerRadius: 18, style: .continuous))
        .shadow(color: .black.opacity(0.10), radius: 8, y: 3)
    }
}

/// Quick manual balance editor for a TransitCard (direct balance edit or +100 / +500 / custom delta).
private struct TransitCardBalanceSheet: View {
    @Environment(\.dismiss) private var dismiss
    @Environment(\.modelContext) private var modelContext
    @Environment(ThemeManager.self) private var themeManager

    let card: TransitCard

    @State private var balanceText: String
    @State private var deltaText: String = ""

    init(card: TransitCard) {
        self.card = card
        _balanceText = State(initialValue: CurrencyFormatter.editableString(card.balance))
    }

    var body: some View {
        NavigationStack {
            Form {
                Section("卡片資訊") {
                    LabeledContent("卡片名稱", value: card.displayTitle)
                    if !card.secondaryNote.isEmpty {
                        LabeledContent("卡號／備註", value: card.secondaryNote)
                    }
                    LabeledContent("目前餘額", value: CurrencyFormatter.format(card.balance))
                }

                Section("直接設定最新餘額") {
                    HStack {
                        Text("實際餘額 (NT$)")
                        TextField("0", text: $balanceText)
                            .keyboardType(.numbersAndPunctuation)
                            .multilineTextAlignment(.trailing)
                            .font(.title3.bold())
                    }
                }

                Section("快速加值／扣款（即時套用至上方欄位）") {
                    HStack(spacing: 10) {
                        quickDeltaButton("+100", delta: 100)
                        quickDeltaButton("+500", delta: 500)
                        quickDeltaButton("-30", delta: -30)
                        quickDeltaButton("-50", delta: -50)
                    }
                    HStack {
                        TextField("自訂增減金額（例如 200 或 -35）", text: $deltaText)
                            .keyboardType(.numbersAndPunctuation)
                        Button("套用") {
                            if let delta = CurrencyFormatter.parseAmount(deltaText) {
                                applyDelta(delta)
                                deltaText = ""
                            }
                        }
                        .tint(themeManager.buttonColor)
                        .disabled(CurrencyFormatter.parseAmount(deltaText) == nil)
                    }
                }
            }
            .navigationTitle("更新電子票證餘額")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("取消") { dismiss() }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("儲存") {
                        if let val = CurrencyFormatter.parseAmount(balanceText) {
                            card.balance = val
                            card.updatedAt = .now
                            try? modelContext.save()
                        }
                        dismiss()
                    }
                    .tint(themeManager.buttonColor)
                    .disabled(CurrencyFormatter.parseAmount(balanceText) == nil)
                }
            }
        }
    }

    private func quickDeltaButton(_ title: String, delta: Double) -> some View {
        Button(title) {
            applyDelta(delta)
        }
        .buttonStyle(.bordered)
        .tint(delta >= 0 ? themeManager.buttonColor : .orange)
        .frame(maxWidth: .infinity)
    }

    private func applyDelta(_ delta: Double) {
        let base = CurrencyFormatter.parseAmount(balanceText) ?? card.balance
        balanceText = CurrencyFormatter.editableString(base + delta)
    }
}

/// Helper sheet to log an ATM withdrawal or bank-to-cash / bank-to-bank transfer with optional interbank fee.
/// Transfer principal only adjusts wallet balances; ONLY the optional interbank fee enters 收支明細.
private struct WalletTransferSheet: View {
    @Environment(\.dismiss) private var dismiss
    @Environment(\.modelContext) private var modelContext
    @Environment(ThemeManager.self) private var themeManager

    @Query(sort: \TransactionRecord.date, order: .reverse)
    private var allTransactions: [TransactionRecord]

    let availableWallets: [WalletAccount]

    @State private var fromWalletID: UUID?
    @State private var toWalletID: UUID?
    @State private var amountText: String = ""
    @State private var useInterbankFee: Bool = true
    @State private var feeText: String = "5"
    @State private var date: Date = .now
    @State private var note: String = "ATM 提款領現"

    private var fromWallet: WalletAccount? {
        availableWallets.first(where: { $0.id == fromWalletID }) ?? availableWallets.first
    }

    private var targetCandidates: [WalletAccount] {
        availableWallets.filter { $0.id != fromWallet?.id }
    }

    private var toWallet: WalletAccount? {
        targetCandidates.first(where: { $0.id == toWalletID }) ?? targetCandidates.first
    }

    private var parsedAmount: Double {
        CurrencyFormatter.parsePositiveAmount(amountText) ?? 0
    }

    private var parsedFee: Double {
        guard useInterbankFee else { return 0 }
        return max(0, CurrencyFormatter.parseAmount(feeText) ?? 0)
    }

    private var recentTransfers: [TransactionRecord] {
        let outgoingGroupIDs = Set(
            allTransactions
                .filter { $0.kind == .transfer && $0.amount < 0 }
                .compactMap(\.transferGroupID)
        )
        let anchors = allTransactions.filter { record in
            guard record.kind == .transfer else { return false }
            if record.amount < 0 {
                return true
            }
            // Also surface orphaned incoming transfer legs (e.g. if the source wallet was permanently deleted)
            if let gid = record.transferGroupID {
                return !outgoingGroupIDs.contains(gid)
            }
            return false
        }
        return Array(anchors.prefix(8))
    }

    var body: some View {
        NavigationStack {
            Form {
                Section("互轉方向（僅調整餘額，不虛增收支）") {
                    Picker("轉出錢包", selection: $fromWalletID) {
                        ForEach(availableWallets) { wallet in
                            Text(wallet.name).tag(UUID?.some(wallet.id))
                        }
                    }

                    Picker("轉入錢包", selection: $toWalletID) {
                        ForEach(targetCandidates) { wallet in
                            Text(wallet.name).tag(UUID?.some(wallet.id))
                        }
                    }
                }

                Section("金額與日期") {
                    TextField("轉出／提領金額（元）", text: $amountText)
                        .keyboardType(.decimalPad)
                    DatePicker("日期時間", selection: $date)
                    TextField("備註", text: $note)
                }

                Section {
                    Toggle("跨行提款／轉帳（收取手續費）", isOn: $useInterbankFee)
                        .tint(themeManager.buttonColor)

                    if useInterbankFee {
                        HStack {
                            Text("跨行手續費 (NT$)")
                            TextField("5", text: $feeText)
                                .keyboardType(.decimalPad)
                                .multilineTextAlignment(.trailing)
                                .fontWeight(.semibold)
                        }
                    }
                } header: {
                    Text("跨行手續費設定")
                } footer: {
                    if useInterbankFee && parsedFee > 0, let fromName = fromWallet?.name {
                        Text("本金 \(CurrencyFormatter.format(parsedAmount)) 僅調整雙方錢包餘額（不計入收支明細與月消費）；僅將手續費 \(CurrencyFormatter.format(parsedFee)) 記入「\(fromName)」收支明細。")
                    } else {
                        Text("確認後僅同步調整雙方錢包餘額，不會計入收支明細或虛增月消費／月收入。")
                    }
                }

                if !recentTransfers.isEmpty {
                    Section("最近互轉紀錄（不計入收支明細）") {
                        ForEach(recentTransfers) { record in
                            HStack {
                                VStack(alignment: .leading, spacing: 2) {
                                    Text("\(record.displayWalletBadge) ・ \(record.note)")
                                        .font(.subheadline)
                                        .lineLimit(1)
                                    Text(record.date.formatted(date: .numeric, time: .shortened))
                                        .font(.caption2)
                                        .foregroundStyle(.secondary)
                                }
                                Spacer()
                                Text(CurrencyFormatter.format(abs(record.amount)))
                                    .font(.subheadline.weight(.semibold).monospacedDigit())
                                    .foregroundStyle(.secondary)
                            }
                            .swipeActions(edge: .trailing, allowsFullSwipe: true) {
                                Button(role: .destructive) {
                                    WalletBalanceService.deleteTransferGroup(
                                        anchor: record,
                                        allTransactions: allTransactions,
                                        in: modelContext
                                    )
                                } label: {
                                    Label("刪除互轉", systemImage: "trash")
                                }
                                .tint(.red)
                            }
                        }
                    }
                }
            }
            .navigationTitle("提款／錢包互轉")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("取消") { dismiss() }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("確認互轉") {
                        saveTransfer()
                    }
                    .tint(themeManager.buttonColor)
                    .disabled(parsedAmount <= 0 || fromWallet == nil || toWallet == nil)
                }
            }
            .onAppear {
                if fromWalletID == nil {
                    fromWalletID = availableWallets.first(where: { $0.walletType == .bank })?.id ?? availableWallets.first?.id
                }
                syncDefaultTargetAndNote()
            }
            .onChange(of: fromWalletID) { _, _ in
                syncDefaultTargetAndNote()
            }
            .onChange(of: toWalletID) { _, _ in
                syncNoteForCurrentDirectionIfDefault()
            }
        }
    }

    private static let defaultAutoNotes: Set<String> = [
        "ATM 提款領現", "現金存入銀行", "銀行帳戶互轉", "現金袋互轉"
    ]

    private func syncDefaultTargetAndNote() {
        guard let from = fromWallet else { return }
        if toWalletID == nil || toWalletID == from.id {
            if from.walletType == .bank {
                toWalletID = availableWallets.first(where: { $0.walletType == .cash })?.id
                    ?? availableWallets.first(where: { $0.id != from.id })?.id
            } else {
                toWalletID = availableWallets.first(where: { $0.id != from.id })?.id
            }
        }
        syncNoteForCurrentDirectionIfDefault(forceFeeSync: true)
    }

    private func syncNoteForCurrentDirectionIfDefault(forceFeeSync: Bool = false) {
        guard let from = fromWallet else { return }
        let targetType = toWallet?.walletType ?? .cash
        if from.walletType == .cash {
            useInterbankFee = false
        } else if forceFeeSync {
            useInterbankFee = true
        }

        guard note.isEmpty || Self.defaultAutoNotes.contains(note) else { return }
        switch (from.walletType, targetType) {
        case (.bank, .cash):
            note = "ATM 提款領現"
        case (.cash, .bank):
            note = "現金存入銀行"
        case (.bank, .bank):
            note = "銀行帳戶互轉"
        case (.cash, .cash):
            note = "現金袋互轉"
        }
    }

    private func saveTransfer() {
        guard let from = fromWallet, let to = toWallet, parsedAmount > 0 else { return }
        let groupID = UUID()

        // Principal legs use `.transfer` with signed amounts: adjust wallet balances without inflating 收支明細.
        let outRecord = TransactionRecord(
            walletType: from.walletType,
            kind: .transfer,
            amount: -parsedAmount,
            date: date,
            categoryName: "錢包互轉",
            categoryIcon: "arrow.up.right.circle.fill",
            isTransport: false,
            note: "轉至\(to.name)：\(note)",
            merchant: "錢包互轉",
            source: .manual,
            walletAccountID: from.id,
            walletNameSnapshot: from.name,
            transferGroupID: groupID
        )
        let inRecord = TransactionRecord(
            walletType: to.walletType,
            kind: .transfer,
            amount: parsedAmount,
            date: date,
            categoryName: "錢包互轉",
            categoryIcon: "arrow.down.left.circle.fill",
            isTransport: false,
            note: "來自\(from.name)：\(note)",
            merchant: "錢包互轉",
            source: .manual,
            walletAccountID: to.id,
            walletNameSnapshot: to.name,
            transferGroupID: groupID
        )
        modelContext.insert(outRecord)
        modelContext.insert(inRecord)

        // Only the optional interbank fee is recorded as a real `.expense` in 收支明細.
        if useInterbankFee && parsedFee > 0 {
            let feeRecord = TransactionRecord(
                walletType: from.walletType,
                kind: .expense,
                amount: parsedFee,
                date: date,
                categoryName: "手續費／稅金",
                categoryIcon: "doc.plaintext.fill",
                isTransport: false,
                note: "跨行提款／轉帳手續費（轉至\(to.name)）",
                merchant: from.name,
                source: .manual,
                walletAccountID: from.id,
                walletNameSnapshot: from.name,
                transferGroupID: groupID
            )
            modelContext.insert(feeRecord)
        }

        try? modelContext.save()
        dismiss()
    }
}
