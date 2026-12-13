# 郵袋記帳 PostLedger — `ver1.0.0`（初版正式架構與 App Icon 設計）

> **對應開發階段**：第 1 階段（初版核心架構）＋ 第 2 階段（Mac / Xcode 27 實機編譯修正與 App Icon 設計）

---

## 📌 版本定位

`ver1.0.0` 是 **郵袋記帳（PostLedger）** 的第一個完整可用版本，專為台灣日常收支與郵局帳戶管理打造，完全採用 iOS 27 原生框架（SwiftUI、SwiftData、Charts、AppIntents、UserNotifications、AVFoundation），無任何第三方套件依賴。

---

## 🛠️ 開發過程紀錄

### 第 1 階段：初版核心架構建置
1. **雙獨立錢包資料模型（SwiftData）**：
   - 建立 `WalletAccount`、`CategoryItem`、`TransactionRecord`、`InvoiceRecord`，將「銀行（郵局）」與「現金」完全獨立計算，互不混淆；另提供「提款／兩錢包互轉」輔助功能。
2. **行動郵局 iOS 27 捷徑自動記帳**：
   - 建立 `ImportPostNotificationIntent` App Intent 與 `PostNotificationParser`，在 iOS 27 捷徑「收到通知時」自動化觸發後，自動解析推播金額、帳號末碼、商家與「轉入／轉出／刷卡／台灣Pay／提款」類型，並於 120 秒內防重複匯入；保留原始推播文字與「待確認」標記供隨時手動修改。
3. **獨立「校正回歸」餘額盤點**：
   - 兩個錢包皆設有專屬 `ReconciliationSheet`，輸入實際盤點餘額後自動計算盤盈／盤虧差額並寫入校正紀錄，僅調整該錢包帳面，不影響分類支出統計。
4. **每日晚上 9:00（21:00）記帳提醒**：
   - 透過 `ReminderManager` 排程每天 21:00 本地推播提醒輸入當日消費。
5. **載具發票中心與防誤差排除**：
   - 內建原生 Code 39 手機條碼（`/XXXXXXX`）、紙本電子發票左側 QR Code 相機掃描、CSV 匯入，以及「非本人付款（家人付款／代刷）」排除與連動刪除機制（刪除已入帳發票時同步移除關聯記帳紀錄）。
6. **生活分類與台灣交通月／季統計**：
   - 預設油費、車票、電費、早／午／晚餐、飲料等日常項目，並在統計頁面提供交通費 **1–12 月明細** 與四期季度總支出：**假1（1–2月）、上（3–6月）、假2（7–8月）、下（9–12月）**。

### 第 2 階段：Mac / Xcode 27 實機編譯修正與圖示設計
1. **Swift 6 嚴格並發相容性修正**：
   - 將 `ImportPostNotificationIntent` 與 `QuickAddTransactionIntent` 中的 `title`、`description`、`openAppWhenRun` 由 `static var` 改為不可變 `static let`。
   - 修正 `ReconciliationSheet` 中誤取 `wallet.shortName` 的問題（改為 `wallet.walletType.shortName`）。
   - 為實機專屬相機掃描器 `QRScannerViewController` 的 `AVCaptureMetadataOutputObjectsDelegate.metadataOutput(...)` 加上 `nonisolated` 並透過 `Task { @MainActor ... }` 回到主執行緒更新狀態，消除 `#ConformanceIsolation` 編譯錯誤，成功產出 `arm64` Release 實機包。
2. **App Icon 視覺設計**：
   - 設計並整合 1024×1024 中華郵政風格深翠綠立體錢包圖示（`AppIcon.png`），露出綠色金融卡與白色收據並搭配琥珀金硬幣扣環。

---

## 📦 安裝方式（側載 `.ipa`）

- 下載本版本的 **`PostLedger-1.0.0.ipa`**，透過 SideStore / AltStore / LiveContainer 匯入安裝即可使用。
- *(註：若安裝於 LiveContainer 容器內，iOS 原生「捷徑通知自動化」索引可能受容器沙盒限制；若需完整背景捷徑觸發，建議於手機使用獨立側載安裝。)*
