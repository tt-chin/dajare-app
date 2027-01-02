# DEVELOPMENT_PLAN.md — 規格凍結 v2
Codex 一次只實作一個任務，完成後停下來等待審查。

01 Flutter 初始化 — 最小的 iOS/Android app；不含 Firebase/Gemini/最終 UI。
02 結構 + Home — 凍結的三個 Home 操作。
03 文字輸入 — 驗證/可顯示載入中/模擬結果。
04 Firebase Flutter — 初始化/設定 Firebase；用戶端不放 Gemini 密鑰。
05 Functions 基礎 — Flutter → callable → `Hello Dajare!`。
06 Gemini — Functions 經由後端密鑰呼叫 Gemini/structured output 測試。
07 AI 判定 — 依 AI/PROMPT 規格實作 schema/範圍/level/安全備援。
08 Result UI — 分數/反應/角色/評語/詞語組合/Try Again。
09 今日のお題 — 靜態題目 + 一步提示，重用核心流程。
10 Anonymous Auth + Firestore — 嚴格的 rules；正式環境的 callable 驗證。
11 図鑑 — 保存/讀取自己的、經驗證且由伺服器控制的結果。
12 日文語音 — 權限/辨識結果進入同一條文字處理流程。
13 安全強化 — 安全、App Check、rules、log、頻率/成本/錯誤。
14 Android/iOS 驗證 — Android emulator/裝置；iOS macOS/雲端/TestFlight 流程。
15 發佈 — 素材/隱私/設定/build/當下 Apple/Google 政策審查；必須通過下方「正式上架前的關卡」。

### v2 重做
v2 規格凍結並合併後才開始，依 16 → 20 的順序進行；21 在 Task 22～25 完成後執行。每次只實作一項，完成檢查與審查後才進入下一項。每項任務都要保留既有功能，並通過 `flutter analyze` 與 `flutter test`。

16 主題與共用特效 — 顏色、字型樣式、按鈕、寶石、星星等疊加層；支援減少動畫。
17 變身鏡與新版導覽 — 將輸入併入 `HomeScreen` 並移除 `DajareInputScreen`；只在沒有有效的已保存選擇時選角色；次要入口；可取消的題目小卡；套用 v2 共用錯誤文案；App 顯示名稱改為「魔法ダジャレ」。
18 判定動畫更新 — 改以已核准立繪製作新動畫；依 `CHARACTER_ASSET_SPEC.md` 的範圍與驗收；只替換影格。
19 變身動畫與公布分數 — 依真正的回應時間結束；35 秒等待上限，忽略逾時後的遲到回應，並加入對應測試；約 700ms 內顯示結果。
20 次要畫面 — 図鑑、今日のお題、設定換成新風格，不改變資料與功能。
21 v2 驗證 — iPhone 效能（特效與畫面更新以 60 FPS 為目標，角色素材維持 12 FPS）與記憶體、小螢幕、文字縮放、減少動畫、語音、音效與既有功能回歸。

### 上架準備
code owner 於 2027-01-02 核准（PR #17），依 22 → 25 的順序進行，每項另立 PR。決策與背景見 `RELEASE_PREPARATION.md`。核准的是開發計畫，不代表 AI 實測、安全驗證或上架合規已完成。

22 AI 比較與更換 — 先定義通過標準，再以成人編寫的合成資料比較 Claude API 與 OpenAI API 的低成本模型；規則判定為備案。
   - 完成條件：記錄判定品質、分數穩定性、評語、安全性、延遲、失敗率、實際費用、資料保存與帳戶資格；code owner 選定後更換後端，並同步 `AGENTS.md` 與 AI／架構規格。Flutter 呼叫契約、安全備援、逾時與頻率限制不變，金鑰只存後端 Secret。
23 個資防護與內容安全 — 呼叫 AI 前攔截疑似個資，檢查 AI 輸出；自傷相關輸入不評分、不傳給判定 AI、不保存，改顯示關懷文案。
   - 完成條件：安全內容、一般ダジャレ、個資、prompt injection 與自傷輸入的測試通過，包含誤判；log 與提示不重複原文；關懷文案與求助資訊已核實並由成人驗收。
