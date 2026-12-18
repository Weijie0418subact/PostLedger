<div align="center">

<img src="docs/app-icon-rounded.png" width="128" height="128" alt="郵袋記帳 PostLedger App Icon" />

# 郵袋記帳 PostLedger

**專為台灣日常收支設計的 iOS 27 ＋ Android (AOS) 雙平台記帳應用程式**

*多銀行帳戶與現金袋左右滑動切換（含微小震動回饋） · 郵局／中信／永豐推播與訂閱費自動帶入 · 依時間預選早／午／晚餐與「其他項目」自訂輸入 · 電子票證 3D 滑動輪播 · 月／週明細 · 載具發票 · 交通季度報表與高鐵車票快選 · 6 款替代 App 圖示*

<p>
  <img src="https://img.shields.io/badge/Latest-iOS%20%26%20AOS%20v2.0.2%20%5Bbuild9%5D-157F63?style=flat-square" alt="iOS & AOS v2.0.2 [build9]" />
  <img src="https://img.shields.io/badge/iOS-27.0%2B%20%7C%20SwiftUI%20%2B%20SwiftData-0A84FF?style=flat-square&logo=apple&logoColor=white" alt="iOS 27.0+" />
  <img src="https://img.shields.io/badge/Android-8.0%2B%20%7C%20Compose%20%2B%20Room-3DDC84?style=flat-square&logo=android&logoColor=white" alt="Android 8.0+" />
  <img src="https://img.shields.io/badge/Banks-郵局%20·%20中信%20·%20永豐-F97316?style=flat-square" alt="Post, CTBC, SinoPac" />
</p>

