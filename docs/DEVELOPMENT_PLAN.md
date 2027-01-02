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
v2 規格凍結並合併後才開始，依 16 → 21 的順序進行。每次只實作一項，完成檢查與審查後才進入下一項。每項任務都要保留既有功能，並通過 `flutter analyze` 與 `flutter test`。

16 主題與共用特效 — 顏色、字型樣式、按鈕、寶石、星星等疊加層；支援減少動畫。
17 變身鏡與新版導覽 — 將輸入併入 `HomeScreen` 並移除 `DajareInputScreen`；只在沒有有效的已保存選擇時選角色；次要入口；可取消的題目小卡；套用 v2 共用錯誤文案；App 顯示名稱改為「魔法ダジャレ」。
18 判定動畫更新 — 改以已核准立繪製作新動畫；依 `CHARACTER_ASSET_SPEC.md` 的範圍與驗收；只替換影格。
19 變身動畫與公布分數 — 依真正的回應時間結束；35 秒等待上限，忽略逾時後的遲到回應，並加入對應測試；約 700ms 內顯示結果。
20 次要畫面 — 図鑑、今日のお題、設定換成新風格，不改變資料與功能。
21 v2 驗證 — iPhone 效能（特效與畫面更新以 60 FPS 為目標，角色素材維持 12 FPS）與記憶體、小螢幕、文字縮放、減少動畫、語音、音效與既有功能回歸。

里程碑：A=01–03；B=04–08；C=09–11；D=12–14；E=15；F=16–21。發佈（15）在 F 完成後進行。

### 正式上架前的關卡（Task 15）
UI 重做不得省略以下原有要求，全部完成後才能正式上架：
- App Check：確認 release/TestFlight build 的 provider 與流量正常後，啟用強制驗證。
- 兒童安全與隱私：依 `SAFETY_PRIVACY.md` 重新確認，隱私揭露必須與實際行為一致。
- 使用者資料：定義並驗證刪除方式（尚未決定）。
- 營運 log：定義保存期限（尚未決定）。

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
- TestFlight：build 1.0.0 (4) 已於 2027-01-01 從 Xcode Organizer 上傳，內容到 Task 17（commit `25e79cd`，變身鏡與新版導覽），不含 Task 20。下次上傳要改用 1.0.0+5。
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
- 維持原本的順序：#12 合併 → Task 18 → Task 19 → #13 改以 `master` 為基底並整合 → Task 21 → Task 15 上架。
- 審查的 P2 已修正並補測試：標題列加深，標題與返回圖示的對比達 4.5:1 以上（`56770ea`）；図鑑分數改放在深粉色底上，對比約 6.5:1（`b65a323`）。受卡片寬度限制，`100点` 在 3 倍文字時無法完整放大到 3 倍。
- 図鑑正式採用左右滑動版，不提供清單切換；追加排序功能，規格見 `UI_UX_SPEC.md` 的 Collection。
- code owner 決定只有次要操作採用圓形粉餅按鈕，図鑑的排序選單使用一般清單。主要按鈕改為玫瑰粉邊框、黃色粉面的短膠囊。規格見 `UI_UX_SPEC.md`。
- 図鑑日期採用日曆標籤；返回按鈕採用粉餅造型的房子圖示；不採用下拉返回。
- 完成上述項目後凍結 UI 範圍，其他新想法另列待辦，不再加入 Task 20。
- 實機：三個畫面的外觀與図鑑捲動已在 iPhone 13 mini 確認；図鑑 100 筆、大字排版、減少動態效果、背景行為與保存失敗等項目尚未確認，可併入 Task 21。

## Task 21 待確認風險
- 部分 Android 13 以上裝置，語音套件查詢語言時可能沒有回應，畫面會停在「準備中」。這是依套件原始碼判斷的既有風險，尚未在實機重現，也尚未修正；待 Android 驗證時確認。
- 図鑑排序選單開啟時，螢幕閱讀器可能讀出英文的系統標籤（例如 `Dismiss menu`），因為 app 尚未設定日文的系統文字；四個選項仍是日文。修正需要加入 `flutter_localizations`，屬於新增依賴且影響整個 app，尚未修正，也尚未用 VoiceOver／TalkBack 確認。

## Task 20 進度
- 設計已核准，實作保留在 PR #13，等 #12、Task 18、Task 19 完成後才合併。比 Task 18、19 先進行，是順序上的例外。
- PR #12 已於 2027-01-01 合併，#13 的基底已改為 `master`。**這不代表可以合併**，仍要等 Task 18、Task 19 完成。
- 圓形粉餅按鈕已實作（`lib/widgets/powder_button.dart`），測試在 `test/powder_button_test.dart`。變身鏡的四角版面在 `HomeScreen` 的 `_MirrorStage`；Task 19 修改變身鏡時要一起確認。code owner 已審查粉餅按鈕的程式並通過。
- 短膠囊主要按鈕已實作（`lib/widgets/primary_action_button.dart`），各畫面共用，測試在 `test/primary_button_screens_test.dart`。
- 図鑑的日曆標籤（`collection_screen.dart` 的 `_DateTag`）與房子返回按鈕（`MagicScaffold`）已實作，測試在 `test/collection_date_test.dart`、`test/back_button_test.dart`。
- 図鑑排序已實作（`collection_screen.dart` 的 `_CollectionSort`），測試在 `test/collection_sort_test.dart`；只在本機排序，不改 Firestore 查詢。`flutter analyze` 無問題，`flutter test` 196 個通過（2027-01-01）。
- 図鑑、今日のお題、設定（包含第一次啟動的選角色）改用魔法少女風；文案、資料與功能不變。
- 共用元件：`MagicScaffold`（天空背景與白色標題，`lib/widgets/magic_scaffold.dart`）、`MagicCard` 與 `CharacterPeek`（金框卡片、探出頭的角色，`lib/widgets/magic_card.dart`）。
- 図鑑的卡片邊框依反應區分：`legend` 金色、`genius` 水藍、其餘粉色；反應文字保留，不只靠顏色區分。
- 這三個畫面也有循環的星星，測試要使用 `test/home_test_setup.dart`。
- 實機驗證（2027-01-01，iPhone 13 mini，release build `33a0b54`）：主要與次要按鈕、鍵盤、語音、返回後保留輸入、図鑑的日期與排序及滑動、標題列與分數、「減少動態效果」均正常。其餘項目見上方「Task 20 審查決定」。

## 首次上架後的待辦
- 換裝與衣櫃（PR #14）：code owner 於 2027-01-01 核准方向，首次上架（Task 15）後另立新任務，上架前不實作。新服裝圖片尚未製作，也尚未核准。決定與規則見 `CLOSET_PROPOSAL.md`。

當被要求執行 `Task XX` 時：閱讀相關規格、檢查 repo、只實作 XX、執行檢查、回報變更的檔案/指令/結果/手動步驟，然後停止。