24 図鑑與帳號刪除 — 設定提供 `図鑑のきろくを削除` 與 `アカウントとデータを削除`，由監護人確認並提示無法復原；新增全服務每日用量上限與告警。
   - 完成條件：後端只依已驗證的 UID 刪除；刪除期間阻止新判定，遲到的回應不會重新保存；全部完成後才顯示成功；跨 UID、部分失敗、重試、重新啟動與刪除後重新使用的測試通過。
25 監護人同意與隱私權政策 — 首次使用前取得同意；設定提供政策與撤回，撤回後停止判定並引導刪除。
   - 完成條件：盤點 Firebase、App Check、AI 與語音辨識的實際資料流，並如實揭露；評估裝置端語音辨識；確認日本的適用要求。

目前順序：#18（已合併）→ #13 → Task 22 → 23 → 24 → 25 → 21 → 15。兒童真實使用須等必要的安全與合規條件完成；在此之前，不讓兒童使用連接 Gemini 的版本（包含 TestFlight）。

里程碑：A=01–03；B=04–08；C=09–11；D=12–14；E=15；F=16–21；G=22–25。發佈（15）在 F 與 G 完成後進行。

### 正式上架前的關卡（Task 15）
UI 重做不得省略以下原有要求，全部完成後才能正式上架：
- App Check：確認 release/TestFlight build 的 provider 與流量正常後，啟用強制驗證。
- 兒童安全與隱私：依 `SAFETY_PRIVACY.md` 重新確認，隱私揭露必須與實際行為一致。
- 使用者資料：刪除方式已決定，由 Task 24 實作並驗證。
- 營運 log：應用程式 log 採 30 天；系統的 `_Required` 稽核紀錄固定 400 天，須分開說明。上架前確認 Console 實際設定、log sink 與內容。
- 首次範圍：日本 iOS，只支援 iPhone。兒童類別待資料流盤點與適用要求確認後決定。
- 其他項目（隱私清單、啟動畫面、商店資料、年齡分級、支援網址、app 大小）見 `RELEASE_PREPARATION.md`。

## Task 14 進度
- iOS simulator（iPhone 17 Pro、iOS 26.5、Xcode 26.6）：可 build、啟動並進入首頁（Firebase 初始化 + App Check + Anonymous Auth 皆通過）。
- Build 修正：iOS deployment target 13.0 → 15.0（Firebase plugins 需要 15.0）；`cloud_functions` 6.3.6 → 6.4.0（6.3.6 搭配 `firebase_core` 4.14.0 會因重複宣告 `FlutterError: Error` 導致 Swift 編譯失敗）；將 `GoogleService-Info.plist` 加入 Runner target resources（原本沒有打包進 app）。
- 本機環境：CocoaPods CDN 索引過舊時，需要先執行 `pod repo update`。
- FlutterFire plugins 應一起升級；原生版本不一致會讓 iOS build 失敗。
- 實機 iPhone（iPhone 13 mini、iOS 26.6.1、USB）：使用 `DEVELOPMENT_TEAM` N75N3Q3M5J 簽章，可 build、安裝、啟動。
- App Check：裝置 log 原本出現 403 `Firebase App Check API has not been used in project 416889139850 before or it is disabled`。目前 API 已啟用；iPhone 13 mini debug build 的 debug token 已在 Firebase Console 註冊（token 不得 commit）。註冊後重新啟動 app，log 中沒有 403/attestation 錯誤，判定流程正常。
  - debug token 會印在 `flutter run` 的輸出中；同一次安裝會沿用同一個 token，刪除重裝後會產生新的 token，需要重新註冊。
  - 已確認（tt-chin 查看 `judgeDajare` log）：App Check VALID、Anonymous Auth VALID、Callable request verification passed。
  - `judgeDajare` 仍是 `enforceAppCheck: false`（`functions/src/index.ts`）。改成 `true` 之前，要確認 release/TestFlight build 的 App Attest provider 已設定，其他開發者的 debug build 也要各自註冊 debug token。
