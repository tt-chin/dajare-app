# RELEASE_PREPARATION.md — 上架準備與待決定事項

狀態：**等待 code owner 決定**（2027-01-01）。這份文件不是規格依據，也不改變任務順序。決定後再更新對應的規格，並另外實作。

條款內容於 2027-01-01 查閱官方網頁，屬於整理，不是法律意見。上架前要再確認一次。

## 需要決定的事項
| # | 事項 | 建議 | 急迫性 |
|---|---|---|---|
| 1 | AI 服務是否更換 | 正式上架前不使用 Gemini，先選定替代做法 | **最高**，影響核心功能 |
| 2 | 使用者資料的刪除方式 | 在設定加入「刪除全部紀錄」 | 高 |
| 3 | 營運 log 的保存期限 | 30 天 | 中 |
| 4 | 監護人同意與隱私權政策 | 首次啟動時由監護人確認；設定中可查看政策 | 高 |
| 5 | App Store 分類與上架地區 | 先只在日本上架；是否使用兒童類別由 code owner 決定 | 高 |

## 1. AI 服務
### 問題
[Gemini API 附加條款](https://ai.google.dev/gemini-api/terms)規定，不得用於以未滿 18 歲的人為對象，或他們可能會使用的 app。[Google Cloud 的服務條款](https://cloud.google.com/terms/service-terms)對生成式 AI 也有相同限制，所以改用 Google Cloud 版的 Gemini 不能解決。

本 app 的對象是 6～12 歲，後端以 `GEMINI_API_KEY` 呼叫 Gemini（`functions/src/gemini.ts`），看起來與條款牴觸。這也與 `AGENTS.md` 凍結的正式環境流程衝突，因此需要 code owner 決定。

### 選項
| 做法 | 條款對兒童的要求 | 優點 | 缺點 |
|---|---|---|---|
| A. 改用 Anthropic Claude API | [允許](https://support.claude.com/en/articles/9307344-responsible-use-of-anthropic-s-models-guidelines-for-organizations-serving-minors)，但要有年齡與內容的保護措施、遵守兒童隱私法規，並告知使用者正在與 AI 互動 | 保留 AI 評語；主要只改後端 | 需重新測試判定品質、費用與速度 |
| B. 改用 OpenAI API | 未成年人使用需[監護人同意](https://openai.com/policies/services-agreement/)；處理未滿 13 歲的個人資料前，要先啟用[零資料保留](https://developers.openai.com/api/docs/guides/safety-checks/under-18-api-guidance) | 保留 AI 評語；主要只改後端 | 零資料保留需確認能否取得；同樣要重新測試 |
| C. 不使用生成式 AI，以規則判定 | 不受生成式 AI 條款限制 | 不把輸入傳給第三方；沒有 AI 費用 | 評語固定；同音與諧音的判斷較弱，需要重新設計 |
| D. 向 Google 確認或取得書面例外 | 依 Google 回覆 | 若獲准，不必改程式 | 不確定能否獲准與需要多久 |

### 建議
1. 先以同一組ダジャレ比較 A、B 的判定品質、費用與速度，再決定。C 作為備案。
2. 決定前，不要讓兒童使用接到 Gemini 的版本，包含 TestFlight。
3. 更換時保留現有的回傳格式、分數範圍、安全檢查與頻率限制，Flutter 不需要知道使用哪個服務。

## 2. 使用者資料的刪除
### 現況
- 図鑑保存在 `users/{uid}/dajareEntries`，每位使用者最多 100 筆；頻率限制保存在 `users/{uid}/rateLimits`。
- Firestore rules 不允許用戶端刪除，app 也沒有刪除功能。
- 使用者刪除 app 後，伺服器上的資料仍會保留。

### 選項
| 做法 | 優點 | 缺點 |
|---|---|---|
| **A. 設定中的「刪除全部紀錄」（建議）** | 使用者可以自己立即刪除 | 需要新增 callable、確認畫面與測試 |
| B. 寫信要求刪除 | 不必改程式 | 匿名帳號難以確認是哪一位使用者 |
| C. 長期未使用時自動刪除 | 清除被遺忘的資料 | 需要排程，也要先告知使用者 |

建議先做 A，由後端依已驗證的 UID 刪除，不接受用戶端傳入的 UID。刪除入口應放在監護人確認之後，避免兒童誤刪。C 可在上架後再評估。

需要一併決定：刪除時是否也刪除匿名帳號，以及是否保留當日的頻率限制，避免藉由刪除來重設每日次數。

## 3. 營運 log
程式目前只記錄錯誤階段與安全的錯誤代碼，不記錄兒童輸入的內容。

Cloud Logging 的 `_Default` [預設保留 30 天](https://docs.cloud.google.com/logging/quotas)，可設定為 1～3650 天。建議維持 30 天，並在 Console 確認實際設定；隱私權政策也寫明相同期限。

## 4. 監護人同意與隱私權政策
[App Store 審查指南](https://developer.apple.com/app-store/review/guidelines/)要求：
- 收集或傳送未成年人個人資料的 app，以及兒童類別的 app，必須有隱私權政策。
- 把個人資料交給第三方，包含第三方 AI，必須清楚告知並取得明確同意。

使用者輸入的文字可能含有個人資料，所以建議依這項要求處理。app 目前沒有隱私權政策，也沒有告知或同意畫面。

建議：
- 首次啟動時，由監護人確認「輸入的文字會傳給 AI 服務判定」後才能開始。
- 設定中加入隱私權政策。需要離開 app 的連結，放在監護人確認之後。
- 說明語音輸入如何處理。目前程式沒有指定只在裝置上辨識，語音可能會傳給 Apple 或 Google，需要確認後如實揭露。

監護人確認畫面不一定等於法律上的監護人同意，做法要依上架地區的法律確認。

## 5. 分類與地區
- App Store 中「兒童適用」一類的用語，只有兒童類別的 app 可以使用。加入後，之後的更新也必須持續符合兒童類別的規定。
- 上架地區越多，要遵守的兒童隱私法規越多，例如美國的 COPPA。建議先只在日本上架，之後再擴大。

## 其他上架項目
以下不需要先決定，可在 Task 15 處理。

| 項目 | 現況 | 需要做的事 |
|---|---|---|
| App Check | `enforceAppCheck` 為 `false`；iOS 專案沒有 `.entitlements` 檔 | 加入 App Attest capability，[環境設為 production](https://firebase.google.com/docs/app-check/ios/app-attest-provider)；以 TestFlight 確認流量後再啟用強制驗證 |
| 隱私清單 | iOS 專案本身沒有 `PrivacyInfo.xcprivacy` | 確認是否需要，並與 App Store 的隱私揭露一致 |
| 啟動畫面 | 仍是 Flutter 預設的佔位圖 | 更換為正式圖片 |
| iPad | 專案設定支援 iPad，尚未驗證 | 驗證 iPad，或改為只支援 iPhone |
| App 大小 | IPA 約 122MB，主要來自角色立繪 | 評估縮小圖片 |
| 商店資料 | 尚未準備 | 截圖、說明、年齡分級、支援網址 |
| Android | 目前不在驗證範圍 | 首次只上架 iOS，或另行安排驗證 |

## 與其他任務的關係
- 任務順序不變：Task 18 → 19 → 20 → 21 → 15。
- AI 服務若更換，應在 Task 21 之前完成，因為 Task 21 要驗證實際上架的版本。
- 監護人確認與刪除功能會新增畫面或入口，而 Task 20 的 UI 範圍已凍結，所以建議另立任務，不加入 Task 20。

## 請 code owner 決定
- [ ] AI 服務：A／B／C／D
- [ ] 刪除方式：A／B／C，以及是否一併刪除匿名帳號
- [ ] log 保存期限：30 天或其他
- [ ] 是否加入監護人確認畫面
- [ ] 上架地區，以及是否使用兒童類別
- [ ] 以上工作要另立哪些任務，排在哪裡
