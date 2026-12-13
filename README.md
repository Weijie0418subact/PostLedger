<div align="center">

<img src="docs/app-icon-rounded.png" width="128" height="128" alt="郵袋記帳 PostLedger App Icon" />

# 郵袋記帳 PostLedger

**專為台灣日常收支設計的 iOS 27 SwiftUI 記帳應用程式**

*多銀行帳戶 · 獨立現金袋 · 行動郵局捷徑自動記帳 · 電子票證卡面 · 載具發票防誤差 · 交通季度統計*

<p>
  <img src="https://img.shields.io/badge/Platform-iOS%2027.0%2B-157F63?style=flat-square&logo=apple&logoColor=white" alt="iOS 27.0+" />
  <img src="https://img.shields.io/badge/Swift-6.0-F05138?style=flat-square&logo=swift&logoColor=white" alt="Swift 6.0" />
  <img src="https://img.shields.io/badge/Framework-SwiftUI%20%2B%20SwiftData-0A84FF?style=flat-square" alt="SwiftUI + SwiftData" />
  <img src="https://img.shields.io/badge/Version-v2.0.0--beta%20(Build%202026.12)-8B5CF6?style=flat-square" alt="v2.0.0-beta" />
  <img src="https://img.shields.io/badge/Dependencies-Zero%20Third--Party-10B981?style=flat-square" alt="Zero Dependencies" />
</p>

