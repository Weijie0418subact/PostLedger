import SwiftData
import SwiftUI

private enum LedgerPeriodMode: String, CaseIterable, Identifiable {
    case month = "月明細"
    case week = "週明細"

    var id: String { rawValue }
}

private struct LedgerScrollMetrics: Equatable, Sendable {
    let offsetY: CGFloat
    let maxScrollableY: CGFloat
}

enum LedgerScrollPolicy {
    static let toggleCooldown: TimeInterval = 0.45

    static func shouldCollapse(
        offsetY: CGFloat,
        deltaFromAnchor: CGFloat,
        maxScrollableY: CGFloat,
        headerHeight: CGFloat
    ) -> Bool {
        offsetY > 28 &&
            deltaFromAnchor > 22 &&
            maxScrollableY > max(headerHeight, 130) + 28
    }

    static func shouldExpandWhileDragging(offsetY: CGFloat, deltaFromAnchor: CGFloat) -> Bool {
        deltaFromAnchor < -34 || (offsetY <= 2 && deltaFromAnchor < -4)
    }

    static func shouldExpandWhenIdle(offsetY: CGFloat, elapsedSinceToggle: TimeInterval) -> Bool {
        offsetY <= 2 && elapsedSinceToggle >= toggleCooldown
    }
}

private final class LedgerScrollTracker {
    var phase: ScrollPhase = .idle
    var anchorY: CGFloat = 0
    var latestOffsetY: CGFloat = 0
    var lastHeaderToggleTime = Date.distantPast
}

struct TransactionListView: View {
    @Environment(\.modelContext) private var modelContext
    @Environment(ThemeManager.self) private var themeManager
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    @Query(sort: \TransactionRecord.date, order: .reverse)
    private var transactions: [TransactionRecord]

    @Query(sort: \WalletAccount.createdAt)
    private var wallets: [WalletAccount]

    @State private var periodMode: LedgerPeriodMode = .month
    @State private var selectedMonthDate: Date = Self.startOfMonth(for: .now)
    @State private var selectedWeekAnchorDate: Date = .now
    @State private var selectedWalletAccountID: UUID? = nil
    @State private var selectedWalletTypeFallback: WalletType? = nil
    @State private var selectedKind: TransactionKind? = nil
    @State private var onlyPendingReview = false
    @State private var searchText = ""
    @FocusState private var isSearchFocused: Bool
    @State private var isHeaderCollapsed = false
    @State private var collapsibleHeaderHeight: CGFloat = 148
    @State private var scrollTracker = LedgerScrollTracker()
    @State private var selectedWeekJumpDay: Date? = nil
    @State private var weekJumpNotice: String? = nil
    @State private var weekJumpHapticCount: Int = 0
    @State private var showAddSheet = false
    @State private var showMonthPicker = false
    @State private var showWeekPicker = false
    @State private var editingRecord: TransactionRecord?

    private static let headerSpring = Animation.spring(response: 0.38, dampingFraction: 0.86)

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

    private var currentWeekBounds: (start: Date, endExclusive: Date, sunday: Date, weekOfYear: Int, yearForWeekOfYear: Int) {
        WalletBalanceService.weekBounds(containing: selectedWeekAnchorDate)
    }

    private var isViewingCurrentWeek: Bool {
        let todayBounds = WalletBalanceService.weekBounds(containing: .now)
        return Calendar.current.isDate(currentWeekBounds.start, inSameDayAs: todayBounds.start)
    }

    private var isShowingAllDatesScope: Bool {
        onlyPendingReview || !searchText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
    }

    private var outOfPeriodPendingCount: Int {
        let calendar = Calendar.current
        let targetComps = calendar.dateComponents([.year, .month], from: selectedMonthDate)
        let weekBounds = currentWeekBounds

        return transactions.filter { record in
            guard record.isVisibleInLedger && record.needsReview else { return false }
            switch periodMode {
            case .month:
                let comps = calendar.dateComponents([.year, .month], from: record.date)
                return !(comps.year == targetComps.year && comps.month == targetComps.month)
            case .week:
                return !(record.date >= weekBounds.start && record.date < weekBounds.endExclusive)
            }
        }.count
    }

