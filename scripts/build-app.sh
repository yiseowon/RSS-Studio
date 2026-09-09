#!/bin/zsh
set -euo pipefail

repo_root="${0:A:h:h}"
configuration="${CONFIGURATION:-release}"
destination="${1:-${repo_root}/dist}"
app="${destination}/RSS Studio Pro.app"
legacy_app="${destination}/RSS Studio.app"

cd "${repo_root}"
swift build -c "${configuration}"
binary_dir="$(swift build -c "${configuration}" --show-bin-path)"

rm -rf "${app}" "${legacy_app}"
mkdir -p "${app}/Contents/MacOS" "${app}/Contents/Resources"
cp "${binary_dir}/RSSStudio" "${app}/Contents/MacOS/RSSStudio"
cp "${repo_root}/Resources/Info.plist" "${app}/Contents/Info.plist"
if [[ -d "${binary_dir}/RSSStudio_RSSStudio.bundle" ]]; then
    cp -R "${binary_dir}/RSSStudio_RSSStudio.bundle" "${app}/Contents/Resources/"
fi
codesign --force --sign - --timestamp=none "${app}"

print "Built ${app}"