[核心亮點](#-核心亮點總覽) · [電子票證卡面](#-電子票證預設卡面畫廊) · [資料流架構](#-系統資料流架構) · [捷徑自動化設定](#-行動郵局-ios-27-捷徑自動記帳設定) · [建置與無損更新](#-mac-建置測試與無損更新)

</div>

---

## ✨ 核心亮點總覽

| 模組 | 功能說明 |
| :--- | :--- |
| 💼 **總資產與多錢包獨立管理** | 頂部即時彙總 **銀行合計 ＋ 現金餘額 ＋ 電子票證合計**；支援於「設定」自由新增多家銀行帳戶（自訂名稱與初始餘額），並從第一版無損遷移保留既有郵局資料。 |
| ⚡ **行動郵局 iOS 27 捷徑自動化** | 內建 `ImportPostNotificationIntent`（與 URL Scheme 備援），在背景自動解析行動郵局推播金額、帳號末碼、商家與轉入／轉出類型，120 秒內防重複入帳，並保留通知原文供手動核對修正。 |
| 🔄 **跨行手續費與錢包互轉** | 支援銀行提款或帳戶互轉同步記帳，內建「跨行提款／轉帳手續費」開關（預設 `NT$ 5`，可自由修改金額或取消勾選免手續費）。 |
| ⚖️ **獨立「校正回歸」餘額盤點** | 每個銀行帳戶與現金錢包皆可各自輸入實際盤點餘額，自動計算盤盈／盤虧差額寫入校正紀錄，僅調整該錢包帳面且不污染日常消費統計。 |
| 🚇 **悠遊卡／電子票證專區** | 支援多張電子票證手動更新餘額、相簿自訂卡面及 3 款內建隨機封面；總覽僅顯示「餘額最高」卡片維持簡潔，點擊卡面進入專屬總覽頁管理全部票證。 |
| 🧾 **載具發票中心（防誤差排除）** | 內建原生 Code 39 手機條碼（`/XXXXXXX`）、紙本電子發票左側 QR Code 相機掃描與 CSV 匯入；遇到家人付款或代刷可一鍵「非本人付款（排除）」或連同關聯記帳同步刪除。 |
| 📊 **台灣交通費月／季專屬報表** | 車票細分為 **台鐵、高鐵、捷運、輕軌、公車／客運**（相容舊版「車票」與「交通」紀錄）；除 1–12 月明細外，另提供台灣學生／上班族專屬四期季度：**假1（1–2月）、上（3–6月）、假2（7–8月）、下（9–12月）**。 |
| 📅 **分月明細瀏覽與 21:00 提醒** | 明細頁提供 `<- YYYY 年 M 月 ->` 互動切換列與快選視窗，即時統計當月總消費／總收入；每天晚上 `21:00` 本地推播提醒輸入本日消費。 |
| 🎨 **主題色調色盤 ＋ 開發者模式** | 內建 8 款年輕活潑主題色、自由調色盤，以及按鈕、箭頭、銀行／現金卡片與圖表獨立配色（所有刪除按鈕強制維持紅色）；開機呈現 Logo 組裝載入動畫，測試工具與 API 同步設定收納於獨立「開發者模式」頁面。 |

---

## 🪪 電子票證預設卡面畫廊

新增悠遊卡／一卡通／icash 等電子票證時，系統會從以下 **3 款原生無字卡面** 中隨機挑選一款作為預設封面，也可透過下拉選單即時切換或從相簿匯入自訂卡面：

| 青瀾捷影（青藍流線・都會捷運） | 暮光輕軌（暖橘晚霞・海岸列車） | 星夜疾風（午夜霓虹・高鐵光軌） |
| :---: | :---: | :---: |
| <img src="PostLedger/Assets.xcassets/DefaultTransitCard.imageset/DefaultTransitCard.png" width="260" alt="青瀾捷影" /> | <img src="PostLedger/Assets.xcassets/TransitCardSunset.imageset/TransitCardSunset.png" width="260" alt="暮光輕軌" /> | <img src="PostLedger/Assets.xcassets/TransitCardNeonNight.imageset/TransitCardNeonNight.png" width="260" alt="星夜疾風" /> |
| `DefaultTransitCard` | `TransitCardSunset` | `TransitCardNeonNight` |

---

## 🔀 系統資料流架構

```mermaid
flowchart LR
    A["行動郵局推播通知"] -->|"iOS 27 捷徑自動化"| B["PostNotificationParser"]
    B -->|"120 秒防重 + 待確認標記"| C["銀行帳戶錢包"]
    D["QR Code / CSV / 手動發票"] --> E["載具發票收件匣"]
    E -->|"入帳至銀行 / 現金"| C
    E -->|"入帳至現金"| F["獨立現金袋"]
    E -->|"家人付款排除 / 連動刪除"| G["不計入資產誤差"]
    C --> H["總資產看板 & 分月明細 & 交通季報"]
    F --> H
    I["悠遊卡 / 電子票證"] --> H
```

---

## 📂 專案結構

```text
PostLedger/
├── docs/
│   └── app-icon-rounded.png                 # README 圓角 App Icon
├── PostLedger/
│   ├── App/
│   │   ├── AppContainer.swift               # SwiftData Schema 與 v1 -> v2 無損自動遷移
│   │   └── PostLedgerApp.swift              # 啟動入口、開機動畫與 URL Scheme 處理
│   ├── Intents/
│   │   ├── ImportPostNotificationIntent.swift # iOS 27 捷徑「匯入行動郵局通知」背景 Intent
│   │   ├── QuickAddTransactionIntent.swift    # Siri / 捷徑「快速記一筆」
│   │   └── PostLedgerShortcuts.swift          # AppShortcutsProvider 註冊
│   ├── Models/
│   │   ├── Enums.swift                      # 錢包類型、收支類型、交通季度、票證封面列舉
│   │   ├── WalletAccount.swift              # 獨立銀行 / 現金帳戶模型
│   │   ├── TransitCard.swift                # 電子票證模型（支援 @externalStorage 卡面）
│   │   ├── CategoryItem.swift               # 消費／收入項目與交通標籤
│   │   ├── TransactionRecord.swift          # 收支與校正回歸明細模型
│   │   └── InvoiceRecord.swift              # 載具發票狀態與連動紀錄模型
│   ├── Services/
│   │   ├── PostNotificationParser.swift     # 行動郵局通知金額／收支／分類解析器
│   │   ├── WalletBalanceService.swift       # 多帳戶餘額、總資產與交通月／季統計引擎
│   │   ├── EInvoiceParser.swift             # 台灣電子發票 77 碼 QR 與 CSV 解析器
│   │   ├── Code39BarcodeRenderer.swift      # 原生 Code 39 手機條碼繪製
│   │   ├── ReminderManager.swift            # 每日 21:00 本地推播提醒排程
│   │   ├── ThemeManager.swift               # 主題色與元件細部配色管理
│   │   ├── EInvoiceAPIService.swift         # 實驗性電子發票 API 用戶端
│   │   ├── KeychainHelper.swift             # iOS Keychain 驗證碼安全存取
│   │   ├── CurrencyFormatter.swift          # 台幣千分位格式化
│   │   └── AppVersionInfo.swift             # App 版號顯示常數
│   ├── Views/
│   │   ├── LaunchSplashView.swift           # Logo 組裝開機載入動畫
│   │   ├── MainTabView.swift                # 五分頁主架構（總覽／明細／統計／載具／設定）
│   │   ├── Dashboard/                       # 總資產看板、餘額最高票證、校正回歸與互轉
│   │   ├── Transactions/                    # 分月明細瀏覽與記帳編輯器
│   │   ├── Analytics/                       # 交通四期季報、月圖表與全部分類圓餅圖
│   │   ├── Invoices/                        # 載具條碼、發票收件匣與相機 QR 掃描
│   │   └── Settings/                        # 銀行／票證管理、主題配色、開發者模式與捷徑教學
│   ├── Assets.xcassets/                     # AppIcon、LaunchLogo 與 3 款電子票證封面
│   └── Info.plist
├── PostLedgerTests/                         # XCTest 單元測試（通知解析、餘額季報、發票解碼）
├── PostLedger.xcodeproj/
├── project.yml                              # XcodeGen 專案描述檔
└── .gitignore
```

---

## ⚡ 行動郵局 iOS 27 捷徑自動記帳設定

1. 開啟 **行動郵局 App** → 右下角 **更多** → **設定** → **通知設定** → 開啟 **存簿儲金帳務異動推播通知**。
2. 開啟 iPhone 內建 **捷徑 App** → 切換至 **自動化** 分頁 → 點右上角 **`+`**。
3. 觸發條件選擇 **收到通知時** → App 選擇 **行動郵局** → 開啟 **立即執行**（可關閉執行通知）。
4. 加入動作搜尋 **郵袋記帳** → 選擇 **匯入行動郵局通知**。
5. 將 `通知標題` 綁定捷徑輸入的 **標題**、`通知內容` 綁定捷徑輸入的 **內文**（`通知時間` 留空即可），返回即自動儲存生效。

---

## 🛠️ Mac 建置、測試與無損更新

### 環境需求
- **Xcode 27+**（`Swift 6.0`、`iOS 27.0 SDK`，無任何第三方依賴套件）
- 若需以 XcodeGen 重新產生專案檔，可於專案根目錄執行 `xcodegen generate`。

### 1. 下載或更新原始碼
```bash
# 初次下載
git clone https://github.com/Weijie0418subact/PostLedger.git
cd PostLedger

# 後續更新
git pull
```

### 2. 執行單元測試（Xcode）
打開 `PostLedger.xcodeproj`，任選一台 iPhone 模擬器按下 **`Cmd + U`**，即可驗證 `PostNotificationParserTests`、`WalletBalanceAndQuarterTests` 與 `EInvoiceParserTests`。

### 3. 打包免簽章 `.ipa`（供 SideStore / AltStore / LiveContainer 使用）
```bash
xcodebuild -project PostLedger.xcodeproj \
  -scheme PostLedger \
  -configuration Release \
  -sdk iphoneos \
  -derivedDataPath build \
  CODE_SIGN_STYLE=Manual \
  CODE_SIGN_IDENTITY="" \
  CODE_SIGNING_REQUIRED=NO \
  CODE_SIGNING_ALLOWED=NO

rm -rf Payload PostLedger.ipa
mkdir Payload
cp -R build/Build/Products/Release-iphoneos/PostLedger.app Payload/
zip -r PostLedger.ipa Payload
rm -rf Payload
```

> **無損保留舊資料提醒**：更新安裝新版 `PostLedger.ipa` 時，**請勿刪除手機或平板上原本的舊版 App**，維持相同的 Bundle Identifier 直接覆蓋安裝，即可完整保留既有的郵局餘額、現金帳目與發票紀錄。

---

## 📜 版本演進紀錄（Releases）

| 版本 | 開發階段 | 說明文件 | 備註 |
| :--- | :--- | :--- | :--- |
| **`ver1.0.0`** | 第 1 ＋ 第 2 階段 | [ver1.0.0 開發紀錄](docs/releases/ver1.0.0/README.md) | 初版雙獨立錢包、行動郵局捷徑、載具發票、交通季報、Xcode 27 實機編譯修正與 App Icon |
| **`ver1.0.1b`** | 第 3 階段 | [ver1.0.1b 開發紀錄](docs/releases/ver1.0.1b/README.md) | 總資產看板、多銀行無損遷移、悠遊卡模組、三鐵輕軌拆分、跨行手續費、開機動畫、分月明細、主題調色盤與開發者模式 |
| **`ver1.0.1c`** | 第 4 階段 | [ver1.0.1c 開發紀錄](docs/releases/ver1.0.1c/README.md) | 3 款隨機電子票證封面、QR 按鈕修復、獨立開發者模式頁、主頁精簡單卡 ＋ 票證總覽頁 |
| **`ver1.0.1d` (`v2.0.0-beta`)** | 第 5 階段（最新） | 本頁 README | 銀行餘額隱私眼睛開關、主頁銀行齒輪切換、GitHub Actions 雲端自動打包（見 [Releases](https://github.com/Weijie0418subact/PostLedger/releases)） |
