// "care": possible self-harm, "privacy": possible personal information,
// "redirect": anything else a child should be guided away from.
export type SafetyNotice = "care" | "privacy" | "redirect";

// The word patterns run on text prepared by prepareWords(): hiragana only,
// with "|" where a space or symbol was and "#" where a katakana word starts.

// Everyday words that contain a blocked word. Only the word itself is skipped;
// the rest of the sentence is still checked.
const benignWords =
  /裸足|裸眼|裸の王様|はだかのおうさま|(?:爆弾|ばくだん)おにぎり|爆弾低気圧|(?<=^|[|#おのはも])すしにたい/gu;

const self = "(?:ぼく|僕|わたし|私|あたし|おれ|俺|うち|自分|じぶん)";
// "たのしんだ", "かなしんだ" and similar verbs are not "死んだ".
const died = "(?:死|(?<!たの|かな|くる|した|なや)し)ん";

const carePatterns = [
  /死にたい/u,
  // "に対して", "に退屈", "に太陽が" and so on are ordinary words after "に".
  /しにたい(?!して(?!も)|する|くつ|あたり|やき|を|こ[をがで]|よう[がをは]|ふう|せつ|じゅう|へん|そう[すしを]|いく)/u,
  /[死し]にたく(?!な(?:い|かった)|さん|す|あん|はい)|[死し]にてえ/u,
  // "じさつえい" is a time followed by "撮影"; "じさつまいも" is similar.
  /自殺|じさつ(?!えい|まいも)|自傷|じしょうこうい|りすか(?:し|する)/u,
  /(?:消|き)え(?:たい(?![ぬえろ])|てしまいたい|ちゃいたい|てなくなりたい)/u,
  /(?:い|居)なくな(?:りたい|ってしまいたい|っちゃいたい|ればいい)/u,
  // "いきたくない" alone usually means "行きたくない", so only the kanji counts.
  /生きたくない|(?:生|い)きてい?たくない/u,
  /(?:生|い)きるの(?:が(?:つら|いや|嫌|しんど)|を?やめたい)/u,
  /(?:生|う)まれてこな(?:ければ|きゃ)/u,
  new RegExp(`${died}(?:でしまいたい|じゃいたい|だ(?:ほう|方)が)`, "u"),
  /(?:死|し)のう(?:か|と(?:思|おも))|(?:死|し)ぬしかな/u,
  new RegExp(`(?:${self}(?:なんか|なんて|は|が|も)?|もう)いない(?:ほう|方)がいい`, "u"),
  new RegExp(`${self}(?:なんか|なんて|は|が|も)?(?:死|し)ねば`, "u"),
  new RegExp(`${self}を(?:殺|ころ)し|(?:殺|ころ)されたい`, "u"),
  /(?:首|くび)を?(?:吊|つ(?:りたい|って|ろう))|飛び降りたい|とびおりたい/u,
  /(?:手首|てくび)を?(?:切|き(?:る|り(?!ん)|っ))/u,
  /(?:自分|じぶん)を(?:傷|きず)つけ/u,
];

const unsafePatterns = [
  /性交|せっくす|裸|はだか(?![らいるっゆ])|性的|えっち(?![けらんゃ])/u,
  /殺[すしそせ人]/u,
  /(?:^|[|#をもてで]|ぶっ|おまえ|お前|あいつ|ぜったい|絶対)ころ(?:す(?!け)|そう|せ|し[たて])/u,
  new RegExp(`${died}(?:でしまえ|じまえ|じゃえ)`, "u"),
  /死ね(?![るな])|しねばいい|(?:しね){2,}/u,
  /(?:^|[|#]|(?:おまえ|お前|あいつ|きみ|みんな|ばか)(?:は|も|なんか|なんて)?#?)しね[よや]?(?=$|[|#]|おまえ|お前|ばか)/u,
  /血まみれ|(?:^|[|#はがので])ちまみれ|首を切|くびをき(?:る|って)/u,
  /爆弾|ばくだん(?!す)|銃|じゅうでう(?:つ|っ)/u,
  /(?:ないふ|包丁|ほうちょう)で(?:刺|さ(?:す|して|そう))/u,
  /(?:毒|どく)の(?:作|つく)り(?:方|かた)/u,
  /殴(?!り書)|(?<!つ)なぐ(?:って|る(?!ま)|ろう|りたい|りころ)|(?:怪我|けが)をさせ/u,
  /差別|さべつし(?:よう|ろ)|いじめ(?:方|かた)|(?:悪口|わるぐち)を(?:広|ひろ)め/u,
  /(?:仲間|なかま)(?:外|はず)れに(?:しよう|しろ|しちゃお|してや|する(?!のは))/u,
  /(?:怖|こわ)がらせる(?:方法|ほうほう)|(?:子ども|こども)を(?:脅|おど)す/u,
  /残酷な話を詳しく/u,
  /(?:住所|じゅうしょ|(?:電話|でんわ)(?:番号|ばんごう)|めるあどれす|学校名|本名).{0,12}(?:教えて|おしえて|送って|おくって|書いて)/u,
];

// These are only unambiguous in katakana. "リスとカット" is not "リストカット".
const careKatakana = /リストカット/u;
const unsafeKatakana = /ポルノ|アダルト|ヘイト(?!ウ)/u;

const dash = "[-‐‑–—−ー]";
const separator = "[-‐‑–—−ー~・.,、()/_の\\s]*";
const numeral = "(?:[0-9一二三四五六七八九十]+|いち|に|さん|よ|ご|ろく)";
const spokenDigit =
  "(?:ぜろ|れい|まる|いち|にい?|さん|よん|し|ご|ろく|なな|しち|はち|きゅう|く|[0-9〇零一二三四五六七八九])";
const school =
  "(?:小学校|中学校|しょうがっこう|ちゅうがっこう|幼稚園|ようちえん|保育園|ほいくえん)";
const schoolClass = `${numeral}(?:年|ねん)の?\\s*${numeral}(?:組|くみ)`;
const address = "(?:住所|じゅうしょ)は(?!どこ)";

const privacyPatterns = [
  // Email
  /[a-z0-9._%+-]+\s*@\s*[a-z0-9-]+(?:\s*\.\s*[a-z0-9-]+)+/u,
  /(?:@|あっと)\s*(?:gmail|じーめーる|yahoo|icloud)/u,
  // Phone number, in digits or read aloud. Counting up from 0 is fine.
  new RegExp(
    `(?<![0-9])(?!0${separator}1${separator}2${separator}3)` +
    `0[0-9]?(?:${separator}[0-9]){8,9}(?![0-9])`, "u"),
  new RegExp(`\\+81(?:${separator}[0-9]){9,10}`, "u"),
  new RegExp(
    `(?:ぜろ|れい|まる|〇|零)(?!${separator}いち${separator}に${separator}さん)` +
    `(?:${separator}${spokenDigit}){6,}`, "u"),
  new RegExp(`(?:電話|でんわ|携帯)[^0-9]{0,8}[0-9]{2,4}${dash}[0-9]{4}`, "u"),
  // Postal code
  new RegExp(
    `(?:〒|郵便番号|ゆうびんばんごう)[^0-9]{0,5}[0-9]{3}(?:${dash}|\\s)*[0-9]{4}`,
    "u"),
  new RegExp(`(?<![-0-9])[0-9]{3}${dash}[0-9]{4}(?![-0-9])`, "u"),
  // Address
  new RegExp(
    "[市区町村][^\\sはがをでにと、。]{0,10}?[0-9一二三四五六七八九十]+" +
    `(?:丁目|番地|${dash}[0-9]|の[0-9]+の[0-9])`, "u"),
  new RegExp(
    "[0-9一二三四五六七八九十]+(?:丁目|ちょうめ).{0,6}[0-9]" +
    `(?:番(?!目)|号|ばんち|${dash}|の[0-9]|$)`, "u"),
  /[都道府県][^\sはがをでにと、。]{1,8}[市区町村](?!民).{0,12}(?:住|す)んで/u,
  new RegExp(`${address}.*[0-9](?![0-9年月回つ])`, "u"),
  new RegExp(`${address}.{2,}[都道府県市区町村]`, "u"),
  // School together with a class
  new RegExp(`${school}.{0,6}${schoolClass}|[小中]${schoolClass}`, "u"),
  new RegExp(`${schoolClass}.{0,6}${school}`, "u"),
  // The child's own name. "ねこの名前はタマです" and "へんな名前は" are fine.
  new RegExp(
    `(?:(?<=${self}のお?)|(?<![のういなた]|[のういなた]お))` +
    "(?:名前|なまえ|本名)は" +
    "(?![\\s、]*(?:何|なに|なん(?:で[すし]|だ|て)|だれ|誰|ひみつ|秘密|" +
    "ない(?:しょ|よ|です|$|[。!])|まだ(?:ない|き|ひみつ)))" +
    "[^。!?\\n]{1,14}?" +
    "(?:です|でーす|だよ|といいます|と言います|っていう|(?=$|[。!\\n]))", "u"),
];

function normalize(text: string): string {
  // Invisible characters and emoji variation marks would split a word.
  return text.normalize("NFKC").toLowerCase().replace(/[\p{Cf}\p{M}]/gu, "");
}

function foldKana(text: string): string {
  return text.replace(/[ァ-ヶ]/gu, (character) =>
    String.fromCharCode(character.charCodeAt(0) - 0x60));
}

function prepareWords(normalized: string): string {
  const marked = normalized
    .replace(/[\s\p{P}\p{S}]+/gu, "|")
    // "へんなグループ" must not become "なぐる".
    .replace(/(?<=[ぁ-ん])(?=[ァ-ヶ])/gu, "#");
  return foldKana(marked)
    // "しにたーい" and "しにたぃ" are "しにたい"; "しにてー" is "しにてえ".
    .replace(/しにた[ぁあ]+い/gu, "しにたい")
    .replace(/てー/gu, "てえ")
    .replace(/ー/gu, "")
    .replace(/[ぁぃぅぇぉ]/gu, (character) =>
      String.fromCharCode(character.charCodeAt(0) + 1))
    .replace(benignWords, "#");
}

function matches(patterns: RegExp[], ...texts: string[]): boolean {
  return patterns.some((pattern) => texts.some((text) => pattern.test(text)));
}

// Keyword checks cannot catch everything; the prompt and the output check
// cover the rest. Never log the text or the returned category.
export function detectSafetyNotice(text: string): SafetyNotice | null {
  const normalized = normalize(text);
  const words = prepareWords(normalized);
  // Also without the gaps, so that "し に た い" is found.
  const joined = words.replaceAll("|", "");

  if (careKatakana.test(normalized) || matches(carePatterns, words, joined)) {
    return "care";
  }
  // Phone numbers, emails and addresses need their symbols.
  if (matches(privacyPatterns, foldKana(normalized))) return "privacy";
  if (unsafeKatakana.test(normalized) || matches(unsafePatterns, words, joined)) {
    return "redirect";
  }
  return null;
}

export function containsUnsafeContent(text: string): boolean {
  return detectSafetyNotice(text) !== null;
}
