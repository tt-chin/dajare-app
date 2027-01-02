#!/bin/bash
# 打包「計測用」app。用法：tool/perf_build.sh <collection_scroll_perf|judging_perf>
#
# 使用獨立的識別碼，安裝時不會覆蓋手機上的正式 app。
# 在暫存的副本中打包目前的 commit，不會改到這個資料夾的 iOS 設定。
# 只打包，不安裝。
set -euo pipefail

app_id=com.ttchin.dajareApp
perf_id=$app_id.perf
tool=${1:-}
cd "$(dirname "$0")/.."

case $tool in
  collection_scroll_perf | judging_perf) ;;
  *) echo "用法：$0 <collection_scroll_perf|judging_perf>" >&2; exit 1 ;;
esac
# 未 commit 的修改不會打包，結果會和記錄的 commit 不符。
if [[ -n $(git status --porcelain --untracked-files=no) ]]; then
  echo "請先 commit 修改" >&2; exit 1
fi

commit=$(git rev-parse --short HEAD)
output=$PWD/build/perf/$tool.app
work=$(mktemp -d)
trap 'rm -rf "$work"' EXIT
git archive HEAD | tar -x -C "$work"

project=$work/ios/Runner.xcodeproj/project.pbxproj
sed -i '' "s/PRODUCT_BUNDLE_IDENTIFIER = $app_id;/PRODUCT_BUNDLE_IDENTIFIER = $perf_id;/" "$project"
plutil -replace CFBundleDisplayName -string 計測用 "$work/ios/Runner/Info.plist"

# 量測超過手機的自動鎖定時間時，螢幕也要保持開啟。只加在暫存的副本。
delegate=$work/ios/Runner/AppDelegate.swift
sed -i '' 's/^\( *\)return super\.application(.*didFinishLaunchingWithOptions.*/\1application.isIdleTimerDisabled = true\
&/' "$delegate"
if [[ $(grep -c 'isIdleTimerDisabled = true' "$delegate") != 1 ]]; then
  echo "無法設定保持螢幕開啟，已停止" >&2; exit 1
fi

(
  cd "$work"
  flutter build ios --profile --target "tool/$tool.dart" \
    --dart-define="PERF_COMMIT=$commit" \
    --dart-define="PERF_FLUTTER=$(flutter --version --machine | plutil -extract frameworkVersion raw -)"
)

built=$work/build/ios/iphoneos/Runner.app
actual=$(plutil -extract CFBundleIdentifier raw "$built/Info.plist")
if [[ $actual != "$perf_id" ]]; then
  echo "識別碼是 ${actual}，不是 ${perf_id}，已停止" >&2; exit 1
fi
rm -rf "$output"
mkdir -p "$(dirname "$output")"
cp -R "$built" "$output"
echo "完成：${output}（${actual}，${commit}）"