- 實機 iPhone：`judgeDajare` 完整流程正常（有顯示分數/反應/評語/詞語組合）。
- 判定成功後図鑑為空：已解決。Functions SDK 已有具名 app 時，Admin SDK 的 default app 從未被建立，導致 `getFirestore()` 失敗，存檔錯誤又被 `onSaveFailure` 吞掉。已在 `067125f` 修正（`functions/src/firestore_client.ts` 的 `getDefaultFirestore`，`rate_limit.ts` 也改用它，並加入安全的診斷 log）；已部署並在 iPhone 上驗證（新的判定會出現在図鑑）。部署前判定的紀錄從未被儲存。
- 範圍決定：只驗證 iOS；Android 驗證目前不在範圍內。
- 語音輸入已修正並在裝置上驗證：原本收到第一筆部分結果時，UI 就離開 `listening`，也沒有設定 `listenFor`/`pauseFor`，導致辨識一直進行、文字跨次累積。現在會自動停止（10 秒/3 秒），手動停止正常，會在 `SpeechToText` singleton 上重新綁定 listener；沒偵測到講話（`error_no_match`/`error_speech_timeout`）時顯示重試訊息，而不是「麥克風無法使用」。
- `flutter run` 斷線後若 app 繼續執行，debug build 會當掉（SIGBUS、KERN_CODESIGN_ERROR）；請保持 debugger 連線，或使用 `--release` 進行不接線的測試。
- TestFlight：build 1.0.0 (6) 已於 2027-01-02 上傳（TestFlight Internal Only），供 code owner 確認畫面與操作。內容是 #13 與 #18 的整合版，但判定與図鑑改用固定結果，**不連接 Gemini**；固定結果只在本機的測試分支（`4459fb9`），沒有加入正式程式。
- TestFlight：build 1.0.0 (7) 已於 2027-01-02 上傳（TestFlight Internal Only），供 PR #28 的實機確認。內容是當時的 `master`（包含 #13）加上 Character A 的新影格；判定與図鑑同樣使用固定結果，**不連接 Gemini**，只在本機的測試分支（`8a41617`）。協作者確認 A、B 的判定動畫、結果畫面與其他畫面都正常。下次上傳使用 1.0.0+8。
- TestFlight：build 1.0.0 (5) 已於 2027-01-01 上傳，內容到 Task 17（commit `25e79cd`，變身鏡與新版導覽），**會連接 Gemini**，不得讓兒童使用。這份文件原本誤記為 (4)：版本號已用過時，Xcode 會自動加 1，所以上傳後要從上傳紀錄確認實際號碼。
- TestFlight：build 1.0.0 (3) 已於 2026-09-19 從 Xcode Organizer 以「TestFlight Internal Only」上傳，包含新版角色立繪與 4 秒評分動畫循環（前一版為 build 1.0.0 (2)）。IPA 約 122MB，主要來自角色立繪（每張約 5MB）（bundle ID `com.ttchin.dajareApp`，Cloud Managed Apple Distribution 簽章）。上傳前先在裝置上驗證 release build。Info.plist 已加入 `ITSAppUsesNonExemptEncryption = false`。launch image 仍是 Flutter 預設的佔位圖。team 中有一個先前嘗試時留下、未使用的 App ID `com.rtsai.dajareApp`。

## Task 16 進度
- 已完成，PR #11 已合併：主題集中在 `lib/theme/magic_theme.dart`；主要按鈕改為黃色立體樣式。既有畫面只換新主題，版面與導覽不變。
- `HeartGem`、`MagicSparkles`（`lib/widgets/magic_effects.dart`）已完成。星星已在 Task 17 放進變身鏡，寶石由 Task 19 使用。緞帶、光環與文字光球留到 Task 19。
- 亮粉 `#FF4F9F` 與墨色、白色文字的對比都低於 4.5:1，只用於裝飾與邊框，不放一般文字。
- iOS「減少動態效果」由 `ReduceMotionScope` 併入 `MediaQuery.disableAnimationsOf`，現有的判定與結果動畫也會生效。
- 尚未驗證：實機外觀、實機開關「減少動態效果」、特效效能（放進畫面後才能量測）。

