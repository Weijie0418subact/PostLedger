import SwiftData
import SwiftUI

/// Dedicated per-wallet "餘額校正" sheet to adjust book balance to match actual bank/cash balance.
struct ReconciliationSheet: View {
    @Environment(\.dismiss) private var dismiss
    @Environment(\.modelContext) private var modelContext
    @Environment(ThemeManager.self) private var themeManager

    let wallet: WalletAccount
    let currentBookBalance: Double

    @State private var actualBalanceText: String = ""
    @State private var note: String = ""

    private var parsedActual: Double? {
        CurrencyFormatter.parseAmount(actualBalanceText)
    }

    private var delta: Double? {
        guard let actual = parsedActual else { return nil }
        return actual - currentBookBalance
    }

    var body: some View {
        NavigationStack {
            Form {
                Section("錢包資訊") {
                    HStack {
                        Label(wallet.name, systemImage: wallet.walletType.iconName)
                            .font(.headline)
                        Spacer()
                    }
                    HStack {
                        Text("目前系統帳面餘額")
                            .foregroundStyle(.secondary)
                        Spacer()
                        Text(CurrencyFormatter.format(currentBookBalance))
                            .fontWeight(.semibold)
                    }
                }

                Section("輸入實際盤點餘額") {
                    HStack {
                        Text("實際餘額 (NT$)")
                        TextField("例如 3500", text: $actualBalanceText)
                            .keyboardType(.numbersAndPunctuation)
                            .multilineTextAlignment(.trailing)
                    }

                    if let delta {
                        HStack {
                            Text("餘額校正差額")
                            Spacer()
                            if abs(delta) < 0.005 {
                                Label("帳目完全相符", systemImage: "checkmark.circle.fill")
                                    .foregroundStyle(.green)
                            } else {
                                Text("\(delta > 0 ? "盤盈" : "盤虧") \(CurrencyFormatter.format(delta, showSign: true))")
                                    .fontWeight(.bold)
                                    .foregroundStyle(delta > 0 ? .green : .red)
                            }
                        }
                    }

                    TextField("誤差原因備註（例如：漏記零錢、手續費差異）", text: $note)
                }

                Section {
                    Text("「餘額校正」會建立一筆餘額調整紀錄並只套用至「\(wallet.name)」，不會影響其他錢包，也不會計入日常交通或一般支出統計。")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
            }
            .navigationTitle("餘額校正")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("取消") { dismiss() }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("寫入校正") {
                        applyReconciliation()
                    }
                    .tint(themeManager.buttonColor)
                    .disabled(parsedActual == nil)
                }
            }
            .onAppear {
                actualBalanceText = CurrencyFormatter.editableString(currentBookBalance)
            }
        }
    }

    private func applyReconciliation() {
        guard let actual = parsedActual else { return }
        let adjustment = ((actual - currentBookBalance) * 100).rounded() / 100
        let now = Date.now
        let trimmedNote = note.trimmingCharacters(in: .whitespacesAndNewlines)

        if abs(adjustment) >= 0.01 {
            let record = TransactionRecord(
                walletType: wallet.walletType,
                kind: .reconciliation,
                amount: adjustment,
                date: now,
                categoryName: "餘額校正",
                categoryIcon: "slider.horizontal.3",
                isTransport: false,
                note: trimmedNote.isEmpty
                    ? "帳面 \(CurrencyFormatter.format(currentBookBalance)) → 實際 \(CurrencyFormatter.format(actual))"
                    : trimmedNote,
                merchant: "\(wallet.name)餘額盤點",
                source: .reconciliation,
                actualBalanceSnapshot: actual,
                bookBalanceSnapshot: currentBookBalance,
                walletAccountID: wallet.id,
                walletNameSnapshot: wallet.name
            )
            modelContext.insert(record)
        }

        wallet.lastReconciledAt = now
        try? modelContext.save()
        dismiss()
    }
}
