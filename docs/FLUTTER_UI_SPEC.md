# FLUTTER_UI_SPEC.md — 規格凍結 v2
## 凍結的畫面
`HomeScreen`（變身鏡）、`ResultScreen`、`DailyTopicScreen`、`CollectionScreen`。
另有 `SettingsScreen`，用來選擇或更換角色與切換音效，不屬於主要流程；`NoticeScreen` 在判定回傳 `notice` 時取代 `ResultScreen`。不得建立 Generate/Judge/Favorites 這類主要畫面。

「變身鏡」是規格用語，程式沿用 `HomeScreen`。v1 的 `DajareInputScreen` 併入後移除，並保留其輸入、語音、判定與錯誤處理功能。

## 建議結構
`lib/screens/`、`lib/models/`、`lib/services/`、`lib/widgets/`。
可重用的候選元件：`PrimaryActionButton`（主要操作，短膠囊）、`PowderButton`（次要操作，圓形粉餅）、`ScoreCard`、`CharacterReaction`。不得過度把只用一次的 UI 元件化。

## 狀態/導覽
使用簡單的 `idle/submitting/success/error`。使用標準 Flutter 導覽；`HomeScreen` 是中心。MVP 不得只為了這個目的導入 Riverpod/BLoC/Redux/DI。

- 啟動時若沒有有效的已保存角色（包括讀取失敗），先顯示選角色畫面；否則直接進入 `HomeScreen`。
- 今日のお題與図鑑的 `ダジャレを作る`、結果的 `もういっかい！` 都回到既有的 `HomeScreen`，不得疊加新的輸入畫面。
- 判定結果有 `notice` 時（包含不認識的值），一律顯示 `NoticeScreen`，不得顯示分數。需要清空的輸入在收到回應時就清空，不等返回；之後才到的語音結果也要忽略。app 不複製後端的檢查規則。
- app 端等待判定的上限為 35 秒。Functions 的逾時維持 30 秒，讓後端先回報錯誤。
- 超過 35 秒時，停止等待、回到變身鏡、顯示 `UI_UX_SPEC.md` 的共用錯誤文案，並保留輸入文字。
- 已逾時的請求若之後才回應，不論成功或失敗都必須忽略，不得改變畫面、狀態或音效，也不得影響下一次判定。
- 不得自動重試，也不得因逾時而增加 API 呼叫。
- app 逾時不代表後端的判定已取消。後端仍可能完成判定並存入図鑑，因此文案不得承諾結果沒有儲存。
- 等待判定時，Android 返回鍵不離開 app 或目前畫面。

## 主題/版面
使用 `ThemeData`；避免在各畫面寫死設計系統的數值。SafeArea、響應式寬度、16–24dp 邊距、≥56dp 主要按鈕、CTA 不被鍵盤遮住。

魔法少女風的顏色、字型樣式、圓角與陰影集中在 `ThemeData` 與單一主題檔案。一般文字與背景的對比至少 4.5:1，大字至少 3:1。

唯一的例外是變身鏡輸入框的範例文字 `例：パンダがパンだ！`：使用一般字重（w400）與 `#A39EA2`，對比約 2.5:1，讓孩子不會誤以為已經輸入文字（code owner 於 2027-01-01 核准）。`ダジャレを入れてみよう！`、實際輸入的文字、字數與所有功能性提示仍須符合上述對比，不得擴大例外範圍。

## 2.5D 效果
- 只使用 Flutter 內建功能：`Transform` 的透視、視差、`CustomPainter` 與分層動畫。不導入 3D 引擎、WebView 或重量級動畫套件。
- 光環、緞帶、星星與寶石都是獨立疊加層，不得合成到角色素材裡。
- 特效層使用 `IgnorePointer` 與 `ExcludeSemantics`，並以 `RepaintBoundary` 隔離重繪。
- 依 `MediaQuery.disableAnimationsOf` 停止循環、旋轉、飛入與視差。
  - iOS 的「減少動態效果」只提供 `AccessibilityFeatures.reduceMotion`，不會反映在 `MediaQuery`；由 app 最上層的 `ReduceMotionScope` 統一併入，各元件不需另外判斷。
- 離開畫面或 app 進入背景時停止動畫。

## 效能驗收
- 在 iPhone 13 mini 以 profile 或 release build 實測，不以 simulator 或 debug build 判斷。
- 角色素材與畫面更新的速率分開看待：
  - 角色判定動畫素材：48 幀、12 FPS、4 秒循環。維持不變，不要求提高到 60 FPS。
  - Flutter 2.5D 特效與畫面更新：以 60 FPS 為目標。
- 變身動畫連續播放 30 秒，特效與畫面更新沒有可察覺的停頓。
- 記錄判定前、判定中與連續判定 10 次後的記憶體用量，確認不會持續增加。
- 單一角色的 48 格判定動畫解碼後約 45MB（416×560×4 bytes×48）。同一時間只預載選中的角色。

## App 顯示名稱
「魔法ダジャレ」只套用到以下位置，不變更 `CFBundleName`、bundle ID、application ID 或 Dart 套件名稱：
- iOS：`ios/Runner/Info.plist` 的 `CFBundleDisplayName`
- Android：`AndroidManifest.xml` 的 `android:label`
- Flutter：`lib/main.dart` 的 `MaterialApp.title`

## 權責
Flutter 負責反應的視覺呈現、素材、動畫、顏色、widget、導覽。Gemini 不得負責這些。

## 載入/錯誤
停用重複送出、保留輸入內容、把內部錯誤轉換成適合兒童的文案。

## 素材
使用 `CHARACTER_ASSET_SPEC.md` 已核准的 Character A/B 素材。不需要重量級的動畫套件。

## 檢查
`dart format .`、`flutter analyze`、`flutter test`。

## Post-Task 14：Result Animation & Sound
- 判定等待中使用已選角色的正式 PNG sequence：`assets/animations/character_a/judging/` 或 `character_b/judging/` ；A/B 皆為 frame_00～47；A/B 皆為 12 FPS / 4 秒連續循環，邊界不暫停。最後 125ms 與 frame_00 交叉淡化，降低首尾姿勢差異的突兀感。依真正的請求完成時間結束，不延遲 AI 回應；載入失敗退回原有 normal PNG。沿用 Flutter ImageCache 與 gaplessPlayback，進入等待畫面時為選中角色預載一次，不在每幀或每圈重新預載。
- Result 使用既有 level → reaction 對應，約 700ms 的寶石飛入與輕微 scale/bounce 後顯示完整結果。系統要求減少動畫時直接顯示。
- 一般設定畫面提供サウンド ON/OFF，沿用 shared_preferences 本地保存（`sound_enabled`，預設 OFF）。啟動時的角色選擇依「狀態/導覽」一節。
- 沿用 audioplayers 與單一音效服務。一般畫面（含角色選擇、變身鏡、題目、圖鑑、設定）循環 background.mp3；判定等待時停止一般 BGM，改循環 judging.mp3；結果畫面停止判定 BGM，播放一次 result.m4a，並恢復一般 BGM；提示畫面不播放任何音樂；返回一般畫面時 BGM 繼續播放。切換歌曲由頭開始，不保留原播放位置。
- Sound OFF 或背景狀態會停止播放；回到前景時依目前畫面恢復需要的 BGM。結果 SE 疊加在一般 BGM 上，每次結果只播放一次，所有分數與反應共用同一個；不因畫面重建、重新開啟音效或返回前景而重播。離開結果、關閉音效或進入背景時停止。
- 音源可省略，缺少或播放失敗不影響判定。檔名與加入方式見 `assets/audio/README.md`；不得使用授權不明音源。