## Task 17 進度
- 已實作，等待審查：輸入、語音、判定與錯誤處理併入 `HomeScreen`，`DajareInputScreen` 已移除。鏡框在 `lib/widgets/magic_mirror.dart`，背景在 `magic_effects.dart` 的 `MagicBackground`。
- `CharacterSettings.hasSavedSelection` 決定啟動時是否先選角色；沒有保存、值無效或讀取失敗都會先選。
- 今日のお題以 `Navigator.pop` 把題目帶回變身鏡；図鑑沒有資料時的 `ダジャレを作る` 也是返回，不疊加新畫面。
- iOS 沒有收起鍵盤的按鍵，所以點空白處會收起鍵盤，次要入口才會再出現。
- 顯示名稱已改為「魔法ダジャレ」（iOS、Android、`MaterialApp.title`）。
- 變身鏡的星星會一直循環，含 `HomeScreen` 的測試要使用 `test/home_test_setup.dart`，否則 `pumpAndSettle` 會逾時。
- 尚未包含：35 秒等待上限與變身動畫（Task 19）。
- PR #12 審查（2027-01-01）指出遲到的語音回呼會覆蓋文字，已在 `faf7f39` 修正；再次審查為有條件通過：
  - `HomeScreen` 的每次辨識都有編號，送出判定或離開後忽略舊的回呼；手動停止時保留最後結果。
  - `speech_to_text` 只有一組回呼，且安靜太久會自己停止，所以 `DeviceSpeechInputService` 會等上一次真正結束（最多 3 秒）才開始下一次。
  - P2（手動輸入優先）已修正：使用者修改文字（含刪除、貼上）後，忽略該次語音之後的文字與狀態。準備中或聆聽中修改會取消辨識；已停止時只讓編號失效，不再取消，否則下一次語音要多等最多 3 秒。沒有修改時仍保留最後結果。
  - P3（範例文字）已修正：code owner 決定採用 C 版（一般字重、`#A39EA2`，對比約 2.5:1），並核准為對比規定的例外，只限這段範例文字，見 `FLUTTER_UI_SPEC.md`。C 版已在 iPhone 13 mini 確認看得出是範例且可讀（2027-01-01，release build `36a183c`）。
  - 檢查結果：`flutter analyze` 無問題，`flutter test` 124 個通過。
- 實機驗證（2027-01-01，iPhone 13 mini，release build `6db46d2`）：外觀、鍵盤、星星動畫、範例文字、語音（一般辨識、停止後立刻打字、聆聽中打字、離開或送出後的遲到結果、連續辨識）、判定流程與「減少動態效果」均正常。特效的 FPS 與記憶體尚未量測，留到 Task 21。

## Task 19 進度

- 等待上限：`home_screen.dart` 的 `judgeTimeout` 為 35 秒。逾時後才到的成功或失敗都會忽略，不自動重試。
- 變身畫面：`lib/widgets/transformation_view.dart`。輸入文字的前 10 個字（略過空白）變成光球，緞帶與光球分成角色前後兩層；減少動畫時只顯示靜態角色與文字。
- 結果：分數放在 `HeartGem` 上飛入，加深色底以維持對比；換頁改為 150ms 淡入，返回時沿用平台原本的動畫。完整結果在 700ms 後的下一幀顯示。
- `MagicSparkles` 的循環抽成 `MagicLoop`，與變身特效共用。
- 與 PR #13 整合後，結果畫面改用 `MagicScaffold`（天空背景、房子返回按鈕），反應文字放在白底標籤上。
- 結果音效：`lib/services/judging_sound.dart` 的 `playResult` 播放一次 `assets/audio/result.m4a`（以程式合成的原創音效，約 1.5 秒），同時恢復一般 BGM。Android 的音效播放器不取得音訊焦點，避免停掉 BGM。原本未使用的各反應音效檔名對應已移除。
- 實機（2027-01-01，iPhone 13 mini，release build）：在本機整合版 `a60bb59`（包含 #13 `6b28da7`、#16 `666c52a`、#18 `5c02875`）確認動畫流暢度、結果畫面、三種返回方式、音效開關與減少動態效果均正常。這不是本分支單獨版本的驗收。
- 結果音效的實機（2027-01-02，iPhone 13 mini，release build）：在本機整合版 `b6c398f`（包含 #18 `65b7ed1`）確認判定音樂、結果音效與一般 BGM 的轉換，以及返回、連續判定、切換 app 與音效開關均正常。
- 尚未確認：Android。FPS、記憶體與小螢幕的 3 倍文字在 Task 21 驗證。

