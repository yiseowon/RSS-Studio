#!/bin/zsh
set -euo pipefail

repo_root="${0:A:h:h}"
configuration="${CONFIGURATION:-release}"
destination="${1:-${repo_root}/dist}"
app="${destination}/RSS Studio.app"

cd "${repo_root}"
swift build -c "${configuration}"
binary_dir="$(swift build -c "${configuration}" --show-bin-path)"

rm -rf "${app}"
mkdir -p "${app}/Contents/MacOS" "${app}/Contents/Resources"
cp "${binary_dir}/RSSStudio" "${app}/Contents/MacOS/RSSStudio"
cp "${repo_root}/Resources/Info.plist" "${app}/Contents/Info.plist"
codesign --force --sign - --timestamp=none "${app}"

print "Built ${app}"
