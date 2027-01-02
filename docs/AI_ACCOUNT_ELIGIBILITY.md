# AI_ACCOUNT_ELIGIBILITY.md — Task 22 帳戶資格確認

狀態：**五項決策已由 code owner 決定**（PR #23，2027-01-02）。**尚未申請帳戶、尚未寄出詢問信，也尚未取得任何核准。** 這份文件不是規格依據。

Task 22 正式呼叫 API 前，要先確認兩家的帳戶資格。比較方式見 `AI_COMPARISON_PLAN.md`，背景見 `RELEASE_PREPARATION.md`。

內容依 2027-01-02 的官方文件整理，不是法律意見。

**這個 repo 是公開的。** 姓名、email、公司名稱、帳戶資料與 API 金鑰都不得寫進文件、PR 或留言。對方的回覆可能有保密內容，只記錄非機密的摘要、確認日期、條件與結論，原文由帳戶擁有者保存。

## 1. 已決定的事項
code owner 於 2027-01-02 在 PR #23 決定：

| 事項 | 決定 |
|---|---|
| 申請名義 | 以個人名義，說明是日本的獨立開發者（independent developer）。不使用未經授權的公司名義 |
| 帳戶與業務聯絡 | 由 tt-chin 負責帳戶、付款、寄信與保存回覆。開發端負責技術實作與操作說明 |
| 詢問信 | 依第 4 節修改後，兩家都寄，由 tt-chin 寄出 |
| OpenAI 的資料處理地區 | 先詢問在日本處理的條件與費用，收到回覆後再決定是否採用 |
| Claude 的資料位置 | 有條件接受在日本以外處理，可以繼續列為候選 |

**Claude 列為候選，不代表核准正式上架使用。** 採用前要先確認 6～12 歲 app 的使用資格、資料保存與跨境傳輸條件，完成 Task 25 的隱私與安全審查，並在隱私權政策如實揭露。

### 判斷原則
- 以供應商的**書面確認**為準。零資料保留不等於沒有任何例外。
- 「在日本處理」不等於所有資料都留在日本。客戶內容、帳戶與系統資料，以及例外要分開確認。
- 供應商允許使用，不等於已完成法規確認。兒童個資與監護人同意的要求由 Task 25 另外確認。
- 測試只使用合成資料，不得使用真實兒童的個資。
- 正式使用時，只把判定需要的短句送到 API，不送姓名、帳號、裝置識別碼或聲音。孩子可能在句子裡輸入個資，所以呼叫前要先過濾（Task 23）。