## Task 20 審查決定（PR #13）
- code owner 於 2027-01-01 核准今日のお題、ダジャレ図鑑、せってい與首次選角色的新設計，實作提案保留在 PR #13。
- 維持原本的順序：#12 合併 → Task 18 → Task 19 → #13 改以 `master` 為基底並整合。之後的順序依「上架準備」更新。
- 審查的 P2 已修正並補測試：標題列加深，標題與返回圖示的對比達 4.5:1 以上（`61550bb`）；図鑑分數改放在深粉色底上，對比約 6.5:1（`a4093f1`）。受卡片寬度限制，`100点` 在 3 倍文字時無法完整放大到 3 倍。
- 図鑑正式採用左右滑動版，不提供清單切換；追加排序功能，規格見 `UI_UX_SPEC.md` 的 Collection。
- code owner 決定只有次要操作採用圓形粉餅按鈕，図鑑的排序選單使用一般清單。主要按鈕改為玫瑰粉邊框、黃色粉面的短膠囊。規格見 `UI_UX_SPEC.md`。
- 図鑑日期採用日曆標籤；返回按鈕採用粉餅造型的房子圖示；不採用下拉返回。
- 完成上述項目後凍結 UI 範圍，其他新想法另列待辦，不再加入 Task 20。
- 實機：三個畫面的外觀與図鑑捲動已在 iPhone 13 mini 確認；図鑑 100 筆、大字排版、背景行為與保存失敗等項目尚未確認，可併入 Task 21。

## Task 23 進度
計畫見 `CONTENT_SAFETY_PLAN.md`。分成後端與 App 兩步；**Task 22 的比較完成後才能合併**。

- **後端已實作，等待審查**（分支 `feat/task-23-content-safety`）：輸入與 AI 輸出的檢查在 `functions/src/safety.ts`，固定結果與文案在 `judging.ts`，流程在 `judge_service.ts`。Functions 測試 57 個通過（Node 22.24.0），沒有呼叫 AI，也沒有部署。
- **App 已實作，等待審查**：`lib/screens/notice_screen.dart`；清空輸入在 `HomeScreen`；光球文字固定為 `ダジャレ`。三種提示共用同一個安靜版面，期間不播放音樂（`JudgingSound.playSilence`）。測試在 `test/notice_screen_test.dart`。`flutter analyze` 無問題，`flutter test` 245 個通過。
- **「不留下被擋下的內容」的確認**（依原始碼、測試與實機）：
  - 輸入框與畫面：收到回應時清空，晚到的語音結果會忽略。重新開啟 app 也不會出現，因為 app 沒有保存輸入。
  - 本機儲存：`shared_preferences` 只有角色與音效設定；被擋的內容不寫入 Firestore，所以也不會出現在離線快取。
  - log：app 沒有寫 log；Functions 只記錄固定的診斷標籤。沒有使用 Analytics 或 Crashlytics。
  - 語音：`speech_to_text` 會把最後一次的辨識文字留在記憶體，直到下次語音輸入或關閉 app；套件沒有提供清除方法。語音傳給 Apple 或 Google 的範圍由 Task 25 確認。
  - 鍵盤：手機鍵盤是否學習輸入的字詞由系統決定；實機測試返回後，建議字沒有出現剛才輸入的內容。
- **實機驗證**（2027-01-03，iPhone 13 mini，release build，`b850475`，固定結果，不連接 Firebase 與 Gemini）：三種提示畫面、按鈕與滑動返回後的輸入、判定動畫、語音、音樂與切換 app、放大文字、減少動態效果、VoiceOver，以及重新開啟 app 均正常。後端的攔截與 Android 不包含在內。
- **待 code owner 確認**：
  - 「名前は○○です」只擋沒有寫是誰的，或寫 `ぼくの` 等指自己的句子；`ねこの名前はタマです` 不擋。
  - AI 輸出含有個資或自傷內容時，依計畫使用 `redirect`，所以 app 會保留孩子的輸入，而輸入可能就是個資的來源。
