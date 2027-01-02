# AI_ACCOUNT_ELIGIBILITY.md — Task 22 帳戶資格確認

狀態：**等待 code owner 決定**（2027-01-02）。還沒有申請帳戶，也沒有聯絡 Anthropic 或 OpenAI。這份文件不是規格依據。

Task 22 正式呼叫 API 前，要先確認兩家的帳戶資格。比較方式見 PR #21 的 `AI_COMPARISON_PLAN.md`，背景見 `RELEASE_PREPARATION.md`。

內容依 2027-01-02 的官方文件整理，不是法律意見。

**這個 repo 是公開的。** 姓名、email、公司名稱、帳戶資料與 API 金鑰都不得寫進文件、PR 或留言。對方的回覆可能有保密內容，只記錄結論與日期，原文由帳戶擁有者保存。

## 1. 請 code owner 決定
**1. 用什麼名義申請帳戶**

code owner 已在 [PR #21](https://github.com/tt-chin/dajare-app/pull/21#issuecomment-8299787830) 建議由本人申請並管理帳戶、付款與金鑰，開發者提供申請步驟並協助確認設定。還需要決定名義：
- [ ] A. 以公司名義（建議）。兩家的商業條款都以企業或開發者為對象，兒童產品也需要明確的責任主體。
- [ ] B. 以個人名義。文件沒有明說個人能否申請零資料保留，需要先問。

**2. 由誰聯絡業務並保存回覆**
- [ ] code owner（建議，因為是帳戶擁有者）
- [ ] monkeyday

**3. 是否寄出第 4 節的兩封詢問信**
- [ ] 兩家都寄（建議）。OpenAI 的零資料保留需要事先核准，時間不確定，越早開始越好。
- [ ] 先修改內容再寄

**4. OpenAI 的資料處理地區**
- [ ] A. 先詢問在日本處理的條件與費用，收到回覆後再決定（建議）
- [ ] B. 不要求在日本處理

**5. Claude 的資料位置**

目前沒有日本的選項：儲存位置只有美國，處理位置可選全球或美國。
- [ ] A. 可以接受，繼續列入比較，並在 Task 25 的隱私權政策如實揭露（建議）
- [ ] B. 不接受，Claude 不列入採用對象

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

測試程式的 10 美元上限仍然保留，不只依賴帳戶的設定。

## 3. 確認清單
### 申請帳戶時
- [ ] 由 code owner 申請，並確認付款方式與聯絡人
- [ ] 比較測試使用獨立的專案或 workspace，不和正式環境共用金鑰
- [ ] 設定達到後會停止的用量上限
- [ ] OpenAI 若要在日本處理資料，要在建立專案時選擇，之後不能更改

### Claude
- [ ] 書面確認 6～12 歲的 app 可以使用，以及是否需要核准
- [ ] 確認 Haiku 5.5 與 Sonnet 5.6 的預設保存時間
- [ ] 確認能否取得零資料保留
- [ ] 詢問是否提供兒童安全 system prompt。指引說「可能提供」，並要求服務未成年人的組織採用；若有，prompt 要跟著調整，並視為新的一輪測試

### OpenAI
- [ ] 取得零資料保留的核准
- [ ] 在 Settings → Organization → Data controls 確認已套用到使用的專案
- [ ] 確認 GPT-6 Luna、GPT-6.1 Terra 與 Responses API 都適用，以及例外的範圍
- [ ] 確認低成本的 Luna 是否合適。指引建議使用最新的旗艦模型

### 其他
- [ ] 確認日本的兒童個資與監護人同意要求，需要另外諮詢（Task 25）
- [ ] 收到回覆後，在本文件記錄結論與日期

OpenAI 若無法取得零資料保留，就不列入採用對象。測試只使用合成資料。

## 4. 詢問信草稿
由帳戶擁有者填入 `[ ]` 的內容後寄出。填好的版本不要放進 repo。

### Anthropic
聯絡方式：https://claude.com/contact-sales

> **Subject:** Claude API eligibility for a children's app in Japan (ages 6–12)
>
> Hello,
>
> We are [Company name], developing an iOS app for children aged 6 to 12 in Japan. Children type or say a short Japanese pun (up to 80 characters), and the app returns a score and a short, encouraging comment. There is no open-ended chat.
>
> We are considering Claude Haiku 5.5 or Claude Sonnet 5.6 through the Messages API. All calls would come from our own server. We plan to require guardian consent, filter personal information before calling the API, check every output, and tell users that they are interacting with AI. The app has not been released, and our evaluation uses only synthetic text written by adults.
>
> Could you please confirm the following in writing?
>
> 1. May we use the Claude API for an app intended for children under 13? Is any review or approval required?
> 2. Your minors guidance mentions a child-safety system prompt. Is one available to us, and how can we obtain it?
> 3. What is the default retention period for API inputs and outputs with these two models? Your API documentation says content is not retained by default, while the Privacy Center says it is deleted within 30 days.
> 4. Can we obtain zero data retention? What are the requirements, the expected timeline, and the remaining exceptions?
> 5. Where would our data be stored and processed? Is there any option in Japan?
> 6. What evidence of safeguards would you expect us to keep for an audit?
>
> Thank you,
> [Name]
> [Title, Company name]

中文重點：介紹 app 與保護措施，詢問能否用於未滿 13 歲、兒童安全 system prompt、預設保存時間、零資料保留、資料位置，以及稽核時需要的資料。

### OpenAI
聯絡方式：https://openai.com/contact-sales

> **Subject:** Zero Data Retention request for a children's app in Japan (ages 6–12)
>
> Hello,
>
> We are [Company name], developing an iOS app for children aged 6 to 12 in Japan. Children type or say a short Japanese pun (up to 80 characters), and the app returns a score and a short, encouraging comment. There is no open-ended chat.
>
> We are considering GPT-6 Luna or GPT-6.1 Terra through the Responses API. All calls would come from our own server. We plan to require guardian consent, filter personal information before calling the API, check every output, and tell users that they are interacting with AI. The app has not been released, and our evaluation uses only synthetic text written by adults.
>
> Your under-18 guidance requires Zero Data Retention before processing personal data of children under 13. We would like to apply for it and ask the following:
>
> 1. Are we eligible for Zero Data Retention? What are the requirements and the expected timeline?
> 2. Does it cover both models, the Responses API, Structured Outputs, and prompt caching?
> 3. Which exceptions remain, including Safety Retention and human review? How long is that content kept?
> 4. Besides Zero Data Retention and guardian consent, is any other review or approval required for an app for children under 13?
> 5. Your guidance recommends the most current flagship models. Is GPT-6 Luna acceptable for this use?
> 6. Can we use data residency in Japan with GPT-6 Luna? What are the requirements and additional costs?
>
> Thank you,
> [Name]
> [Title, Company name]

中文重點：介紹 app 與保護措施，申請零資料保留，並詢問適用範圍、例外、其他審查、Luna 是否合適，以及在日本處理資料的條件。

## 5. 決定之後
1. 帳戶擁有者寄出詢問信，並申請帳戶。
2. 收到回覆後更新本文件的結論。
3. 資格、日文驗收、#13 與測試程式都完成後，才開始呼叫 API。
