<div align="center">

<img src="docs/app-icon-rounded.png" width="128" height="128" alt="郵袋記帳 PostLedger App Icon" />

# 郵袋記帳 PostLedger

**專為台灣日常收支打造的專業級 iOS ＋ Android 雙平台原生記帳應用程式**

*iCloud 雲端備份與 JSON／CSV 無損匯出匯入 · 多銀行帳戶與多現金袋觸覺滑動輪播 · 郵局／中信／永豐推播與訂閱費自動帶入 · 依時段智慧預選餐別與自訂分類 · 電子票證 3D 層疊輪播 · 雙 QR 防誤判載具發票中心 · 交通四期季報與高鐵快選 · 6 款精工替代 App 圖示*

<p>
  <img src="https://img.shields.io/badge/iOS_Stable-v3.1.1_%5Bbuild13%5D-157F63?style=flat-square&logo=apple&logoColor=white" alt="iOS v3.1.1 [build13] Stable" />
  <img src="https://img.shields.io/badge/iOS_Support-18.0%2B_%EF%BD%9E_27.0%2B_%7C_Swift_6_%2B_SwiftData-0A84FF?style=flat-square" alt="iOS 18.0+ ~ 27.0+" />
  <img src="https://img.shields.io/badge/Android-v3.0.0_%5Bbuild10%5D_%7C_Compose_%2B_Room-3DDC84?style=flat-square&logo=android&logoColor=white" alt="Android v3.0.0 [build10]" />
  <img src="https://img.shields.io/badge/Banks-郵局_·_中信_·_永豐-F97316?style=flat-square" alt="Post, CTBC, SinoPac" />
</p>