- **合併前要更新 Task 22 的比較工具**：在暫存的合併版中，117 項測試有 6 項失敗，因為它們依賴舊的攔截結果（例如 `裸足` 會被擋）。`AI_COMPARISON_CASES.md` 的「目前會擋」也要更新。
- **已知漏擋**：沒有寫「名前は」的自我介紹（`わたし、山田花子です`）、單獨的 `きえろ`、全用平假名寫的地址。
- **已知誤擋**：`はだかむぎ`、`ぼうしにたいよう`、`100-1000`。
- **尚未完成**：指定文案驗收的人、真人驗收。

## Task 21 待確認風險
- 部分 Android 13 以上裝置，語音套件查詢語言時可能沒有回應，畫面會停在「準備中」。這是依套件原始碼判斷的既有風險，尚未在實機重現，也尚未修正；待 Android 驗證時確認。
- 図鑑排序選單開啟時，螢幕閱讀器可能讀出英文的系統標籤（例如 `Dismiss menu`），因為 app 尚未設定日文的系統文字；四個選項仍是日文。修正需要加入 `flutter_localizations`，屬於新增依賴且影響整個 app，尚未修正，也尚未用 VoiceOver／TalkBack 確認。
- 黑畫面（2027-01-02，發生 1 次）：`cf12a0a` 的 profile build，由 Mac 以 `devicectl` 遠端重新啟動並持續連線量測時，app 區域全黑，手機的狀態列仍看得到。程序仍在執行，沒有當機紀錄；使用者自行重開後恢復。**原因未確定**，也不能直接認定是遠端量測造成。正式上架前要比較遠端啟動、自行點開與前後台切換；一般使用也能重現時，必須先查明並修正。

### 效能量測（PR #29）
**初步結果**（2027-01-02，iPhone 13 mini、iOS 26.6.1、profile build），只供參考，不是 Task 21 的驗收：
- 使用 `cf12a0a` 與 `eab51b6` 兩個版本，都在 #13 合併前，要以同一個版本重新建立基準。
- 啟動到第一個畫面中位數 391ms（5 次）。首頁閒置平均 59.9 FPS，physical footprint 156～163 MiB。
- 図鑑：舊的上下捲動畫面，沒有捲完 100 筆。**不適用於現在左右滑動的図鑑。**
- 變身動畫與判定：只測 Character A、執行 1 次。26 秒的穩定循環有 1 格的繪製時間超過 16.7ms；結果畫面 10 次共有 2 格的建立時間超過，都在該反應第一次出現時。
- 記憶體：RSS 在 10 次判定前後為 105 → 106MB，時間太短，**不能證明長時間使用不會增加**。圖片快取最高 98.9MB，上限 100MB；目前不調整上限。
- 大小：IPA 121.4MB（`cf12a0a` 的 release build），立繪約占 47%。

**量測程式**（只用合成資料與固定假回應，不連 Firebase，也不呼叫 AI）：
- `tool/collection_scroll_perf.dart`：図鑑 100 筆，從第一張滑到最後一張再滑回來，共 3 輪；第 1 輪沒有暖機，要分開看。不包含 Firestore 的載入時間。
- `tool/judging_perf.dart`：A、B 各測變身 30 秒與五種反應各 2 次，音效固定開啟。
- 打包：`tool/perf_build.sh <程式名稱>`。產生獨立的「計測用」app（`com.ttchin.dajareApp.perf`），和正式 app 並存。**禁止為了量測而覆蓋或刪除正式 app。** 這些程式不得作為正式 build 的入口。
- 啟動時可設定的環境變數：`PERF_TRIAL=1`（約 1 分鐘的試錄，數據不採用）、`PERF_REDUCE_MOTION=1`、`PERF_ORDER=ba`（先測 B）、`PERF_STARTUP_ONLY=1`。