    private var periodFilteredTransactions: [TransactionRecord] {
        let calendar = Calendar.current
        let targetComps = calendar.dateComponents([.year, .month], from: selectedMonthDate)
        let weekBounds = currentWeekBounds
        let query = searchText.trimmingCharacters(in: .whitespacesAndNewlines)
        let bypassPeriodFilter = onlyPendingReview || !query.isEmpty

        return transactions.filter { record in
            // Exclude internal wallet-to-wallet transfer legs and transport-only (non-ledger) tickets.
            guard record.isVisibleInLedger else { return false }

            if !bypassPeriodFilter {
                switch periodMode {
                case .month:
                    let comps = calendar.dateComponents([.year, .month], from: record.date)
                    guard comps.year == targetComps.year && comps.month == targetComps.month else {
                        return false
                    }
                case .week:
                    guard record.date >= weekBounds.start && record.date < weekBounds.endExclusive else {
                        return false
                    }
                }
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

            if !query.isEmpty {
                let haystack = "\(record.categoryName) \(record.merchant) \(record.note) \(record.displayWalletBadge) \(record.rawNotificationText ?? "") \(record.linkedInvoiceNumber ?? "")"
                if !haystack.localizedCaseInsensitiveContains(query) {
                    return false
                }
            }
            return true
        }
    }

    private var periodTotalExpense: Double {
        periodFilteredTransactions
            .filter(\.countsAsLedgerExpense)
            .reduce(0.0) { $0 + abs($1.amount) }
    }

    private var periodTotalIncome: Double {
        periodFilteredTransactions
            .filter(\.countsAsLedgerIncome)
            .reduce(0.0) { $0 + abs($1.amount) }
    }

    private struct DailyWeekBucket: Identifiable {
        let id: Int
        let date: Date
        let weekdayLabel: String
        let dayNumber: Int
        let expense: Double
        let hasRecords: Bool
        let isToday: Bool
    }

    private var weeklyDailyBuckets: [DailyWeekBucket] {
        let cal = WalletBalanceService.mondayStartCalendar()
        let start = currentWeekBounds.start
        let weekdayLabels = ["一", "二", "三", "四", "五", "六", "日"]

        return (0..<7).map { offset in
            let dayDate = cal.date(byAdding: .day, value: offset, to: start) ?? start
            let dayRecords = periodFilteredTransactions.filter { cal.isDate($0.date, inSameDayAs: dayDate) }
            let dayExpense = dayRecords
                .filter(\.countsAsLedgerExpense)
                .reduce(0.0) { $0 + abs($1.amount) }
            return DailyWeekBucket(
                id: offset,
                date: dayDate,
                weekdayLabel: weekdayLabels[offset],
                dayNumber: cal.component(.day, from: dayDate),
                expense: dayExpense,
                hasRecords: !dayRecords.isEmpty,
                isToday: cal.isDateInToday(dayDate)
            )
        }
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
        let grouped = Dictionary(grouping: periodFilteredTransactions) { calendar.startOfDay(for: $0.date) }
        return grouped
            .map { (day: $0.key, items: $0.value.sorted { $0.date > $1.date }) }
            .sorted { $0.day > $1.day }
    }

    private var activePeriodEmptyTitle: String {
        if onlyPendingReview {
            return "目前沒有待確認明細"
        }
        if !searchText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            return "查無符合搜尋條件的明細"
        }
        switch periodMode {
        case .month:
            return "\(monthTitle(selectedMonthDate)) 無符合明細"
        case .week:
            return "\(weekRangeTitle(bounds: currentWeekBounds)) 無符合明細"
        }
    }