[快速下載](#-快速下載與安裝) · [核心功能](#-核心亮點總覽) · [替代 App 圖示](#-替代-app-圖示畫廊6-款即時切換) · [電子票證卡面](#-電子票證預設卡面畫廊) · [系統架構](#-雙平台系統資料流架構) · [銀行自動收錄設定](#-銀行推播自動收錄設定郵局中信永豐) · [建置指引](#-雙平台建置測試與無損更新)

</div>

---

## 📦 快速下載與安裝

前往 [GitHub Releases](https://github.com/Weijie0418subact/PostLedger/releases) 下載對應平台與版本安裝檔：

| 平台 | 版本號 | 定位 | 安裝檔 | 系統需求 | 安裝說明 |
| :--- | :--- | :--- | :--- | :--- | :--- |
| **iOS** | **`v2.0.2` `[build9]`** | 最新 iOS 正式版 | [`PostLedger.ipa`](https://github.com/Weijie0418subact/PostLedger/releases/download/v2.0.2/PostLedger.ipa) | iOS 27.0+ | 使用 SideStore / AltStore / LiveContainer 側載覆蓋安裝 |
| **Android (AOS)** | **`v2.0.2` `[build9]`** | 最新 Android 正式版（全面看齊 iOS 2.0.2） | [`PostLedger-AOS-2.0.2.apk`](https://github.com/Weijie0418subact/PostLedger/releases/download/v2.0.2-aos/PostLedger-AOS-2.0.2.apk) | Android 8.0+ (API 26+) | 直接下載覆蓋安裝（允許安裝未知來源應用程式） |

> **雙平台無損升級提醒**：
> - **iOS**：若裝置已安裝舊版郵袋記帳（`ver1.0.x`、`v1.3.0a`、`v1.3.0B`、`v2.0.0`、`v2.0.1-beta` 等），**請勿刪除舊 App**，維持相同 Bundle ID（`com.postledger.app`）直接覆蓋安裝即可無損保留資料並自動完成遷移。
> - **Android**：由 `AOS 1.0.0` 直接覆蓋安裝 `AOS v2.0.2`（`versionCode 9`）將自動執行 Room `v1 → v2` 無損遷移，保留所有歷史帳目、銀行帳戶、電子票證與發票資料。

---

## ✨ 核心亮點總覽

| 模組 | 功能說明（iOS 2.0.2 ＋ Android AOS 2.0.2 雙平台同步提供） |
| :--- | :--- |
| 💼 **總資產看板、多現金袋與滑動觸覺回饋** | 頂部即時彙總 **銀行合計 ＋ 現金餘額 ＋ 電子票證合計**；支援 **多銀行帳戶** 與 **多現金袋**（可自訂鈔票袋／零錢袋並相容舊版現金），主頁銀行、現金袋與電子票證卡片皆支援 **左右滑動快速切換並伴隨微小震動回饋**，並提供一鍵「眼睛」隱藏銀行餘額。 |
| 🔁 **訂閱費自動帶入** | 於 **設定 → 訂閱費自動帶入** 維護 `[訂閱內容] - [訂閱費用] - [訂閱日期]`（如每月 16 日 Disney+ 260 元）；當銀行通知（iOS 捷徑／Android 通知監聽）偵測到同日同金額扣款時，自動帶入「`[訂閱內容] 訂閱費`」並標記待確認。 |
| 🍱 **智慧依時間預選餐別與「其他項目」自訂輸入** | 點擊「記一筆」新增支出時，自動依當下時間預先選取 **早餐費（04:00–10:59）**、**午餐費（11:00–15:59）** 或 **晚餐費（16:00–03:59）**；若選取消費／收入的 **「其他項目」**，會立即展開輸入欄供自訂名稱，若未輸入直接按完成則維持「其他項目」。 |
| ⚡ **三家銀行推播自動收錄** | 全面支援 **中華郵政（行動郵局）**、**中國信託（Home Bank / 中信卡）**、**永豐銀行（行動銀行 / DAWHO 大戶）**；智慧過濾帳戶餘額與 `手續費0元`、擷取帳號／卡號末碼並自動分流入帳至對應銀行錢包，120 秒內防重複入帳。<br>・**iOS**：透過原生 App Intents 捷徑自動化背景匯入，並結合訂閱規則自動辨識。<br>・**Android**：內建 `NotificationListenerService` 直接背景監聽通知自動入帳。 |
| 🔄 **提款／錢包互轉（僅手續費入明細）** | 提款或兩錢包互轉時，**互轉本金僅同步調整雙方餘額，不會虛增月／週消費與收入**；僅跨行手續費（預設 `NT$ 5`，可修改或關閉）計入收支明細，並於升級時自動溯及既往更正舊版互轉紀錄。 |
| 📅 **收支明細「月明細／週明細」** | 支援一鍵切換 **月明細** 與 **週明細（週一至週日）**，提供七日每日消費迷你長條總覽、日期／年月快選、錢包與類型篩選及即時關鍵字搜尋。 |
| 🚇 **電子票證 3D 滑動輪播** | 主頁採用 iOS 27 Apple Pay 風格層疊滑動卡片，即時查看每張卡片的 **`票證類型-卡片名稱`**（如 `悠遊卡-TPASS`、`悠遊卡-可莉`）與最新餘額；點擊標題快速命名、點擊卡片更新餘額，並提供 3 款預設卡面與相簿自訂卡面。 |
| 🚄 **交通季度報表與快速新增車票** | 涵蓋台灣四期季度 **假1（1–2月）、上（3–6月）、假2（7–8月）、下（9–12月）** 與 1–12 月圖表；內建「**快速新增車票**」視窗，提供 4 組高鐵快選（`板橋->雲林[thsr]` `900`、`[自由座]` `870`、`雲林->板橋[thsr]` `900`、`[自由座]` `870`）、**加入統計支出收入開關**（花父母錢時關閉即僅計交通總花費）、**自由座(高鐵)可調差額** 與 **學生／早鳥折扣（預填 88 折可更改）**。 |
| 🧾 **載具發票中心（防誤差排除）** | 內建原生 **Code 39 手機條碼**（`/XXXXXXX`）、紙本電子發票左側 77 碼 QR Code 相機掃描與 CSV 匯入；家人付款或代刷可一鍵排除或連動刪除關聯記帳。 |
| 🎨 **6 款替代 App 圖示、主題色盤與開發 Note** | 內建 6 款 3D 精工 App 圖示可於設定即時更換（iOS `setAlternateIconName` / Android `activity-alias`），搭配 8 款活力預設主題色、每天 21:00 記帳提醒，以及 **設定 → 開發者模式** 本機自動儲存的新功能靈感 Note 備忘錄；「關於」頁與開機頁統一顯示 `v2.0.2` 搭配圓角矩形 `build9` 標籤。 |

---

## 🎨 替代 App 圖示畫廊（6 款即時切換）

前往 **設定 → App 圖示（替代圖標）**，雙平台皆可自由切換以下 6 款同系列立體錢包圖示：

| 郵政經典綠（預設） | 午夜曜黑 | 落日暖橘 | 海鹽晴空藍 | 電光紫羅蘭 | 櫻花蜜桃粉 |
| :---: | :---: | :---: | :---: | :---: | :---: |
| <img src="docs/icons/icon-default.png" width="96" alt="郵政經典綠" /> | <img src="docs/icons/icon-midnight.png" width="96" alt="午夜曜黑" /> | <img src="docs/icons/icon-sunset.png" width="96" alt="落日暖橘" /> | <img src="docs/icons/icon-ocean.png" width="96" alt="海鹽晴空藍" /> | <img src="docs/icons/icon-violet.png" width="96" alt="電光紫羅蘭" /> | <img src="docs/icons/icon-sakura.png" width="96" alt="櫻花蜜桃粉" /> |
| 預設翡翠質感 | 深色霧面金屬 | 暖橘晚霞活力 | 透亮寶石海藍 | 現代潮流霓虹 | 柔和甜美粉彩 |

---

## 🪪 電子票證預設卡面畫廊

新增悠遊卡／一卡通／icash 等電子票證時，系統會隨機挑選以下 **3 款原生無字卡面**，亦可隨時切換或從相簿匯入自訂卡面圖片：

| 青瀾捷影（青藍流線・都會捷運） | 暮光輕軌（暖橘晚霞・海岸列車） | 星夜疾風（午夜霓虹・高鐵光軌） |
| :---: | :---: | :---: |
| <img src="PostLedger/Assets.xcassets/DefaultTransitCard.imageset/DefaultTransitCard.png" width="240" alt="青瀾捷影" /> | <img src="PostLedger/Assets.xcassets/TransitCardSunset.imageset/TransitCardSunset.png" width="240" alt="暮光輕軌" /> | <img src="PostLedger/Assets.xcassets/TransitCardNeonNight.imageset/TransitCardNeonNight.png" width="240" alt="星夜疾風" /> |

---

## 🔀 雙平台系統資料流架構

```mermaid
flowchart LR
    A["郵局 / 中信 / 永豐 推播"] -->|"iOS 捷徑自動化 / Android 通知監聽"| B["銀行通知解析器"]
    B -->|"120秒防重 + 自動分流銀行"| C["多銀行帳戶錢包"]
    D["QR Code / CSV / 手動發票"] --> E["載具發票收件匣"]
    E -->|"入銀行 / 入現金"| C
    E -->|"入現金"| F["獨立現金袋"]
    E -->|"非本人付款排除"| G["不計入個人誤差"]
    H["提款 / 錢包互轉"] -->|"僅本金調餘額 + 手續費入明細"| C
    I["高鐵 / 車票快速新增"] -->|"可選是否計入個人收支"| J["交通月 / 季與車票總花費"]
    C --> K["總資產看板 · 月/週明細 · 統計報表"]
    F --> K
    L["電子票證 3D 滑動輪播"] --> K
```

---

## 📂 專案結構

```text
PostLedger/
├── .github/workflows/release-ipa.yml         # 雙平台 CI：Xcode 27 (iOS IPA) + Ubuntu Gradle (Android APK)
├── docs/                                     # 圓角 App Icon 畫廊與歷史版本開發紀錄
├── PostLedger/                               # 📱 iOS 27 原生 App（Swift 6.0 / SwiftUI / SwiftData）
│   ├── App/                                  # AppContainer（無損遷移＋互轉校正）、PostLedgerApp
│   ├── Intents/                              # 郵局／中信／永豐 iOS 捷徑 App Intents
│   ├── Models/                               # WalletAccount、TransactionRecord、TransitCard、InvoiceRecord、Enums
│   ├── Services/                             # PostNotificationParser、WalletBalanceService、EInvoiceParser、Code39、ThemeManager
│   ├── Views/                                # Dashboard（3D 票證輪播）、Transactions（月／週明細）、Analytics（快速車票）、Invoices、Settings（替代圖示）
│   └── Assets.xcassets/                      # 6 款 AppIcon + 預覽圖 + 3 款電子票證封面
├── PostLedgerTests/                          # iOS XCTest 單元測試
├── PostLedger.xcodeproj/ & project.yml       # Xcode 專案與 XcodeGen 描述檔
└── android/                                  # 🤖 Android 原生 App（AOS 2.0.2 · Kotlin 2.0 / Jetpack Compose / Room v2）
    ├── settings.gradle.kts & build.gradle.kts
    └── app/src/
        ├── main/
        │   ├── AndroidManifest.xml           # 6 組 activity-alias 替代圖示、NotificationListenerService、Deep Link
        │   ├── java/com/postledger/app/
        │   │   ├── data/                     # Room Entities、DAO、PostLedgerDatabase、Enums
        │   │   ├── service/                  # LedgerCalculations、BankNotificationParser、EInvoiceParser、Code39、NotificationListener、Reminder
        │   │   ├── viewmodel/                # PostLedgerViewModel
        │   │   ├── ui/                       # Material 3 Theme、5 分頁 Compose UI（總覽／明細／統計／載具／設定）
        │   │   └── MainActivity.kt
        │   └── res/                          # 6 款 mipmap/drawable 啟動圖示與 3 款電子票證封面
        └── test/java/com/postledger/app/     # Android JVM JUnit 核心邏輯單元測試
```

---

## ⚡ 銀行推播自動收錄設定（郵局／中信／永豐）

### 📱 iOS 27（捷徑自動化）
1. 在 **行動郵局**、**中國信託 Home Bank** 或 **永豐行動銀行／DAWHO** App 內開啟帳務異動／刷卡消費推播通知。
2. 開啟 iPhone **捷徑 App** → **自動化** → 點右上角 **`+`**。
3. 觸發條件選 **收到通知時** → 選擇對應銀行 App → 開啟 **立即執行（不須詢問）**。
4. 加入動作搜尋 **郵袋記帳** → 選擇 **匯入銀行推播通知（郵局／中信／永豐）**。
5. `來源銀行` 維持 **自動偵測**（或指定銀行），綁定 **通知標題** 與 **通知內容** 變數即可自動分流入帳至對應銀行帳戶。

### 🤖 Android（AOS 內建背景監聽）
1. 開啟 **郵袋記帳（Android 版）** → **設定** → **銀行通知自動收錄（郵局／中信／永豐）**。
2. 點擊 **前往系統開啟「通知存取權」**，勾選允許 **郵袋記帳銀行通知自動收錄**。
3. 日後收到行動郵局、中國信託（Home Bank）或永豐銀行／DAWHO 推播時，系統即於背景自動解析金額、收支方向與分類並分流入帳（可於同一頁面使用內建範本測試）。

---

## 🛠️ 雙平台建置、測試與無損更新

### iOS（macOS + Xcode 27）
```bash
xcodebuild -project PostLedger.xcodeproj \
  -scheme PostLedger \
  -configuration Release \
  -sdk iphoneos \
  -derivedDataPath build \
  CODE_SIGN_STYLE=Manual CODE_SIGN_IDENTITY="" CODE_SIGNING_REQUIRED=NO CODE_SIGNING_ALLOWED=NO

rm -rf Payload PostLedger.ipa && mkdir Payload
cp -R build/Build/Products/Release-iphoneos/PostLedger.app Payload/
zip -r PostLedger.ipa Payload && rm -rf Payload
```

### Android（JDK 17 + Gradle 8.9）
```bash
# 執行核心邏輯單元測試
gradle -p android testDebugUnitTest

# 編譯 APK
gradle -p android assembleRelease
# 產出位於 android/app/build/outputs/apk/release/app-release.apk
```

### GitHub Actions 自動發布（雙平台 / 單平台專屬更新）
- 推送雙平台正式版 `v*` 標籤（例如 `git tag v2.1.0 && git push origin v2.1.0`）時，GitHub Actions 會平行執行 `xcode-27`（`PostLedger.ipa`）與 `ubuntu-latest`（`PostLedger-AOS-2.0.2.apk`），同步發布雙平台安裝檔。
- 推送 iOS 專屬更新標籤（例如 `v2.0.2`、`v2.0.1-beta` 或含 `ios`／`beta`）時，會自動略過 Android 編譯，僅發布 iOS `.ipa`。
- 推送 Android 專屬更新標籤（例如 `v2.0.2-aos` 或含 `aos`／`android`）時，會自動略過 iOS 編譯，僅執行 Android 單元測試並建置發布已簽章 `.apk`。

---

## 📜 版本演進紀錄（Releases）

| 版本 | 平台 | 說明 |
| :--- | :--- | :--- |
| **`v2.0.2-aos` (`AOS v2.0.2 [build9]`)** | **Android 專屬正式更新（全面看齊 iOS 2.0.2）** | 完整同步 iOS `2.0.1` ＋ `2.0.2` 全部功能：訂閱費自動帶入（結合 Android 通知監聽）、記帳依時間預選早／午／晚餐、「其他項目」自訂輸入（留空維持「其他項目」）、多現金袋與主頁銀行／現金袋／電子票證左右滑動微小震動、開發者模式靈感 Note、`v2.0.2` 圓角矩形 `build9` 版本標籤與 Room `v1 → v2` 無損遷移（見 [Releases](https://github.com/Weijie0418subact/PostLedger/releases/tag/v2.0.2-aos)） |
| **`v2.0.2` `[build9]`** | **iOS 專屬小改版（Little Upgrade）** | 左右滑動銀行／現金袋／電子票證皆加入微小震動回饋、設定「關於」與開機頁改採 `v2.0.2` 圓角矩形 `build9` 標籤樣式、消費／收入選取「其他項目」支援即時輸入自訂名稱（留空按完成維持「其他項目」）（見 [Releases](https://github.com/Weijie0418subact/PostLedger/releases/tag/v2.0.2)） |
| **`v2.0.1(beta)[build 8]`** | **iOS 專屬測試版（Pre-release）** | 訂閱費自動帶入（`[訂閱內容]-[訂閱費用]-[訂閱日期]` 比對銀行扣款並標記待確認）、記帳依時間自動預選早／午／晚餐費、開發者模式新增靈感 Note 欄位、多現金袋（鈔票／零錢袋並相容舊現金）、主頁銀行／現金左右滑動切換、設定「關於」精簡僅留 App 版本（見 [Releases](https://github.com/Weijie0418subact/PostLedger/releases/tag/v2.0.1-beta)） |
| **`v2.0.0` (`AOS 1.0.0`)** | **iOS 2.0.0 ＋ Android 1.0.0（雙平台正式版）** | 6 款替代 App 圖示切換、全新原生 Android (AOS 1.0.0) 正式登場、雙平台 GitHub Actions 自動編譯發布與新版 README（見 [Releases](https://github.com/Weijie0418subact/PostLedger/releases/tag/v2.0.0)） |
| **`v1.3.0B-beta`** | iOS | 電子票證 `票證類型-卡片名稱`（如 `悠遊卡-TPASS`）顯示修正、主頁一鍵命名與淺色卡面膠囊底框強化 |
| **`v1.3.0a-beta`** | iOS（Pre-release） | 提款／互轉僅手續費入明細（含歷史溯及既往更正）、收支週明細、中信／永豐捷徑支援、iOS 27 電子票證滑動輪播、交通快速新增車票（4 組高鐵快選／父母代付開關／自由座／學生早鳥折扣） |
| **`ver1.0.1d-beta`** | iOS | 銀行餘額隱私眼睛開關、主頁銀行齒輪切換、GitHub Actions 雲端自動打包 |
| **`ver1.0.1c`** | iOS | [ver1.0.1c 開發紀錄](docs/releases/ver1.0.1c/README.md) — 3 款隨機電子票證封面、獨立開發者模式頁與票證總覽頁 |
| **`ver1.0.1b`** | iOS | [ver1.0.1b 開發紀錄](docs/releases/ver1.0.1b/README.md) — 總資產看板、多銀行無損遷移、悠遊卡模組、三鐵輕軌拆分、跨行手續費、開機動畫、分月明細與主題調色盤 |
| **`ver1.0.0`** | iOS | [ver1.0.0 開發紀錄](docs/releases/ver1.0.0/README.md) — 初版雙獨立錢包、行動郵局捷徑、載具發票與交通季報 |