**數字的意義**：
- `buildOver`、`rasterOver` 是兩個階段各自超過 16.7ms 的格數；`framesOver` 是任一階段超過，同一格只算一次。這些是處理時間，**不是 FPS，也不是實際掉幀數**。
- `longGaps` 是相鄰兩格間隔超過 25ms 的次數，只表示可能的停頓；畫面靜止時不計算。
- 影格依開始建立的時間分配到各階段，不受數據延遲送達影響。
- `footprintMB`（iOS 計算的用量）、`rssMB` 與 `imageCacheMB` 的範圍不同，不可互相比較。

**待驗證**：
- #28 合併後：以同一個 commit、同一支手機與相同設定重新建立基準，包含 A、B、減少動畫、冷啟動與暖啟動，並另外記錄 release build 的 IPA 大小。
- Task 21：長時間與多輪的記憶體、前後台切換、快取回收、黑畫面、真實 Firestore 載入、含登入的啟動、小螢幕、大字與既有功能回歸。真實判定的等待時間也尚未量測。

## Task 20 進度
- 設計已核准。比 Task 18、19 先進行，是順序上的例外。
- #12、#16（Task 18）、#18（Task 19）與 #17 都已合併；#13 已於 2027-01-02 整合最新的 `master`，等待審查。整合版（`b74e4a8`，release build）已在 iPhone 13 mini 確認判定流程、結果畫面的房子按鈕與次要畫面正常；`flutter analyze` 無問題，`flutter test` 233 個通過。
- 整合時，結果畫面改用 `MagicScaffold`，左上角也使用房子返回按鈕；待 code owner 在 PR #13 確認。
- 圓形粉餅按鈕已實作（`lib/widgets/powder_button.dart`），測試在 `test/powder_button_test.dart`。變身鏡的四角版面在 `HomeScreen` 的 `_MirrorStage`。Task 19 整合後已一起確認。code owner 已審查粉餅按鈕的程式並通過。
- 短膠囊主要按鈕已實作（`lib/widgets/primary_action_button.dart`），各畫面共用，測試在 `test/primary_button_screens_test.dart`。
- 図鑑的日曆標籤（`collection_screen.dart` 的 `_DateTag`）與房子返回按鈕（`MagicScaffold`）已實作，測試在 `test/collection_date_test.dart`、`test/back_button_test.dart`。
- 図鑑排序已實作（`collection_screen.dart` 的 `_CollectionSort`），測試在 `test/collection_sort_test.dart`；只在本機排序，不改 Firestore 查詢。`flutter analyze` 無問題，`flutter test` 196 個通過（2027-01-01）。
- 図鑑、今日のお題、設定（包含第一次啟動的選角色）改用魔法少女風；文案、資料與功能不變。
- 共用元件：`MagicScaffold`（天空背景與白色標題，`lib/widgets/magic_scaffold.dart`）、`MagicCard` 與 `CharacterPeek`（金框卡片、探出頭的角色，`lib/widgets/magic_card.dart`）。
- 図鑑的卡片邊框依反應區分：`legend` 金色、`genius` 水藍、其餘粉色；反應文字保留，不只靠顏色區分。
- 這三個畫面也有循環的星星，測試要使用 `test/home_test_setup.dart`。
- 實機驗證（2027-01-01，iPhone 13 mini，release build `33a0b54`）：主要與次要按鈕、鍵盤、語音、返回後保留輸入、図鑑的日期與排序及滑動、標題列與分數、「減少動態效果」均正常。其餘項目見上方「Task 20 審查決定」。

## 首次上架後的待辦
- 換裝與衣櫃（PR #14）：code owner 於 2027-01-01 核准方向，首次上架（Task 15）後另立新任務，上架前不實作。兩套服裝的 `normal` 試作圖已核准設計方向（PR #19，2027-01-02）；正式素材尚未製作，會先分層，再以程式輔助完成。決定與規則見 `CLOSET_PROPOSAL.md`。

- 孩子的畫（PR #20）：code owner 於 2027-01-02 核准方向，首次上架後分階段實作，順序為貼紙 → 基本換裝與衣櫃 → 自製服裝 → 變身特效 → 背景。決定與規則見 `PAINT_CLOTHES_PROPOSAL.md`。

當被要求執行 `Task XX` 時：閱讀相關規格、檢查 repo、只實作 XX、執行檢查、回報變更的檔案/指令/結果/手動步驟，然後停止。