## 2. 已查到的條件
| 項目 | Claude | OpenAI |
|---|---|---|
| 支援日本 | [是](https://www.anthropic.com/supported-countries) | [是](https://developers.openai.com/api/docs/supported-countries) |
| 兒童使用 | [未成年人指引](https://support.claude.com/en/articles/9307344-responsible-use-of-anthropic-s-models-guidelines-for-organizations-serving-minors)：年齡確認、內容過濾、監控與通報、告知正在與 AI 互動、在網站說明法規遵循情況。沒有明說能否用於未滿 13 歲 | [未滿 18 歲指引](https://developers.openai.com/api/docs/guides/safety-checks/under-18-api-guidance)：處理未滿 13 歲的個資前，必須先啟用零資料保留。[服務協議](https://openai.com/policies/services-agreement/)：未成年人使用需監護人同意 |
| 稽核 | 會定期稽核 | 保留稽核的權利 |
| 預設保存 | 說法不一致：[技術文件](https://platform.claude.com/docs/en/manage-claude/api-and-data-retention)寫預設不保存，[隱私說明](https://privacy.claude.com/en/articles/7996866-how-long-do-you-store-my-organization-s-data)寫 30 天內刪除 | [濫用監控紀錄](https://developers.openai.com/api/docs/guides/your-data)最多 30 天 |
| 零資料保留 | 聯絡業務申請 | 需事先核准；可套用到組織或專案 |
| 零資料保留的例外 | 被標記違規的內容可能保存最多 2 年 | 被安全系統標記的內容仍可能保存並由人工檢視 |
| 用於訓練 | 不會 | 預設不會 |
| 資料處理協議（DPA） | 已納入商業條款 | 已納入服務協議 |
| 資料位置 | [儲存只有美國，處理可選全球或美國](https://platform.claude.com/docs/en/manage-claude/data-residency) | [GPT-6 Luna 可在日本處理](https://developers.openai.com/api/docs/guides/data-residency)，要先洽業務，可能加價 10%；GPT-6.1 Terra 只支援美國與歐盟 |
| 用量上限 | [可設定](https://platform.claude.com/docs/en/api/rate-limits)，達到後請求會被拒絕 | [可設定硬上限](https://developers.openai.com/api/docs/guides/rate-limits)，達到後請求會被拒絕；一般的用量提醒只會通知 |

兩家測試合計的上限是 **10 美元**。文件寫明可以設定硬上限，但仍要在實際帳戶確認達到後會停止，而不是只有通知。測試程式的費用與 4,000 次請求上限仍然保留。

## 3. 確認清單
### 申請帳戶時
- [ ] 由 tt-chin 以個人名義申請，並確認付款方式與聯絡人
- [ ] 比較測試使用獨立的專案或 workspace，不和正式環境共用金鑰
- [ ] 設定用量上限，並確認達到後會停止，不是只有通知
- [ ] OpenAI 若要在日本處理資料，要在建立專案時選擇，之後不能更改

### 兩家都要確認
- [ ] 個人開發者能否申請，是否需要企業合約、最低消費或其他資格
- [ ] 零資料保留的適用範圍、審核流程、例外，以及例外內容的保存時間
- [ ] 兒童輸入資料的處理與刪除方式，以及對監護人同意的要求
- [ ] 安全事件的通知與處理方式
- [ ] 客戶內容、帳戶與系統資料的儲存與處理位置，以及例外

### Claude
- [ ] 書面確認 6～12 歲的 app 可以使用，以及是否需要核准
- [ ] 確認 Haiku 5.5 與 Sonnet 5.6 的預設保存時間
- [ ] 確認能否取得零資料保留
- [ ] 詢問是否提供兒童安全 system prompt。指引說「可能提供」，並要求服務未成年人的組織採用；若有，prompt 要跟著調整，並視為新的一輪測試

### OpenAI
- [ ] 取得零資料保留的核准
- [ ] 在 Settings → Organization → Data controls 確認已套用到使用的專案
- [ ] 確認 GPT-6 Luna、GPT-6.1 Terra 與 Responses API 都適用，以及能否和結構化輸出同時使用
- [ ] 確認日本地區的處理：支援的模型、區域端點與額外費用，以及能否和零資料保留、結構化輸出同時使用
- [ ] 確認低成本的 Luna 是否合適。指引建議使用最新的旗艦模型

### 其他
- [ ] 確認日本的兒童個資與監護人同意要求，需要另外諮詢（Task 25）
- [ ] 收到回覆後，在本文件記錄非機密的摘要、確認日期、條件與結論

OpenAI 若無法取得零資料保留，就不列入採用對象。測試只使用合成資料。

## 4. 詢問信草稿
**尚未寄出。** 由 tt-chin 填入 `[Name]` 後寄出。填好的版本不要放進 repo。

### Anthropic
聯絡方式：https://claude.com/contact-sales

> **Subject:** Claude API eligibility for a children's app in Japan (ages 6–12)
>
> Hello,
>
> I am an independent developer in Japan, working on an iOS app for children aged 6 to 12. Children type or say a short Japanese pun (up to 80 characters), and the app returns a score and a short, encouraging comment. There is no open-ended chat. I would be applying as an individual, not as a company.
>
> I am considering Claude Haiku 5.5 or Claude Sonnet 5.6 through the Messages API. All calls would come from my own server. Each request would contain only the short text to be judged and fixed instructions. I would not send names, account IDs, device identifiers, or audio. Because a child could still type personal information, I plan to filter it before calling the API. I also plan to require guardian consent, check every output, and tell users that they are interacting with AI. The app has not been released, and my evaluation uses only synthetic text written by adults, with no real children's data.
>
> Could you please confirm the following in writing?
>
> **Eligibility**
>
> 1. May I use the Claude API for an app intended for children aged 6 to 12? Is any review or approval required?
> 2. Can an individual developer use the API for this purpose? Is an enterprise contract, a minimum spend, or any other qualification required?
> 3. Your minors guidance mentions a child-safety system prompt. Is one available to me, and how can I obtain it?
>
> **Data retention**
>
> 4. What is the default retention period for API inputs and outputs with these two models? Your API documentation says content is not retained by default, while the Privacy Center says it is deleted within 30 days.
> 5. Can an individual developer obtain zero data retention? What are the requirements, the review process, and the expected timeline?
> 6. Which exceptions remain under zero data retention, and how long is that content kept?
>
> **Children's data and safety**
>
> 7. What do you require for handling and deleting children's input, and for guardian consent?
> 8. How would you notify me of a security incident, and what do you expect me to report to you?
> 9. What evidence of safeguards would you expect me to keep for an audit?
>
> **Location and spending**
>
> 10. Where are customer content and account or system metadata stored and processed? Is there any option in Japan, and what exceptions apply?
> 11. Does the spend limit stop further requests when it is reached, or does it only send a notification?
>
> Thank you,
> [Name]
> Independent developer, Japan

中文重點：說明是個人開發者、app 的內容、實際會送出的資料與保護措施。詢問使用資格、兒童安全 system prompt、預設保存時間、零資料保留與例外、兒童資料的處理、安全事件、稽核、資料位置，以及用量上限是否會停止。

### OpenAI
聯絡方式：https://openai.com/contact-sales

> **Subject:** Zero Data Retention request for a children's app in Japan (ages 6–12)
>
> Hello,
>
> I am an independent developer in Japan, working on an iOS app for children aged 6 to 12. Children type or say a short Japanese pun (up to 80 characters), and the app returns a score and a short, encouraging comment. There is no open-ended chat. I would be applying as an individual, not as a company.
>
> I am considering GPT-6 Luna or GPT-6.1 Terra through the Responses API. All calls would come from my own server. Each request would contain only the short text to be judged and fixed instructions. I would not send names, account IDs, device identifiers, or audio. Because a child could still type personal information, I plan to filter it before calling the API. I also plan to require guardian consent, check every output, and tell users that they are interacting with AI. The app has not been released, and my evaluation uses only synthetic text written by adults, with no real children's data.
>
> Your under-18 guidance requires Zero Data Retention before processing personal data of children under 13. I would like to apply for it. Could you please confirm the following in writing?
>
> **Eligibility**
>
> 1. Can an individual developer use the API for an app intended for children aged 6 to 12? Besides Zero Data Retention and guardian consent, is any other review or approval required?
> 2. Your guidance recommends the most current flagship models. Is GPT-6 Luna acceptable for this use?
>
> **Zero Data Retention**
>
> 3. Can an individual developer obtain Zero Data Retention? Is an enterprise contract, a minimum spend, or any other qualification required?
> 4. What are the review process and the expected timeline?
> 5. Does it cover both models, the Responses API, Structured Outputs, and prompt caching?
> 6. Which exceptions remain, including Safety Retention and human review? How long is that content kept?
>
> **Processing in Japan**
>
> 7. Which models can be processed in Japan, and which regional endpoint should I use?
> 8. Can regional processing in Japan, Zero Data Retention, and Structured Outputs be used together? What are the limits and additional costs?
> 9. Which data stays in Japan? Please distinguish customer content, account or system metadata, and any exceptions.
>
> **Children's data, safety, and spending**
>
> 10. What do you require for handling and deleting children's input, and for guardian consent?
> 11. How would you notify me of a security incident, and what do you expect me to report to you?
> 12. Does the hard spend limit stop further requests when it is reached, or does it only send a notification?
>
> Thank you,
> [Name]
> Independent developer, Japan

中文重點：說明同上，並申請零資料保留。詢問個人能否申請、適用範圍與例外、Luna 是否合適、在日本處理的條件（能否和零資料保留、結構化輸出同時使用）、兒童資料的處理、安全事件，以及用量上限是否會停止。

## 5. 接下來
1. tt-chin 寄出詢問信，並申請帳戶。
2. 收到回覆後，以非機密的摘要更新本文件。
3. 資格、日文驗收、#13 與測試程式都完成後，才開始呼叫 API。