    var body: some View {
        NavigationStack {
            ScrollViewReader { scrollProxy in
                ZStack(alignment: .bottomTrailing) {
                    VStack(spacing: 0) {
                        periodAndFilterHeader(scrollProxy: scrollProxy)

                        if periodFilteredTransactions.isEmpty {
                            ContentUnavailableView {
                                Label(activePeriodEmptyTitle, systemImage: "tray")
                            } description: {
                                Text("可新增一筆記帳，或調整搜尋與篩選條件。")
                            } actions: {
                                if !searchText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                                    Button("清除搜尋") {
                                        searchText = ""
                                        isSearchFocused = false
                                    }
                                }
                                if selectedWalletAccountID != nil ||
                                    selectedWalletTypeFallback != nil ||
                                    selectedKind != nil ||
                                    onlyPendingReview {
                                    Button("清除篩選") {
                                        selectedWalletAccountID = nil
                                        selectedWalletTypeFallback = nil
                                        selectedKind = nil
                                        onlyPendingReview = false
                                    }
                                }
                                Button("新增記帳") {
                                    showAddSheet = true
                                }
                            }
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
                                            .id(record.id)
                                            .swipeActions(edge: .trailing, allowsFullSwipe: true) {
                                                Button(role: .destructive) {
                                                    WalletBalanceService.deleteTransaction(record, in: modelContext)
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
                            .contentMargins(.bottom, isHeaderCollapsed ? 128 : 16, for: .scrollContent)
                            .onScrollGeometryChange(for: LedgerScrollMetrics.self) { geometry in
                                LedgerScrollMetrics(
                                    offsetY: geometry.contentOffset.y + geometry.contentInsets.top,
                                    maxScrollableY: max(0, geometry.contentSize.height - geometry.containerSize.height)
                                )
                            } action: { oldMetrics, newMetrics in
                                handleScrollGeometryChange(old: oldMetrics, new: newMetrics)
                            }
                            .onScrollPhaseChange { oldPhase, newPhase in
                                scrollTracker.phase = newPhase
                                if newPhase == .interacting && oldPhase != .interacting {
                                    scrollTracker.anchorY = scrollTracker.latestOffsetY
                                } else if newPhase == .idle {
                                    scrollTracker.anchorY = scrollTracker.latestOffsetY
                                    if isHeaderCollapsed &&
                                       LedgerScrollPolicy.shouldExpandWhenIdle(
                                           offsetY: scrollTracker.latestOffsetY,
                                           elapsedSinceToggle: Date.now.timeIntervalSince(scrollTracker.lastHeaderToggleTime)
                                       ) {
                                        setHeaderCollapsed(false)
                                    }
                                }
                            }
                        }
                    }

                    if isHeaderCollapsed {
                        floatingQuickActions
                            .padding(.trailing, 18)
                            .padding(.bottom, 16)
                            .transition(
                                .asymmetric(
                                    insertion: .scale(scale: 0.72).combined(with: .opacity).combined(with: .move(edge: .bottom)),
                                    removal: .scale(scale: 0.78).combined(with: .opacity).combined(with: .move(edge: .bottom))
                                )
                            )
                    }
                }
                .animation(reduceMotion ? nil : Self.headerSpring, value: isHeaderCollapsed)
            }
            .toolbar(.hidden, for: .navigationBar)
            .sensoryFeedback(.selection, trigger: weekJumpHapticCount)
            .onChange(of: periodMode) { _, _ in
                selectedWeekJumpDay = nil
                weekJumpNotice = nil
                expandHeaderIfNeeded()
            }
            .onChange(of: selectedWeekAnchorDate) { _, _ in
                selectedWeekJumpDay = nil
                weekJumpNotice = nil
            }
            .onChange(of: periodFilteredTransactions.isEmpty) { _, isEmpty in
                if isEmpty {
                    expandHeaderIfNeeded()
                }
            }
            .onChange(of: isSearchFocused) { _, focused in
                if focused {
                    expandHeaderIfNeeded()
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
            .sheet(isPresented: $showWeekPicker) {
                WeekPickerSheet(selectedWeekAnchorDate: $selectedWeekAnchorDate)
            }
        }
    }

    private var floatingQuickActions: some View {
        VStack(spacing: 12) {
            Button {
                weekJumpHapticCount += 1
                setHeaderCollapsed(false)
                Task { @MainActor in
                    try? await Task.sleep(for: .milliseconds(160))
                    isSearchFocused = true
                }
            } label: {
                Image(systemName: "magnifyingglass")
                    .font(.system(size: 19, weight: .semibold))
                    .foregroundStyle(themeManager.buttonColor)
                    .frame(width: 48, height: 48)
                    .background(.ultraThinMaterial, in: Circle())
                    .overlay(
                        Circle()
                            .strokeBorder(themeManager.buttonColor.opacity(0.38), lineWidth: 1.2)
                    )
                    .shadow(color: .black.opacity(0.22), radius: 8, y: 4)
            }
            .buttonStyle(.plain)
            .accessibilityLabel("搜尋明細")

            Button {
                weekJumpHapticCount += 1
                showAddSheet = true
            } label: {
                Image(systemName: "plus")
                    .font(.system(size: 22, weight: .bold))
                    .foregroundStyle(.white)
                    .frame(width: 52, height: 52)
                    .background(themeManager.buttonColor.gradient, in: Circle())
                    .shadow(color: themeManager.buttonColor.opacity(0.42), radius: 10, y: 4)
            }
            .buttonStyle(.plain)
            .accessibilityLabel("新增記帳")
        }
    }

    private func setHeaderCollapsed(_ collapsed: Bool) {
        guard isHeaderCollapsed != collapsed else { return }
        scrollTracker.lastHeaderToggleTime = .now
        scrollTracker.anchorY = scrollTracker.latestOffsetY
        withAnimation(reduceMotion ? nil : Self.headerSpring) {
            isHeaderCollapsed = collapsed
        }
    }

    private func expandHeaderIfNeeded() {
        setHeaderCollapsed(false)
    }

    private func handleScrollGeometryChange(old: LedgerScrollMetrics, new: LedgerScrollMetrics) {
        scrollTracker.latestOffsetY = new.offsetY

        let hasActiveSearch = isSearchFocused || !searchText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
        if hasActiveSearch {
            expandHeaderIfNeeded()
            return
        }

        // Only react while the user's finger is actively dragging so deceleration bounce
        // and header-height transitions never cause oscillation ("跳針").
        guard scrollTracker.phase == .interacting else {
            return
        }

        let elapsed = Date.now.timeIntervalSince(scrollTracker.lastHeaderToggleTime)
        guard elapsed >= LedgerScrollPolicy.toggleCooldown else {
            scrollTracker.anchorY = new.offsetY
            return
        }

        let deltaFromAnchor = new.offsetY - scrollTracker.anchorY
        if !isHeaderCollapsed {
            if LedgerScrollPolicy.shouldCollapse(
                offsetY: new.offsetY,
                deltaFromAnchor: deltaFromAnchor,
                maxScrollableY: new.maxScrollableY,
                headerHeight: collapsibleHeaderHeight
            ) {
                setHeaderCollapsed(true)
            } else if new.offsetY < scrollTracker.anchorY {
                scrollTracker.anchorY = new.offsetY
            }
        } else {
            if LedgerScrollPolicy.shouldExpandWhileDragging(
                offsetY: new.offsetY,
                deltaFromAnchor: deltaFromAnchor
            ) {
                setHeaderCollapsed(false)
            } else if new.offsetY > scrollTracker.anchorY {
                scrollTracker.anchorY = new.offsetY
            }
        }
    }

    private var collapsibleTopSection: some View {
        VStack(spacing: 10) {
            HStack(alignment: .center) {
                Text("收支明細")
                    .font(.largeTitle.bold())
                Spacer()
                Button {
                    showAddSheet = true
                } label: {
                    Image(systemName: "plus.circle.fill")
                        .font(.title2)
                        .foregroundStyle(themeManager.buttonColor)
                }
                .accessibilityLabel("新增記帳")
            }
            .padding(.top, 2)

            HStack(spacing: 8) {
                HStack(spacing: 6) {
                    Image(systemName: "magnifyingglass")
                        .font(.subheadline)
                        .foregroundStyle(isSearchFocused ? themeManager.buttonColor : .secondary)

                    TextField("搜尋分類、商家、錢包或備註", text: $searchText)
                        .font(.subheadline)
                        .focused($isSearchFocused)
                        .submitLabel(.search)
                        .autocorrectionDisabled()

                    if !searchText.isEmpty {
                        Button {
                            searchText = ""
                        } label: {
                            Image(systemName: "xmark.circle.fill")
                                .font(.subheadline)
                                .foregroundStyle(.secondary)
                        }
                        .buttonStyle(.plain)
                        .accessibilityLabel("清除搜尋")
                    }
                }
                .padding(.horizontal, 10)
                .padding(.vertical, 8)
                .background(Color(.secondarySystemGroupedBackground))
                .overlay(
                    RoundedRectangle(cornerRadius: 12, style: .continuous)
                        .strokeBorder(isSearchFocused ? themeManager.buttonColor.opacity(0.55) : .clear, lineWidth: 1.2)
                )
                .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))

                if isSearchFocused || !searchText.isEmpty {
                    Button("取消") {
                        withAnimation(reduceMotion ? nil : .spring(response: 0.32, dampingFraction: 0.86)) {
                            searchText = ""
                            isSearchFocused = false
                        }
                    }
                    .font(.subheadline.weight(.medium))
                    .foregroundStyle(themeManager.buttonColor)
                    .transition(.move(edge: .trailing).combined(with: .opacity))
                }
            }
            .animation(
                reduceMotion ? nil : .spring(response: 0.32, dampingFraction: 0.86),
                value: isSearchFocused || !searchText.isEmpty
            )

            Picker("明細週期", selection: $periodMode) {
                ForEach(LedgerPeriodMode.allCases) { mode in
                    Text(mode.rawValue).tag(mode)
                }
            }
            .pickerStyle(.segmented)
        }
        .padding(.bottom, 10)
    }

    private func periodAndFilterHeader(scrollProxy: ScrollViewProxy) -> some View {
        VStack(spacing: 0) {
            collapsibleTopSection
                .fixedSize(horizontal: false, vertical: true)
                .onGeometryChange(for: CGFloat.self) { proxy in
                    proxy.size.height
                } action: { newHeight in
                    if newHeight > 40 {
                        collapsibleHeaderHeight = newHeight
                    }
                }
                .offset(y: isHeaderCollapsed ? -14 : 0)
                .opacity(isHeaderCollapsed ? 0 : 1)
                .frame(height: isHeaderCollapsed ? 0 : collapsibleHeaderHeight, alignment: .bottom)
                .clipped()
                .accessibilityHidden(isHeaderCollapsed)
                .allowsHitTesting(!isHeaderCollapsed)

            VStack(spacing: isHeaderCollapsed ? 8 : 10) {

            // Interactive Month or Week Switcher + Totals
            VStack(spacing: 10) {
                HStack {
                    Button {
                        if periodMode == .month {
                            shiftMonth(by: -1)
                        } else {
                            shiftWeek(by: -1)
                        }
                    } label: {
                        Image(systemName: "chevron.left.circle.fill")
                            .font(.title2)
                            .foregroundStyle(themeManager.arrowColor)
                    }
                    .accessibilityLabel(periodMode == .month ? "上個月" : "上一週")

                    Spacer()

                    if periodMode == .month {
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
                    } else {
                        Button {
                            showWeekPicker = true
                        } label: {
                            VStack(spacing: 2) {
                                HStack(spacing: 5) {
                                    Text(weekRangeTitle(bounds: currentWeekBounds))
                                        .font(.subheadline.weight(.bold))
                                    Image(systemName: "chevron.down.circle")
                                        .font(.caption)
                                        .foregroundStyle(themeManager.arrowColor)
                                }
                                HStack(spacing: 6) {
                                    Text("\(String(currentWeekBounds.yearForWeekOfYear)) 年 第 \(currentWeekBounds.weekOfYear) 週")
                                        .font(.caption2)
                                        .foregroundStyle(.secondary)
                                    if isViewingCurrentWeek {
                                        Text("本週")
                                            .font(.caption2.bold())
                                            .padding(.horizontal, 6)
                                            .padding(.vertical, 1)
                                            .background(themeManager.primaryColor.opacity(0.16))
                                            .foregroundStyle(themeManager.primaryColor)
                                            .clipShape(Capsule())
                                    }
                                }
                            }
                        }
                        .buttonStyle(.plain)
                    }

                    Spacer()

                    Button {
                        if periodMode == .month {
                            shiftMonth(by: 1)
                        } else {
                            shiftWeek(by: 1)
                        }
                    } label: {
                        Image(systemName: "chevron.right.circle.fill")
                            .font(.title2)
                            .foregroundStyle(themeManager.arrowColor)
                    }
                    .accessibilityLabel(periodMode == .month ? "下個月" : "下一週")
                }

                HStack(alignment: .lastTextBaseline) {
                    VStack(alignment: .leading, spacing: 2) {
                        Text(isShowingAllDatesScope ? "篩選合計消費" : (periodMode == .month ? "本月總消費" : "本週總消費"))
                            .font(.caption)
                            .foregroundStyle(.secondary)
                        Text(CurrencyFormatter.format(periodTotalExpense))
                            .font(.title3.bold().monospacedDigit())
                            .foregroundStyle(.red)
                    }

                    Spacer()

                    if periodMode == .week && !isViewingCurrentWeek && !isShowingAllDatesScope {
                        Button("回本週") {
                            selectedWeekAnchorDate = .now
                        }
                        .font(.caption2.weight(.semibold))
                        .buttonStyle(.bordered)
                        .tint(themeManager.buttonColor)
                    }

                    Spacer()

                    VStack(alignment: .trailing, spacing: 2) {
                        Text(isShowingAllDatesScope ? "篩選合計收入" : (periodMode == .month ? "本月總收入" : "本週總收入"))
                            .font(.caption)
                            .foregroundStyle(.secondary)
                        Text(CurrencyFormatter.format(periodTotalIncome))
                            .font(.subheadline.weight(.semibold).monospacedDigit())
                            .foregroundStyle(.green)
                    }
                }

                if periodMode == .week && !isShowingAllDatesScope {
                    weeklyDailyBreakdownStrip(scrollProxy: scrollProxy)
                }
            }
            .padding(isHeaderCollapsed ? 10 : 12)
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
                    if !hiddenWallets.isEmpty {
                        Section("已隱藏錢包") {
                            ForEach(hiddenWallets) { wallet in
                                Button("\(wallet.name)（已隱藏）") {
                                    selectedWalletAccountID = wallet.id
                                    selectedWalletTypeFallback = nil
                                }
                            }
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
                    ForEach(TransactionKind.ledgerFilterCases) { kind in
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

                Text("\(periodFilteredTransactions.count) 筆")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }

            if isShowingAllDatesScope {
                HStack(spacing: 6) {
                    Image(systemName: onlyPendingReview ? "bell.badge.fill" : "magnifyingglass")
                        .font(.caption2)
                        .foregroundStyle(onlyPendingReview ? .orange : themeManager.primaryColor)
                    Text(onlyPendingReview ? "顯示全部月份／週次的待確認明細" : "跨月份全文搜尋結果（共 \(periodFilteredTransactions.count) 筆）")
                        .font(.caption2.weight(.medium))
                        .foregroundStyle(.secondary)
                    Spacer()
                }
                .padding(.horizontal, 4)
            } else if outOfPeriodPendingCount > 0 {
                Button {
                    withAnimation(reduceMotion ? nil : .snappy(duration: 0.2)) {
                        onlyPendingReview = true
                    }
                } label: {
                    HStack(spacing: 6) {
                        Image(systemName: "bell.badge.fill")
                            .font(.caption)
                            .foregroundStyle(.orange)
                        Text("其他日期尚有 \(outOfPeriodPendingCount) 筆待確認明細")
                            .font(.caption.weight(.medium))
                            .foregroundStyle(.primary)
                        Spacer()
                        Text("查看全部")
                            .font(.caption.weight(.semibold))
                            .foregroundStyle(.orange)
                        Image(systemName: "chevron.right")
                            .font(.caption2)
                            .foregroundStyle(.orange)
                    }
                    .padding(.horizontal, 10)
                    .padding(.vertical, 7)
                    .background(Color.orange.opacity(0.12))
                    .clipShape(RoundedRectangle(cornerRadius: 10))
                }
                .buttonStyle(.plain)
            }
            }
        }
        .padding(.horizontal)
        .padding(.top, isHeaderCollapsed ? 6 : 10)
        .padding(.bottom, isHeaderCollapsed ? 8 : 10)
        .background(Color(.systemGroupedBackground))
    }

    private func jumpToWeekDay(_ bucket: DailyWeekBucket, using scrollProxy: ScrollViewProxy) {
        let cal = Calendar.current
        weekJumpHapticCount += 1

        guard let targetSection = groupedDays.first(where: { cal.isDate($0.day, inSameDayAs: bucket.date) }),
              let firstItem = targetSection.items.first else {
            selectedWeekJumpDay = nil
            let notice = "週\(bucket.weekdayLabel)（\(bucket.dayNumber)日）尚無符合明細"
            withAnimation(reduceMotion ? nil : .snappy(duration: 0.2)) {
                weekJumpNotice = notice
            }
            Task { @MainActor in
                try? await Task.sleep(for: .seconds(1.6))
                if weekJumpNotice == notice {
                    withAnimation(reduceMotion ? nil : .easeOut(duration: 0.2)) {
                        weekJumpNotice = nil
                    }
                }
            }
            return
        }

        weekJumpNotice = nil
        scrollTracker.lastHeaderToggleTime = .now
        withAnimation(reduceMotion ? nil : .snappy(duration: 0.3)) {
            selectedWeekJumpDay = targetSection.day
            scrollProxy.scrollTo(firstItem.id, anchor: UnitPoint(x: 0.5, y: 0.14))
        }
    }

    private func weeklyDailyBreakdownStrip(scrollProxy: ScrollViewProxy) -> some View {
        let buckets = weeklyDailyBuckets
        let maxExpense = max(buckets.map(\.expense).max() ?? 0, 1)
        let cal = Calendar.current

        return VStack(spacing: 4) {
            HStack(spacing: 4) {
                ForEach(buckets) { bucket in
                    let ratio = bucket.expense > 0 ? max(0.14, bucket.expense / maxExpense) : 0.0
                    let isSelectedJumpDay = selectedWeekJumpDay.map { cal.isDate($0, inSameDayAs: bucket.date) } ?? false

                    Button {
                        jumpToWeekDay(bucket, using: scrollProxy)
                    } label: {
                        VStack(spacing: 3) {
                            ZStack(alignment: .bottom) {
                                Capsule()
                                    .fill(Color(.tertiarySystemFill))
                                    .frame(width: 8, height: 24)
                                if bucket.expense > 0 {
                                    Capsule()
                                        .fill(
                                            (isSelectedJumpDay || bucket.isToday)
                                            ? themeManager.primaryColor
                                            : themeManager.chartColor.opacity(0.78)
                                        )
                                        .frame(width: 8, height: CGFloat(24.0 * ratio))
                                }
                            }

                            Text(bucket.weekdayLabel)
                                .font(.caption2.weight((isSelectedJumpDay || bucket.isToday) ? .bold : .medium))
                                .foregroundStyle((isSelectedJumpDay || bucket.isToday) ? themeManager.primaryColor : (bucket.hasRecords ? .primary : .secondary))

                            Text(bucket.expense > 0 ? compactAmount(bucket.expense) : "—")
                                .font(.system(size: 9, weight: isSelectedJumpDay ? .bold : .medium, design: .rounded).monospacedDigit())
                                .foregroundStyle(bucket.expense > 0 ? .primary : .tertiary)
                                .lineLimit(1)
                                .minimumScaleFactor(0.7)
                        }
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 4)
                        .background(
                            isSelectedJumpDay
                            ? themeManager.primaryColor.opacity(0.16)
                            : (bucket.isToday ? themeManager.primaryColor.opacity(0.08) : Color.clear)
                        )
                        .overlay(
                            RoundedRectangle(cornerRadius: 8)
                                .strokeBorder(isSelectedJumpDay ? themeManager.primaryColor.opacity(0.75) : .clear, lineWidth: 1.2)
                        )
                        .clipShape(RoundedRectangle(cornerRadius: 8))
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel("跳至週\(bucket.weekdayLabel)消費明細")
                }
            }
            .padding(.top, 2)

            if let weekJumpNotice {
                Text(weekJumpNotice)
                    .font(.caption2.weight(.medium))
                    .foregroundStyle(.secondary)
                    .transition(.opacity)
            }
        }
    }

    private func compactAmount(_ value: Double) -> String {
        guard value.isFinite else { return "$0" }
        if value >= 10000 {
            return String(format: "%.1f萬", value / 10000)
        }
        return "$\(Int(value.rounded()))"
    }

    private func daySectionHeader(date: Date, items: [TransactionRecord]) -> some View {
        let dayExpense = items.filter(\.countsAsLedgerExpense).reduce(0.0) { $0 + abs($1.amount) }
        let dayIncome = items.filter(\.countsAsLedgerIncome).reduce(0.0) { $0 + abs($1.amount) }
        let isJumpHighlighted = selectedWeekJumpDay.map { Calendar.current.isDate($0, inSameDayAs: date) } ?? false

        return HStack {
            Text(date.formatted(.dateTime.year().month().day().weekday()))
                .foregroundStyle(isJumpHighlighted ? themeManager.primaryColor : .secondary)
                .fontWeight(isJumpHighlighted ? .bold : .regular)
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

    private func shiftWeek(by offset: Int) {
        if let updated = Calendar.current.date(byAdding: .day, value: offset * 7, to: selectedWeekAnchorDate) {
            selectedWeekAnchorDate = updated
        }
    }

    private func monthTitle(_ date: Date) -> String {
        let comps = Calendar.current.dateComponents([.year, .month], from: date)
        return "\(comps.year ?? 2026) 年 \(comps.month ?? 1) 月"
    }

    private func weekRangeTitle(
        bounds: (start: Date, endExclusive: Date, sunday: Date, weekOfYear: Int, yearForWeekOfYear: Int)
    ) -> String {
        let cal = Calendar.current
        let sComps = cal.dateComponents([.year, .month, .day], from: bounds.start)
        let eComps = cal.dateComponents([.year, .month, .day], from: bounds.sunday)
        let sm = sComps.month ?? 1
        let sd = sComps.day ?? 1
        let em = eComps.month ?? 1
        let ed = eComps.day ?? 1
        if sComps.year != eComps.year {
            return "\(sComps.year ?? 2026)/\(sm)/\(sd) – \(eComps.year ?? 2026)/\(em)/\(ed)"
        }
        return "\(sm)/\(sd) (一) – \(em)/\(ed) (日)"
    }

    private static func startOfMonth(for date: Date) -> Date {
        let comps = Calendar.current.dateComponents([.year, .month], from: date)
        return Calendar.current.date(from: comps) ?? date
    }
}

private struct WeekPickerSheet: View {
    @Environment(\.dismiss) private var dismiss
    @Environment(ThemeManager.self) private var themeManager

    @Binding var selectedWeekAnchorDate: Date
    @State private var draftDate: Date = .now

    private var previewBounds: (start: Date, endExclusive: Date, sunday: Date, weekOfYear: Int, yearForWeekOfYear: Int) {
        WalletBalanceService.weekBounds(containing: draftDate)
    }

    var body: some View {
        NavigationStack {
            Form {
                Section("點選任一天以切換至該週（週一至週日）") {
                    DatePicker("選擇日期", selection: $draftDate, displayedComponents: [.date])
                        .datePickerStyle(.graphical)
                        .tint(themeManager.buttonColor)
                }

                Section {
                    HStack {
                        Text("對應週期")
                            .foregroundStyle(.secondary)
                        Spacer()
                        Text("\(previewBounds.start.formatted(.dateTime.month().day())) – \(previewBounds.sunday.formatted(.dateTime.month().day()))")
                            .fontWeight(.semibold)
                    }

                    Button("跳至本週") {
                        draftDate = .now
                    }
                    .tint(themeManager.buttonColor)
                }
            }
            .navigationTitle("選擇週次")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("取消") { dismiss() }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("確定") {
                        selectedWeekAnchorDate = draftDate
                        dismiss()
                    }
                    .tint(themeManager.buttonColor)
                }
            }
            .onAppear {
                draftDate = selectedWeekAnchorDate
            }
        }
    }
}

private struct MonthYearPickerSheet: View {
    @Environment(\.dismiss) private var dismiss
    @Environment(ThemeManager.self) private var themeManager

    @Binding var selectedMonthDate: Date

    @State private var year: Int = Calendar.current.component(.year, from: .now)
    @State private var month: Int = Calendar.current.component(.month, from: .now)

    private var yearBounds: ClosedRange<Int> {
        let current = Calendar.current.component(.year, from: .now)
        return (current - 15)...(current + 5)
    }

    var body: some View {
        NavigationStack {
            Form {
                Section("選擇年月") {
                    Stepper("年份：\(String(year)) 年", value: $year, in: yearBounds)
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
    var maskBankSensitiveDetails: Bool = false

    private var isBankMasked: Bool {
        maskBankSensitiveDetails && record.walletType == .bank && !record.isExcludedFromIncomeExpense
    }

    private var badgeColor: Color {
        if record.isExcludedFromIncomeExpense {
            return .indigo
        }
        return record.walletType == .bank ? themeManager.bankCardColor : themeManager.cashCardColor
    }

    private var amountColor: Color {
        if record.isExcludedFromIncomeExpense {
            return .indigo
        }
        switch record.kind {
        case .income: return .green
        case .expense: return .primary
        case .reconciliation: return record.amount >= 0 ? .teal : .orange
        case .transfer: return .secondary
        }
    }

    private var displayedAmountText: String {
        if isBankMasked {
            return "NT$ ••••"
        }
        if record.isExcludedFromIncomeExpense {
            return CurrencyFormatter.format(abs(record.amount))
        }
        return CurrencyFormatter.format(record.signedImpact, showSign: true)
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

                let rawNote = (isBankMasked && record.kind == .reconciliation) ? "已隱藏餘額盤點明細" : record.note
                let subtitle = [record.merchant, rawNote]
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

            Text(displayedAmountText)
                .font(.subheadline.weight(.bold).monospacedDigit())
                .foregroundStyle(amountColor)
        }
        .contentShape(Rectangle())
    }
}