[快速下載](#-快速下載與安裝) · [v3.0.0 核心亮點](#-核心亮點總覽) · [iCloud 備份與資料遷移](#-icloud-雲端備份與資料匯出匯入ios-300) · [替代 App 圖示](#-替代-app-圖示畫廊6-款即時切換) · [電子票證卡面](#-電子票證預設卡面畫廊) · [系統架構](#-系統資料流架構) · [銀行自動收錄設定](#-銀行推播自動收錄設定郵局中信永豐) · [建置與測試](#-雙平台建置測試與無損更新) · [版本紀錄](#-版本演進紀錄releases)

</div>

---

## 📦 快速下載與安裝

前往 [GitHub Releases](https://github.com/Weijie0418subact/PostLedger/releases) 下載最新穩定版安裝檔：

| 平台 | 最新版本 | 定位 | 安裝檔 | 系統需求 | 安裝與升級方式 |
| :--- | :--- | :--- | :--- | :--- | :--- |
| **iOS** | **`v3.1.1` `[build13]` (Stable)** | 最新 iOS 正式穩定版 | [`PostLedger.ipa`](https://github.com/Weijie0418subact/PostLedger/releases/download/v3.1.1/PostLedger.ipa) | iOS 18.0 – iOS 27.0+ | 透過 SideStore / AltStore / LiveContainer 側載覆蓋安裝 |
| **Android (AOS)** | **`v3.0.0` `[build10]` (Stable)** | 最新 Android 正式版 | [`PostLedger-AOS-3.0.0.apk`](https://github.com/Weijie0418subact/PostLedger/releases/download/v3.0.0-aos/PostLedger-AOS-3.0.0.apk) | Android 8.0+ (API 26+) | 直接下載 APK 覆蓋安裝（允許安裝未知來源應用程式） |

> **無損升級與資料保護提醒**：
> - **直接覆蓋升級**：若裝置已安裝舊版郵袋記帳（`v1.x`、`v2.0.x`），**請勿先刪除舊 App**，維持相同 Bundle ID（`com.postledger.app`）直接覆蓋安裝即可 100% 保留所有帳目並自動完成架構升級。
> - **跨裝置換機備份（iOS `v3.0.0+`）**：前往 **設定 → 備份與還原**，可連結 **iCloud 雲碟資料夾** 開啟每日自動備份，或匯出 `.json` 全資料備份檔傳送至新裝置一鍵無損還原。

---

## ✨ 核心亮點總覽

| 模組 | 功能說明 |
| :--- | :--- |
| ☁️ **iCloud 雲端備份與資料匯出／匯入** *(iOS 3.0 新功能)* | 內建雙分頁 **「備份與還原」** 中心：<br>・**iCloud 備份**：支援連結「iCloud 雲碟」備份資料夾（相容官方簽章與 SideStore／AltStore／LiveContainer 側載環境），提供**立即備份**、**每日自動備份**（自動保留近 15 份自動快照）與雲端快照預覽還原。<br>・**資料匯出／匯入**：支援 **JSON 全資料無損封裝匯出**（涵蓋錢包、收支、發票、電子票證自訂圖片、訂閱規則與主題設定）與 **Excel／Numbers 相容 UTF-8 BOM `.csv` 收支報表匯出**；匯入前提供完整筆數預覽，可選 **「智慧合併匯入」** 或 **「完整覆蓋還原」**。 |
| 💼 **總資產看板、多銀行／多現金袋與隱藏復原** | 頂部即時彙總 **銀行合計 ＋ 現金餘額 ＋ 電子票證合計**；支援 **多銀行帳戶** 與 **多現金袋**（如鈔票袋／零錢袋／備用金），主頁卡片支援水平滑動切換與細膩觸覺回饋（`.sensoryFeedback`）。帳戶可隨時設為「從總覽隱藏（保留歷史帳目）」或一鍵恢復顯示；開啟「眼睛」隱私模式時同步遮罩卡片餘額、待確認通知原文與餘額校正明細。 |
| ⚡ **三家銀行推播智慧收錄與訂閱費自動帶入** | 全面支援 **中華郵政（行動郵局）**、**中國信託（Home Bank／中信卡）**、**永豐銀行（行動銀行／DAWHO）**：<br>・精準過濾有無千分位之帳戶餘額、`手續費0元` 與純外幣通知，正確辨識數字開頭商家（如 `50嵐`、`85度C`）與跨年時間（`12/31 → 01/01`），並優先依據通知標題分流銀行避免商家撞名。<br>・搭配 **設定 → 訂閱費自動帶入**（每月 1–31 日，月底自動對齊大小月／閏年），偵測同日同金額扣款即自動標註「`[訂閱內容] 訂閱費`」並提醒確認。 |
| 🍱 **依時段預選餐別與收支分類完整管理** | 新增支出時自動依當下時段預選 **早餐費（04:00–10:59）**、**午餐費（11:00–15:59）** 或 **晚餐費（16:00–03:59）**；選取 **「其他項目」** 時即時展開自訂名稱輸入欄（留空按完成則維持「其他項目」）。自訂收支分類支援防重複命名檢查與事後編輯（改名與換圖示自動同步歷史帳目）。 |
| 🔄 **提款／錢包互轉與集中化關聯完整性** | 提款或跨錢包轉帳時，**互轉本金僅調整雙方餘額而不虛增月／週收支**，僅選填之跨行手續費計入支出明細；刪除互轉紀錄時自動連動清除手續費，刪除任何發票關聯記帳時自動將載具發票退回「待確認」，修改錢包名稱時自動同步所有歷史明細標籤。 |
| 📅 **收支明細（月明細／週明細）與餘額校正** | 一鍵切換 **月明細** 與 **週明細（週一至週日＋七日消費迷你長條圖）**，支援已啟用與已隱藏錢包篩選、類型篩選與全文檢索；各錢包獨立提供 **「餘額校正」** 盤點差額並完整保留小數點精度。 |
| 🚇 **電子票證 3D 層疊輪播** | Apple Pay 風格 3D 滑動輪播，以 **`票證類型-卡片名稱`**（如 `悠遊卡-TPASS`）即時呈現餘額；內建 3 款精選無字卡面並支援從相簿匯入自訂圖片（隨備份檔完整封裝保存）。 |
| 🚄 **交通四期季報與高鐵車票快選** | 依台灣學期與假期劃分 **假1（1–2月）、上（3–6月）、假2（7–8月）、下（9–12月）** 與 1–12 月圖表；內建「快速新增車票」（4 組高鐵快選、自由座可調差額、學生／早鳥折數計算，以及「加入統計支出收入」父母代付開關）。 |
| 🧾 **載具發票中心（雙 QR 智慧防誤判）** | 內建原生 **Code 39 財政部手機條碼**；相機掃描自動過濾右側 `**` 續頁碼並即時提示對準左側主 QR Code，完整解析財政部左方 QR 規格（UTF-8／Big5／Base64 品項）與多編碼（UTF-8／Big5／財政部 `M\|D`）CSV 匯入。 |
| 🎨 **6 款替代 App 圖示與全元件主題色盤** | 內建 6 款 3D 立體錢包替代圖示、8 款預設主題色與按鈕／箭頭／銀行卡／現金卡／圖表獨立配色，搭配動態時間每日記帳提醒與開發靈感 Note。 |

---

## ☁️ iCloud 雲端備份與資料匯出／匯入（iOS 3.0.0）

前往 **設定 → 備份與資料管理 → 備份與還原**，頂部可切換兩大功能分頁：

### 1. iCloud 備份
1. 點擊 **「選擇 iCloud 雲碟備份資料夾」**，於系統檔案選擇器切換至 **iCloud 雲碟（iCloud Drive）**，新建或選取專用資料夾（例如 `PostLedger 備份`）後點選右上角「打開」。
2. 系統會透過 iOS Security-Scoped Bookmark 安全保存資料夾授權並立即建立首份雲端備份（無論使用 Apple Developer 簽章或 SideStore／AltStore／LiveContainer 側載皆可正常運作）。
3. 開啟 **「每日自動備份至 iCloud」** 後，每日開啟 App 時將自動建立雲端快照（自動快照最多保留最新 15 份，手動快照則永久保留）。
4. 點擊清單內任一雲端快照，即可檢視備份統計並選擇 **智慧合併匯入** 或 **完整覆蓋還原**。

### 2. 資料匯出／匯入
- **匯出完整備份檔（`.json`）**：單一 JSON 檔案完整封裝所有錢包、收支與互轉紀錄、載具發票、電子票證（含 Base64 自訂卡面圖片）、訂閱規則、自訂分類與主題／提醒偏好。
- **匯出收支明細報表（`.csv`）**：自動附加 UTF-8 BOM 檔頭，直接以 Microsoft Excel、Apple Numbers 或 Google Sheets 開啟繁體中文不亂碼。
- **匯入備份檔（`.json`）**：匯入前先預覽備份時間、來源版本與各類別筆數，支援安全無損的「智慧合併匯入」與換機專用的「完整覆蓋還原（含二次確認防護）」。

---

## 🎨 替代 App 圖示畫廊（6 款即時切換）

前往 **設定 → App 圖示（替代圖標）**，雙平台皆可自由切換以下 6 款立體錢包圖示：

| 郵政經典綠（預設） | 午夜曜黑 | 落日暖橘 | 海鹽晴空藍 | 電光紫羅蘭 | 櫻花蜜桃粉 |
| :---: | :---: | :---: | :---: | :---: | :---: |
| <img src="docs/icons/icon-default.png" width="96" alt="郵政經典綠" /> | <img src="docs/icons/icon-midnight.png" width="96" alt="午夜曜黑" /> | <img src="docs/icons/icon-sunset.png" width="96" alt="落日暖橘" /> | <img src="docs/icons/icon-ocean.png" width="96" alt="海鹽晴空藍" /> | <img src="docs/icons/icon-violet.png" width="96" alt="電光紫羅蘭" /> | <img src="docs/icons/icon-sakura.png" width="96" alt="櫻花蜜桃粉" /> |
| 預設翡翠質感 | 深色霧面金屬 | 暖橘晚霞活力 | 透亮寶石海藍 | 現代潮流霓虹 | 柔和甜美粉彩 |

---

## 🪪 電子票證預設卡面畫廊

新增悠遊卡／一卡通／icash／TPASS 等電子票證時，系統會隨機挑選以下 **3 款原生無字卡面**，亦可隨時切換或從相簿匯入自訂卡面圖片：

| 青瀾捷影（青藍流線・都會捷運） | 暮光輕軌（暖橘晚霞・海岸列車） | 星夜疾風（午夜霓虹・高鐵光軌） |
| :---: | :---: | :---: |
| <img src="PostLedger/Assets.xcassets/DefaultTransitCard.imageset/DefaultTransitCard.png" width="240" alt="青瀾捷影" /> | <img src="PostLedger/Assets.xcassets/TransitCardSunset.imageset/TransitCardSunset.png" width="240" alt="暮光輕軌" /> | <img src="PostLedger/Assets.xcassets/TransitCardNeonNight.imageset/TransitCardNeonNight.png" width="240" alt="星夜疾風" /> |

---

## 🔀 系統資料流架構

```mermaid
flowchart LR
    A["郵局 / 中信 / 永豐 推播"] -->|"iOS 捷徑自動化 / Android 通知監聽"| B["智慧銀行通知解析引擎"]
    B -->|"防重 + 標題優先分流 + 訂閱比對"| C["多銀行帳戶"]
    D["雙 QR 防誤判掃描 / 多編碼 CSV"] --> E["載具發票中心"]
    E -->|"發票入帳 / 刪除自動退回待確認"| C
    E -->|"發票入帳"| F["多現金袋"]
    E -->|"排除發票"| G["不計入個人帳面"]
    H["提款 / 錢包互轉"] -->|"本金調餘額 + 手續費連動管理"| C
    I["快速新增車票"] -->|"可選是否計入個人收支"| J["交通月報 / 四期季報"]
    C --> K["總資產看板 · 月/週明細 · 分類統計"]
    F --> K
    L["電子票證 3D 輪播"] --> K
    K <-->|"每日自動快照 / 無損還原"| M["iCloud 雲碟備份 & JSON / CSV 匯出匯入"]
```

---

## 📂 專案結構

```text
PostLedger/
├── .github/workflows/release-ipa.yml         # CI/CD：Xcode 27 (XCTest + iOS IPA) & Ubuntu Gradle (JUnit + Android APK)
├── docs/                                     # 圖示畫廊與歷史版本紀錄
├── PostLedger/                               # 📱 iOS 原生 App（Swift 6.0 / SwiftUI / SwiftData · 支援 iOS 18.0 ~ 27.0+）
│   ├── App/                                  # AppContainer（資料庫容錯封存＋無損遷移）、PostLedgerApp（URL Scheme＋自動備份）
│   ├── Intents/                              # 郵局／中信／永豐推播匯入與快速記帳 App Intents
│   ├── Models/                               # WalletAccount、TransactionRecord、TransitCard、InvoiceRecord、CategoryItem、SubscriptionRule、Enums
│   ├── Services/                             # BackupService、WalletBalanceService、PostNotificationParser、EInvoiceParser、Code39、CurrencyFormatter、ReminderManager、ThemeManager
│   ├── Views/                                # Dashboard、Transactions、Analytics、Invoices（雙 QR 智慧掃描）、Settings（含 BackupAndRestoreView）
│   └── Assets.xcassets/                      # 6 款 AppIcon + 預覽圖 + 3 款電子票證封面
├── PostLedgerTests/                          # iOS XCTest 單元測試（發票 QR/CSV、銀行通知邊界、餘額完整性與備份還原測試）
├── PostLedger.xcodeproj/ & project.yml       # Xcode 專案與 XcodeGen 設定檔
└── android/                                  # 🤖 Android 原生 App（Kotlin 2.0 / Jetpack Compose / Room v2）
```

---

## ⚡ 銀行推播自動收錄設定（郵局／中信／永豐）

### 📱 iOS（捷徑自動化）
1. 在 **行動郵局**、**中國信託 Home Bank** 或 **永豐行動銀行／DAWHO** App 內開啟帳務異動／刷卡消費推播通知。
2. 開啟 iPhone **捷徑 App** → **自動化** → 點選右上角 **`+`**。
3. 觸發條件選擇 **收到通知時** → 選擇對應銀行 App → 勾選 **立即執行（不須詢問）**。
4. 加入動作搜尋 **郵袋記帳** → 選擇 **匯入銀行推播通知（郵局／中信／永豐）**。
5. `來源銀行` 維持 **自動偵測**（或指定銀行），綁定 **通知標題** 與 **通知內容** 即可自動分流入帳（亦可隨時至 App 內 **設定 → 銀行通知捷徑設定與測試** 預覽解析效果）。

### 🤖 Android（內建背景通知監聽）
1. 開啟 **郵袋記帳（Android 版）** → **設定** → **銀行通知自動收錄（郵局／中信／永豐）**。
2. 點擊 **前往系統開啟「通知存取權」**，允許 **郵袋記帳** 讀取通知後，收到三家銀行推播即於背景自動解析入帳。

---

## 🛠️ 雙平台建置、測試與無損更新

### iOS（macOS + Xcode 27 / Swift 6.0）
```bash
# 編譯免簽章 Release App 並打包 PostLedger.ipa
xcodebuild -project PostLedger.xcodeproj \
  -scheme PostLedger \
  -configuration Release \
  -sdk iphoneos \
  -destination 'generic/platform=iOS' \
  -derivedDataPath build \
  CODE_SIGN_STYLE=Manual CODE_SIGN_IDENTITY="" CODE_SIGNING_REQUIRED=NO CODE_SIGNING_ALLOWED=NO

rm -rf Payload PostLedger.ipa && mkdir Payload
cp -R build/Build/Products/Release-iphoneos/PostLedger.app Payload/
zip -r PostLedger.ipa Payload && rm -rf Payload
```

### Android（JDK 17 + Gradle 8.9）
```bash
gradle -p android testDebugUnitTest
gradle -p android assembleRelease
```

---

## 📜 版本演進紀錄（Releases）

| 版本 | 平台 | 說明 |
| :--- | :--- | :--- |
| **`v3.1.1` `[build13]` (Stable)** | iOS | 重構「收支明細」頂部收合架構為純 SwiftUI 彈性過渡動畫，徹底修正上滑跳針震盪，並全面優化下滑展開與右下角搜尋按鈕點擊的流暢過渡（見 [Releases](https://github.com/Weijie0418subact/PostLedger/releases/tag/v3.1.1)） |
| **`v3.1.0` `[build12]` (UNStable)** | iOS | 「收支明細」新增上滑自動隱藏頂部導覽列／搜尋欄／月週切換條（保留統計卡片與篩選列）、收起後右下角浮現快捷「搜尋」與「加一筆」圓形按鈕，以及「週明細」點擊一～日長條圖平滑跳轉當日消費明細（見 [Releases](https://github.com/Weijie0418subact/PostLedger/releases/tag/v3.1.0)） |
| **`v3.0.1` `[build11]` (Stable)** | iOS | 徹底修復捷徑自動偵測銀行推播於主頁確認後在明細中找不到的問題：完整支援 3 碼／4 碼補零民國年（`115/...`、`0115/...`）與西元曆法鎖定、防範無效捷徑時間戳與促銷到期日誤抓、內建升級自動修復既有異常日期紀錄；「收支明細」待確認篩選與全文搜尋改為跨月份顯示，主頁待確認橫幅同步顯示交易日期時間（見 [Releases](https://github.com/Weijie0418subact/PostLedger/releases/tag/v3.0.1)） |
| **`v3.0.0` `[build10]` (Stable)** | Android  | 新增 **設定 → 備份與還原**；升級紙本發票雙 QR Code 防誤判掃描與財政部左方 QR（UTF-8／Big5／Base64）／多編碼 CSV 解析；強化銀行推播解析精準度（無千分位餘額、`50嵐`/`85度C`、外幣過濾、跨年時間、標題優先防撞名、修正 `交易訊息` 與 `跨行轉出` 分類）；新增隱藏銀行／現金袋一鍵恢復顯示、錢包與自訂分類改名同步歷史明細、集中化發票與互轉手續費連動刪除、小數點精度完整保留、隱私模式遮罩強化、全站專業術語統一） |
| **`v3.0.0` `[build10]` (Stable)** | iOS | 新增 **設定 → 備份與還原**（**iCloud 雲端備份**＋每日自動快照＋**JSON 無損匯出／匯入**＋**Excel 相容 CSV 報表**）；升級紙本發票雙 QR Code 防誤判掃描與財政部左方 QR（UTF-8／Big5／Base64）／多編碼 CSV 解析；強化銀行推播解析精準度（無千分位餘額、`50嵐`/`85度C`、外幣過濾、跨年時間、標題優先防撞名、修正 `交易訊息` 與 `跨行轉出` 分類）；新增隱藏銀行／現金袋一鍵恢復顯示、錢包與自訂分類改名同步歷史明細、集中化發票與互轉手續費連動刪除、小數點精度完整保留、隱私模式遮罩強化、全站專業術語統一，並支援 **iOS 18.0 – iOS 27.0+**（見 [Releases](https://github.com/Weijie0418subact/PostLedger/releases/tag/v3.0.0)） |
| **`v2.0.2-aos` (`AOS v2.0.2 [build9]`)** | Android  | 同步訂閱費自動帶入、依時間預選餐別、「其他項目」自訂輸入、多現金袋、滑動觸覺回饋、開發靈感 Note 與 Room `v1 → v2` 無損遷移（見 [Releases](https://github.com/Weijie0418subact/PostLedger/releases/tag/v2.0.2-aos)） |
| **`v2.0.2` `[build9]`** | iOS  | 卡片左右滑動微小震動回饋、圓角矩形 build 版本標籤、「其他項目」即時自訂輸入（見 [Releases](https://github.com/Weijie0418subact/PostLedger/releases/tag/v2.0.2)） |
| **`v2.0.1(beta)[build 8]`** | iOS  | 訂閱費自動帶入、依時間預選早／午／晚餐、多現金袋、主頁銀行／現金左右滑動切換與開發者備忘錄（見 [Releases](https://github.com/Weijie0418subact/PostLedger/releases/tag/v2.0.1-beta)） |
| **`v2.0.0` (`AOS 1.0.0`)** | 雙平台 | 6 款替代 App 圖示切換、原生 Android 版登場與雙平台 GitHub Actions 自動編譯發布（見 [Releases](https://github.com/Weijie0418subact/PostLedger/releases/tag/v2.0.0)） |
| **`v1.3.0B-beta` <br> `v1.3.0a-beta`** | iOS | 電子票證 `票證類型-卡片名稱` 顯示、提款互轉僅手續費入明細、週明細、中信／永豐捷徑、3D 票證輪播與高鐵快速新增車票 |
| **`ver1.0.1d`<br>  `ver1.0.1c`<br>`ver1.0.1b`<br>`ver1.0.0`** | iOS | 初版雙錢包、行動郵局捷徑、載具發票、交通四期季報、總資產看板、多銀行遷移與主題色盤 |
